--!strict
-- MonsterAI: server-side state machine for one monster Model.
--
-- Requirements on the Model: a Humanoid (or AnimationController for non-humanoid rigs - then set
-- model attribute UseAnimationController=true and drive movement yourself), and a PrimaryPart
-- (usually HumanoidRootPart). States: Idle -> Patrol -> Chase -> Attack, with Search after losing
-- sight, and Dead.
--
-- Perf notes: decisions tick at config.TickRate (not every frame); pathfinding recomputes at most
-- every REPATH_INTERVAL and only when the target moved; network ownership is pinned to the server
-- so physics doesn't hop between clients (which causes rubber-banding and exploitable monsters).

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Lib.Signal)
local Janitor = require(ReplicatedStorage.Shared.Lib.Janitor)
local AnimationUtil = require(ReplicatedStorage.Shared.Lib.AnimationUtil)
local Monsters = require(script.Parent.Parent.Config.Monsters)

export type Config = Monsters.MonsterConfig
export type State = "Idle" | "Patrol" | "Chase" | "Attack" | "Search" | "Dead"

local REPATH_INTERVAL = 0.6
local REPATH_DISTANCE = 5
local WAYPOINT_REACHED = 3.5
local EYE_HEIGHT = 2

export type MonsterAI = {
	Model: Model,
	State: State,
	Target: Player?,
	StateChanged: Signal.Signal, -- (newState, oldState)
	Attacked: Signal.Signal, -- (player)
	Died: Signal.Signal,
	Start: (self: MonsterAI) -> (),
	Destroy: (self: MonsterAI) -> (),
	SetState: (self: MonsterAI, state: State) -> (),
}

type Self = MonsterAI & {
	_cfg: Config,
	_humanoid: Humanoid,
	_root: BasePart,
	_home: Vector3,
	_janitor: Janitor.Janitor,
	_anims: AnimationUtil.AnimationSet?,
	_path: Path,
	_waypoints: { PathWaypoint },
	_wpIndex: number,
	_pathGoal: Vector3?,
	_lastPath: number,
	_lastAttack: number,
	_stateSince: number,
	_waitUntil: number,
	_lastSeenPos: Vector3?,
	_lastSeenAt: number,
	_params: RaycastParams,
	_running: boolean,
}

local MonsterAI = {}
MonsterAI.__index = MonsterAI

function MonsterAI.new(model: Model, config: Config): MonsterAI
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	assert(humanoid, `MonsterAI: {model.Name} needs a Humanoid`)
	assert(root, `MonsterAI: {model.Name} needs a PrimaryPart`)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }

	local self = setmetatable({
		Model = model,
		State = "Idle" :: State,
		Target = nil :: Player?,
		StateChanged = Signal.new(),
		Attacked = Signal.new(),
		Died = Signal.new(),
		_cfg = config,
		_humanoid = humanoid,
		_root = root,
		_home = root.Position,
		_janitor = Janitor.new(),
		_anims = nil,
		_path = PathfindingService:CreatePath({
			AgentRadius = config.AgentRadius,
			AgentHeight = config.AgentHeight,
			AgentCanJump = config.AgentCanJump,
		}),
		_waypoints = {},
		_wpIndex = 1,
		_pathGoal = nil,
		_lastPath = 0,
		_lastAttack = 0,
		_stateSince = os.clock(),
		_waitUntil = 0,
		_lastSeenPos = nil,
		_lastSeenAt = 0,
		_params = params,
		_running = false,
	}, MonsterAI)
	return (self :: any) :: MonsterAI
end

-- helpers ------------------------------------------------------------------------------------

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function aliveCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not hrp or not hrp:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, hrp
end

local function hasLineOfSight(self: Self, targetChar: Model, targetPos: Vector3): boolean
	local origin = self._root.Position + Vector3.new(0, EYE_HEIGHT, 0)
	local result = workspace:Raycast(origin, targetPos - origin, self._params)
	return result == nil or result.Instance:IsDescendantOf(targetChar)
end

local function inFieldOfView(self: Self, targetPos: Vector3): boolean
	if self._cfg.FieldOfView >= 359 then
		return true
	end
	local toTarget = flat(targetPos - self._root.Position)
	if toTarget.Magnitude < 0.01 then
		return true
	end
	local look = flat(self._root.CFrame.LookVector)
	local cosHalf = math.cos(math.rad(self._cfg.FieldOfView / 2))
	return look.Unit:Dot(toTarget.Unit) >= cosHalf
end

