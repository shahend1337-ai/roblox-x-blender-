--!strict
-- MonsterService: adopts tagged monsters, spawns new ones from ServerStorage.Monsters, and tells
-- the victim's client to play the hit/jumpscare effect (the monster itself stays server-only).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Net = require(ReplicatedStorage.Shared.Lib.Net)
local MonsterAI = require(script.Parent.Parent.Monsters.MonsterAI)
local Monsters = require(script.Parent.Parent.Config.Monsters)

local TAG = "Monster"

local MonsterService = {}

local active: { [Model]: MonsterAI.MonsterAI } = {}

local function adopt(model: Model)
	if active[model] or not model:IsDescendantOf(workspace) then
		return
	end
	local typeName = model:GetAttribute("MonsterType")
	local cfg: MonsterAI.Config? = nil
	if typeof(typeName) == "string" then
		cfg = Monsters[typeName]
	end
	if not cfg then
		warn(`MonsterService: '{model.Name}' has no valid MonsterType attribute`)
		return
	end
	local ok, ai = pcall(MonsterAI.new, model, cfg)
	if not ok then
		warn(`MonsterService: {ai}`)
		return
	end
	active[model] = ai
	ai.Attacked:Connect(function(player: Player)
		Net.FireClient("MonsterHit", player, model)
	end)
	model.Destroying:Once(function()
		local entry = active[model]
		if entry then
			active[model] = nil
			entry:Destroy()
		end
	end)
	ai:Start()
end

function MonsterService.Spawn(typeName: string, cframe: CFrame): Model?
	local folder = ServerStorage:FindFirstChild("Monsters")
	local template = folder and folder:FindFirstChild(typeName)
	if not template or not template:IsA("Model") then
		warn(`MonsterService.Spawn: ServerStorage.Monsters.{typeName} (Model) not found`)
		return nil
	end
	local clone = template:Clone()
	clone:SetAttribute("MonsterType", typeName)
	clone:PivotTo(cframe)
	clone.Parent = workspace
	CollectionService:AddTag(clone, TAG)
	return clone
end

function MonsterService.Start()
	for _, inst in CollectionService:GetTagged(TAG) do
		if inst:IsA("Model") then
			task.spawn(adopt, inst)
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(inst)
		if inst:IsA("Model") then
			task.spawn(adopt, inst)
		end
	end)
end

return MonsterService
