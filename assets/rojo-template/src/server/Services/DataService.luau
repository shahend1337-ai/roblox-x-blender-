--!strict
-- DataService: session-locked, retrying, versioned player data.
--
--   local DataService = require(script.Parent.DataService)
--   DataService.Loaded:Connect(function(player, data) ... end)
--   DataService.Update(player, function(data) data.Coins += 10 end)
--   local data = DataService.Get(player)       -- nil until loaded
--
-- Guarantees:
--  * UpdateAsync only (never SetAsync), so concurrent servers can't blindly overwrite each other.
--  * Session lock: a second server can't load a profile that a live server owns. Locks older than
--    LOCK_TIMEOUT are treated as abandoned (the owning server crashed).
--  * Retries with backoff for throttling/outages; player is kicked (progress safe) if load fails,
--    so a failed load can never be saved over real data.
--  * Saves on autosave tick, PlayerRemoving and BindToClose.
--  * In Studio without API access, falls back to in-memory data (nothing persists) and says so.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")

local Signal = require(ReplicatedStorage.Shared.Lib.Signal)
local TEMPLATE = require(ReplicatedStorage.Shared.Config.DataTemplate)

local STORE_NAME = "PlayerData_v1"
local SCHEMA_VERSION = 1
local AUTOSAVE_SECONDS = 60
local LOCK_TIMEOUT = 30 * 60
local LOCK_RETRIES = 6 -- waiting for another server to release (leave-then-rejoin race)
local CALL_ATTEMPTS = 5

export type Data = { [string]: any }

type LockInfo = { jobId: string, time: number }
type SaveRecord = { schema: number, data: Data, lock: LockInfo? }
type Session = { key: string, data: Data, dirty: boolean, saving: boolean, offline: boolean }

local DataService = {}
DataService.Loaded = Signal.new() -- (player: Player, data: Data)
DataService.Releasing = Signal.new() -- (player: Player, data: Data) fired just before the final save

-- migrations[n] upgrades a record from schema n to n+1 in place
DataService.Migrations = {} :: { [number]: (data: Data) -> () }

local sessions: { [Player]: Session } = {}
local store: DataStore
local offlineMode = false
local started = false
local SESSION_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)

local function deepCopy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = deepCopy(v)
	end
	return out
end

-- add keys that exist in the template but not in saved data (recursively); never removes keys
local function reconcile(data: Data, template: Data)
	for k, v in template do
		if data[k] == nil then
			data[k] = deepCopy(v)
		elseif typeof(v) == "table" and typeof(data[k]) == "table" and next(v) ~= nil and #v == 0 then
			reconcile(data[k], v)
		end
	end
end

local function withRetry(attempts: number, fn: () -> any): (boolean, any)
	local lastErr: any = nil
	for i = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if i < attempts then
			task.wait(math.min(2 ^ i, 12))
		end
	end
	return false, lastErr
end

local function userKey(player: Player): string
	return `Player_{player.UserId}`
end

-- returns (ok, data). ok=false means "do not play with this profile".
local function acquire(key: string): (boolean, Data?)
	for attempt = 1, LOCK_RETRIES do
		local lockedByOther = false
		local resultData: Data? = nil
		local ok, err = withRetry(CALL_ATTEMPTS, function()
			lockedByOther = false
			store:UpdateAsync(key, function(old: SaveRecord?)
				local now = os.time()
				if old and old.lock and old.lock.jobId ~= SESSION_ID and now - old.lock.time < LOCK_TIMEOUT then
					lockedByOther = true
					return nil -- cancel the update
				end
				local record: SaveRecord = old or { schema = SCHEMA_VERSION, data = deepCopy(TEMPLATE) }
				while record.schema < SCHEMA_VERSION do
					local migrate = DataService.Migrations[record.schema]
					if migrate then
						migrate(record.data)
					end
					record.schema += 1
				end
				reconcile(record.data, TEMPLATE)
				record.lock = { jobId = SESSION_ID, time = now }
				resultData = deepCopy(record.data)
				return record
			end)
			return true
		end)
		if not ok then
			warn(`DataService: load failed for {key}: {err}`)
			return false, nil
		end
		if not lockedByOther and resultData then
			return true, resultData
		end
		task.wait(5 + attempt) -- the other server is probably still saving on leave
	end
	return false, nil
end

local function save(player: Player, session: Session, release: boolean): boolean
	if session.offline or session.saving then
		return session.offline
	end
	session.saving = true
	local snapshot = deepCopy(session.data)
	local ok, err = withRetry(CALL_ATTEMPTS, function()
		store:UpdateAsync(session.key, function(old: SaveRecord?)
			if old and old.lock and old.lock.jobId ~= SESSION_ID then
				return nil -- we lost the lock (stale session); never overwrite the new owner
			end
			local record: SaveRecord = {
				schema = SCHEMA_VERSION,
				data = snapshot,
				lock = if release then nil else { jobId = SESSION_ID, time = os.time() },
			}
			return record
		end)
		return true
	end)
	session.saving = false
	if ok then
		session.dirty = false
	else
		warn(`DataService: save failed for {player.Name}: {err}`)
	end
	return ok
end

local function onPlayerAdded(player: Player)
	if sessions[player] then
		return
	end
	local key = userKey(player)
	local data: Data?
	local ok = true
	if offlineMode then
		data = deepCopy(TEMPLATE)
	else
		ok, data = acquire(key)
	end

	if not player.Parent then
		-- left while loading: give the lock back so their next join isn't blocked
		if ok and data and not offlineMode then
			save(player, { key = key, data = data, dirty = false, saving = false, offline = false }, true)
		end
		return
	end
	if not ok or not data then
		player:Kick("Your data could not be loaded. Your progress is safe - please rejoin in a minute.")
		return
	end

	sessions[player] = { key = key, data = data, dirty = false, saving = false, offline = offlineMode }
	DataService.Loaded:Fire(player, data)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	DataService.Releasing:Fire(player, session.data)
	save(player, session, true)
	sessions[player] = nil
end

function DataService.Get(player: Player): Data?
	local s = sessions[player]
	return s and s.data
end

-- Mutate through Update so the session is marked dirty and autosave picks it up.
function DataService.Update(player: Player, mutate: (data: Data) -> ()): boolean
	local s = sessions[player]
	if not s then
		return false
	end
	mutate(s.data)
	s.dirty = true
	return true
end

function DataService.SaveNow(player: Player): boolean
	local s = sessions[player]
	return s ~= nil and save(player, s, false)
end

function DataService.Init()
	if RunService:IsStudio() then
		-- Probe API access once. Without "Enable Studio Access to API Services" every call errors.
		local ok = pcall(function()
			DataStoreService:GetDataStore(STORE_NAME):GetAsync("__probe")
		end)
		if not ok then
			offlineMode = true
			warn("DataService: DataStore API unavailable in Studio -> OFFLINE mode, nothing will be saved.")
		end
	end
	if not offlineMode then
		store = DataStoreService:GetDataStore(STORE_NAME)
	end
end

function DataService.Start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayerAdded, p)
	end

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for player, s in sessions do
				if s.dirty then
					task.spawn(save, player, s, false)
					task.wait(0.5) -- spread requests; stay far below DataStore budgets
				end
			end
		end
	end)

	game:BindToClose(function()
		if offlineMode then
			return
		end
		local pending = 0
		for player, s in sessions do
			pending += 1
			task.spawn(function()
				save(player, s, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25 -- the engine allows ~30 s
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