-- Returns the best visible player and their distance, or nil.
local function senseTarget(self: Self): (Player?, number)
	local best: Player? = nil
	local bestDist = math.huge
	local hasTarget = self.Target ~= nil
	local range = if hasTarget then self._cfg.LoseRange else self._cfg.DetectRange
	for _, player in Players:GetPlayers() do
		local char, _, hrp = aliveCharacter(player)
		if char and hrp then
			local dist = (hrp.Position - self._root.Position).Magnitude
			if dist < bestDist and dist <= range then
				-- an already-tracked target ignores the cone (it is "known"); new ones need FOV + LOS
				local visible = hasLineOfSight(self, char, hrp.Position)
				if visible and (hasTarget or inFieldOfView(self, hrp.Position)) then
					best, bestDist = player, dist
				end
			end
		end
	end
	return best, bestDist
end

-- movement -----------------------------------------------------------------------------------

local function clearPath(self: Self)
	self._waypoints = {}
	self._wpIndex = 1
	self._pathGoal = nil
end

local function computePath(self: Self, goal: Vector3): boolean
	local now = os.clock()
	self._lastPath = now
	local ok = pcall(function()
		self._path:ComputeAsync(self._root.Position, goal)
	end)
	if not ok or self._path.Status ~= Enum.PathStatus.Success then
		clearPath(self)
		return false
	end
	self._waypoints = self._path:GetWaypoints()
	self._wpIndex = 2 -- waypoint 1 is our own position
	self._pathGoal = goal
	return true
end

-- Follow waypoints one tick. Returns true when the path is finished.
local function followPath(self: Self): boolean
	local wp = self._waypoints[self._wpIndex]
	if not wp then
		return true
	end
	if flat(wp.Position - self._root.Position).Magnitude < WAYPOINT_REACHED then
		self._wpIndex += 1
		wp = self._waypoints[self._wpIndex]
		if not wp then
			return true
		end
	end
	if wp.Action == Enum.PathWaypointAction.Jump then
		self._humanoid.Jump = true
	end
	self._humanoid:MoveTo(wp.Position)
	return false
end

local function moveToward(self: Self, goal: Vector3, allowDirect: boolean)
	local dist = (goal - self._root.Position).Magnitude
	if allowDirect and dist < 14 then
		self._humanoid:MoveTo(goal) -- short and visible: skip the path entirely
		return
	end
	local now = os.clock()
	local stale = self._pathGoal == nil
		or (goal - (self._pathGoal :: Vector3)).Magnitude > REPATH_DISTANCE and now - self._lastPath > REPATH_INTERVAL
		or #self._waypoints == 0 and now - self._lastPath > REPATH_INTERVAL
	if stale then
		if not computePath(self, goal) then
			self._humanoid:MoveTo(goal) -- fall back to a straight line rather than freezing
			return
		end
	end
	followPath(self)
end

-- animation ----------------------------------------------------------------------------------

local function playLocomotion(self: Self)
	local anims = self._anims
	if not anims then
		return
	end
	local moving = flat(self._root.AssemblyLinearVelocity).Magnitude > 0.5
	if self.State == "Chase" or self.State == "Search" then
		anims:Stop("Idle")
		anims:Stop("Walk")
		anims:Play(if moving then "Run" else "Idle", { fade = 0.2 })
	elseif self.State == "Patrol" then
		anims:Stop("Run")
		anims:Play(if moving then "Walk" else "Idle", { fade = 0.2 })
	elseif self.State == "Idle" then
		anims:Stop("Run")
		anims:Stop("Walk")
		anims:Play("Idle", { fade = 0.2 })
	end
end

-- state machine ------------------------------------------------------------------------------

function MonsterAI.SetState(self: any, state: State)
	local old: State = self.State
	if old == state or old == "Dead" then
		return
	end
	self.State = state
	self._stateSince = os.clock()
	clearPath(self)
	local cfg: Config = self._cfg
	if state == "Chase" or state == "Search" then
		self._humanoid.WalkSpeed = cfg.ChaseSpeed
	elseif state == "Patrol" then
		self._humanoid.WalkSpeed = cfg.WalkSpeed
	elseif state == "Idle" or state == "Attack" then
		self._humanoid:MoveTo(self._root.Position) -- stop
	end
	self.StateChanged:Fire(state, old)
end

local function pickPatrolPoint(self: Self): Vector3
	local angle = math.random() * math.pi * 2
	local radius = math.sqrt(math.random()) * self._cfg.PatrolRadius
	return self._home + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

