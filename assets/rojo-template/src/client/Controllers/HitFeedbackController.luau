--!strict
-- HitFeedbackController: client-only juice for "a monster hit me": camera kick, red vignette,
-- optional sound. Purely cosmetic - all gameplay already happened on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Lib.Net)

local HitFeedbackController = {}

local player = Players.LocalPlayer
local shakeTime = 0
local shakeStrength = 0
local SHAKE_DURATION = 0.45

local gui: ScreenGui
local vignette: Frame

local function buildGui()
	gui = Instance.new("ScreenGui")
	gui.Name = "HitFeedback"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50

	vignette = Instance.new("Frame")
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundColor3 = Color3.fromRGB(140, 0, 0)
	vignette.BackgroundTransparency = 1
	vignette.BorderSizePixel = 0
	vignette.Parent = gui

	gui.Parent = player:WaitForChild("PlayerGui")
end

local function onHit()
	shakeTime = SHAKE_DURATION
	shakeStrength = 0.6
	vignette.BackgroundTransparency = 0.55
	TweenService:Create(vignette, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	}):Play()
end

function HitFeedbackController.Start()
	buildGui()
	Net.OnClientEvent("MonsterHit", onHit)

	-- CameraOffset on the Humanoid is the safe way to shake: it doesn't fight the default camera.
	RunService.RenderStepped:Connect(function(dt: number)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum then
			return
		end
		if shakeTime > 0 then
			shakeTime = math.max(0, shakeTime - dt)
			local k = (shakeTime / SHAKE_DURATION) * shakeStrength
			hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
		elseif hum.CameraOffset ~= Vector3.zero then
			hum.CameraOffset = Vector3.zero
		end
	end)
end

return HitFeedbackController
