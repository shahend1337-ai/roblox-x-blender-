--!strict
-- InteractService: the reference example of a validated remote. The client says "I pressed E on
-- this part"; the server decides whether that was legal.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Lib.Net)
local Signal = require(ReplicatedStorage.Shared.Lib.Signal)

local MAX_DISTANCE = 14 -- studs, with slack for latency
local TAG = "Interactable"

local InteractService = {}
InteractService.Interacted = Signal.new() -- (player, instance)

function InteractService.Start()
	Net.OnServerEvent("Interact", {
		rate = { capacity = 4, perSecond = 2 },
		validate = function(_player: Player, target: any): boolean
			return Net.Check.instance(target, "BasePart")
		end,
	}, function(player: Player, target: any)
		local part = target :: BasePart
		if not CollectionService:HasTag(part, TAG) then
			return
		end
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not hrp or not hrp:IsA("BasePart") then
			return
		end
		if (hrp.Position - part.Position).Magnitude > MAX_DISTANCE then
			return
		end
		InteractService.Interacted:Fire(player, part)
	end)
end

return InteractService