local function doAttack(self: Self, player: Player)
	local cfg = self._cfg
	local now = os.clock()
	if now - self._lastAttack < cfg.AttackCooldown then
		return
	end
	self._lastAttack = now
	if self._anims then
		self._anims:Play("Attack", { fade = 0.05, priority = Enum.AnimationPriority.Action })
	end
	task.delay(cfg.AttackWindup, function()
		if self.State == "Dead" or self._janitor:IsDestroyed() then
			return
		end
		-- re-validate at impact time: the player may have dodged, died or left
		local _, hum, hrp = aliveCharacter(player)
		if hum and hrp and (hrp.Position - self._root.Position).Magnitude <= cfg.AttackRange * 1.25 then
			hum:TakeDamage(cfg.AttackDamage)
			self.Attacked:Fire(player)
		end
	end)
end

local function step(self: Self)
	if self.State == "Dead" then
		return
	end
	local cfg = self._cfg
	local now = os.clock()
	local seen, dist = senseTarget(self)

	if seen then
		local _, _, hrp = aliveCharacter(seen)
		if hrp then
			self.Target = seen
			self._lastSeenPos = hrp.Position
			self._lastSeenAt = now
		end
	end

	local state = self.State
	if state == "Idle" then
		if seen then
			self:SetState("Chase")
		elseif now >= self._waitUntil then
			self:SetState("Patrol")
		end
	elseif state == "Patrol" then
		if seen then
			self:SetState("Chase")
		else
			if self._pathGoal == nil then
				if not computePath(self, pickPatrolPoint(self)) then
					self._waitUntil = now + 1
					self:SetState("Idle")
				end
			elseif followPath(self) then
				self._waitUntil = now + cfg.PatrolWait[1] + math.random() * (cfg.PatrolWait[2] - cfg.PatrolWait[1])
				self:SetState("Idle")
			end
		end
	elseif state == "Chase" then
		if not seen then
			self:SetState("Search")
		else
			local _, _, hrp = aliveCharacter(seen)
			if hrp then
				if dist <= cfg.AttackRange then
					self:SetState("Attack")
				else
					moveToward(self, hrp.Position, true)
				end
			end
		end
	elseif state == "Attack" then
		local target = self.Target
		if not target or not seen then
			self:SetState("Search")
		elseif dist > cfg.AttackRange * 1.3 then
			self:SetState("Chase")
		else
			local _, _, hrp = aliveCharacter(target)
			if hrp then
				-- keep facing the target while swinging
				self._root.CFrame = CFrame.lookAt(self._root.Position, self._root.Position + flat(hrp.Position - self._root.Position))
				doAttack(self, target)
			end
		end
	elseif state == "Search" then
		if seen then
			self:SetState("Chase")
		else
			local last = self._lastSeenPos
			local timedOut = now - self._lastSeenAt > cfg.LoseSightTime
			if not last or timedOut or (flat(last - self._root.Position).Magnitude < 4) then
				self.Target = nil
				self._lastSeenPos = nil
				self._waitUntil = now + 1.5
				self:SetState("Idle")
			else
				moveToward(self, last, false)
			end
		end
	end

	playLocomotion(self)
end

-- lifecycle ----------------------------------------------------------------------------------

function MonsterAI.Start(self: any)
	if self._running then
		return
	end
	self._running = true
	local cfg: Config = self._cfg
	local humanoid: Humanoid = self._humanoid

	humanoid.WalkSpeed = cfg.WalkSpeed
	humanoid.AutoRotate = true
	pcall(function()
		self._root:SetNetworkOwner(nil) -- server-simulated: no client can fling or stall the monster
	end)

	local animator: Animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	if animator.Parent == nil then
		animator.Parent = humanoid
	end
	self._anims = AnimationUtil.new(animator, cfg.Animations)
	self._janitor:Give(function()
		if self._anims then
			self._anims:Destroy()
		end
	end)

	self._janitor:Give(humanoid.Died:Connect(function()
		self.State = "Dead"
		clearPath(self)
		if self._anims then
			self._anims:StopAll(0.05)
			self._anims:Play("Death", { fade = 0.05, looped = false, priority = Enum.AnimationPriority.Action4 })
		end
		self.Died:Fire()
		task.delay(10, function()
			if self.Model.Parent then
				self.Model:Destroy()
			end
		end)
	end))

	-- AI loop: a thread, not Heartbeat, because pathfinding yields. Cancelled by the janitor.
	local interval = 1 / math.max(cfg.TickRate, 1)
	self._janitor:Give(task.spawn(function()
		while self.State ~= "Dead" do
			local ok, err = pcall(function(): any
				step(self)
				return nil
			end)
			if not ok then
				warn(`MonsterAI[{self.Model.Name}] step error: {err}`)
			end
			task.wait(interval)
		end
	end))
end

function MonsterAI.Destroy(self: any)
	self._running = false
	self.State = "Dead"
	self._janitor:Destroy()
	self.StateChanged:Destroy()
	self.Attacked:Destroy()
	self.Died:Destroy()
end

return MonsterAI
