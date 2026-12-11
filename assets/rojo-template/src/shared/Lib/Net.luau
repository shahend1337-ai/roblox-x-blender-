--!strict
-- Net: one module for both sides of every RemoteEvent / RemoteFunction.
--
-- Server:  Net.OnServerEvent("Name", { rate = {capacity=5, perSecond=2}, validate = fn }, handler)
--          Net.FireClient("Name", player, ...)   Net.FireAllClients("Name", ...)
--          Net.OnServerInvoke("Name", config, handler)
-- Client:  Net.FireServer("Name", ...)   Net.OnClientEvent("Name", handler)   Net.Invoke("Name", ...)
--
-- Remotes are created on demand under ReplicatedStorage.Remotes by the server. The client waits
-- for them. Handlers only ever run after rate limiting and validation pass, so game code can
-- assume well-formed input. Validation = "is this shape/range possible from an honest client".
-- Authorization (can THIS player do this NOW?) still belongs in the handler.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RateLimiter = require(script.Parent.RateLimiter)

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"
local WARN_EVERY = 5 -- seconds between repeated warnings per remote

export type ServerConfig = {
	validate: ((player: Player, ...any) -> boolean)?,
	rate: { capacity: number, perSecond: number }?,
}

local Net = {}

local folder: Folder
if IS_SERVER then
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local function getRemote(name: string, className: "RemoteEvent" | "RemoteFunction"): Instance
	local found = folder:FindFirstChild(name)
	if found then
		return found
	end
	if IS_SERVER then
		local inst = Instance.new(className)
		inst.Name = name
		inst.Parent = folder
		return inst
	end
	local waited = folder:WaitForChild(name, 15)
	if not waited then
		error(`Net: remote '{name}' never appeared (is the server registering it?)`)
	end
	return waited
end

local lastWarn: { [string]: number } = {}
local function throttledWarn(key: string, message: string)
	local now = os.clock()
	if (lastWarn[key] or -math.huge) + WARN_EVERY < now then
		lastWarn[key] = now
		warn(message)
	end
end

-- Validators ---------------------------------------------------------------------------------

Net.Check = {
	-- finite number (rejects NaN and +-inf, which exploiters love to send)
	number = function(v: any): boolean
		return typeof(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
	end,
	integer = function(v: any): boolean
		return typeof(v) == "number" and v == v and v % 1 == 0 and math.abs(v) < 2 ^ 53
	end,
	string = function(v: any, maxLen: number?): boolean
		return typeof(v) == "string" and #v <= (maxLen or 200)
	end,
	vector3 = function(v: any): boolean
		return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z
			and v.Magnitude < 1e6
	end,
	instance = function(v: any, className: string?): boolean
		return typeof(v) == "Instance" and (className == nil or v:IsA(className))
	end,
}

-- Server -------------------------------------------------------------------------------------

function Net.OnServerEvent(name: string, config: ServerConfig?, handler: (player: Player, ...any) -> ()): RBXScriptConnection
	assert(IS_SERVER, "Net.OnServerEvent is server-only")
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent

	local limiter: RateLimiter.RateLimiter? = nil
	if config and config.rate then
		limiter = RateLimiter.new(config.rate.capacity, config.rate.perSecond)
	end
	local validate = config and config.validate

	return remote.OnServerEvent:Connect(function(player: Player, ...: any)
		if limiter and not limiter:Take(player) then
			throttledWarn(name .. "rate", `Net: '{name}' rate-limited for {player.Name}`)
			return
		end
		if validate and not validate(player, ...) then
			throttledWarn(name .. "val", `Net: '{name}' rejected invalid arguments from {player.Name}`)
			return
		end
		handler(player, ...)
	end)
end

function Net.OnServerInvoke(name: string, config: ServerConfig?, handler: (player: Player, ...any) -> ...any)
	assert(IS_SERVER, "Net.OnServerInvoke is server-only")
	local remote = getRemote(name, "RemoteFunction") :: RemoteFunction

	local limiter: RateLimiter.RateLimiter? = nil
	if config and config.rate then
		limiter = RateLimiter.new(config.rate.capacity, config.rate.perSecond)
	end
	local validate = config and config.validate

	remote.OnServerInvoke = function(player: Player, ...: any): ...any
		if limiter and not limiter:Take(player) then
			return nil
		end
		if validate and not validate(player, ...) then
			return nil
		end
		local results = table.pack(pcall(handler, player, ...))
		if not results[1] then
			warn(`Net: invoke '{name}' errored: {results[2]}`)
			return nil
		end
		return table.unpack(results, 2, results.n)
	end
end

function Net.FireClient(name: string, player: Player, ...: any)
	assert(IS_SERVER, "Net.FireClient is server-only")
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	remote:FireClient(player, ...)
end

function Net.FireAllClients(name: string, ...: any)
	assert(IS_SERVER, "Net.FireAllClients is server-only")
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	remote:FireAllClients(...)
end

-- Client -------------------------------------------------------------------------------------

function Net.FireServer(name: string, ...: any)
	assert(not IS_SERVER, "Net.FireServer is client-only")
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	remote:FireServer(...)
end

function Net.OnClientEvent(name: string, handler: (...any) -> ()): RBXScriptConnection
	assert(not IS_SERVER, "Net.OnClientEvent is client-only")
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	return remote.OnClientEvent:Connect(handler)
end

function Net.Invoke(name: string, ...: any): ...any
	assert(not IS_SERVER, "Net.Invoke is client-only")
	local remote = getRemote(name, "RemoteFunction") :: RemoteFunction
	return remote:InvokeServer(...)
end

-- cleanup per-player limiter state is handled by GC of the Player key; nothing to do on leave,
-- but keep the Players reference so a future global hook has an obvious home.
local _ = Players

return Net
