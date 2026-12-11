--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BotAvatar = require(ReplicatedStorage.Shared.BotAvatar)
local Config = require(ReplicatedStorage.Shared.Config)

type Rig = {
	head: Model,
	antenna: BasePart,
	chair: Seat,
	eyes: ImageLabel,
	rest: CFrame,
	restSize: Vector3,
	face: string?,
	moving: boolean,
}

local PracticeBotController = {}
local TAG = "PracticeBot"

local function getRig(model: Model): Rig?
	local head = model:FindFirstChild("HeadRig")
	local link = model:FindFirstChild("Chair")
	if not head or not head:IsA("Model") or not link or not link:IsA("ObjectValue") then
		return nil
	end
	local chair = link.Value
	local antenna = head:FindFirstChild("AntennaBall")
	local eyes = head:FindFirstChild("Expression", true)
	local rest = head:GetAttribute("RestPivot")
	if
		not (chair and chair:IsA("Seat"))
		or not (eyes and eyes:IsA("ImageLabel"))
		or not (antenna and antenna:IsA("BasePart"))
		or typeof(rest) ~= "CFrame"
	then
		return nil
	end
	local restSize = antenna:GetAttribute("RestSize")
	if typeof(restSize) ~= "Vector3" then
		return nil
	end
	return {
		head = head,
		antenna = antenna,
		chair = chair,
		eyes = eyes,
		rest = rest,
		restSize = restSize,
		moving = false,
	}
end

local function updateFace(rig: Rig)
	local face = rig.chair:GetAttribute("PracticeBotFace")
	if rig.face == face then
		return
	end
	local nextFace: BotAvatar.Expression = if face == "happy"
		then "happy"
		elseif face == "focused" then "focused"
		elseif face == "sad" then "sad"
		elseif face == "victory" then "victory"
		else "neutral"
	rig.face = nextFace
	BotAvatar.Apply(rig.eyes, nextFace, "visor")
end

function PracticeBotController.Start()
	local player = Players.LocalPlayer
	local rigs: { [Instance]: Rig } = {}
	local pending: { [Instance]: boolean } = {}

	local function add(model: Instance)
		pending[model] = true
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
		rigs[model] = nil
		pending[model] = nil
	end)
	for _, model in CollectionService:GetTagged(TAG) do
		add(model)
	end

	RunService.PreRender:Connect(function()
		if next(rigs) == nil and next(pending) == nil then
			return
		end
		for model in pending do
			if model:IsA("Model") and model:IsDescendantOf(workspace) then
				local rig = getRig(model)
				if rig then
					rigs[model] = rig
					pending[model] = nil
				end
			end
		end
		local camera = workspace.CurrentCamera
		local reduced = player:GetAttribute("ReduceArenaEffects") == true
		local wave = math.sin(os.clock() * math.pi * 2 / Config.PracticeBotIdlePeriod)
		for _, rig in rigs do
			updateFace(rig)
			local nearby = camera
				and (camera.CFrame.Position - rig.rest.Position).Magnitude <= Config.PracticeBotIdleRange
			if nearby and not reduced then
				rig.moving = true
				rig.head:PivotTo(
					rig.rest
						* CFrame.new(0, wave * Config.PracticeBotHeadBob, 0)
						* CFrame.Angles(0, 0, wave * Config.PracticeBotHeadTilt)
				)
				rig.antenna.Size = rig.restSize * (1 + wave * Config.PracticeBotAntennaPulse)
			elseif rig.moving then
				rig.moving = false
				rig.head:PivotTo(rig.rest)
				rig.antenna.Size = rig.restSize
			end
		end
	end)
end

return PracticeBotController
