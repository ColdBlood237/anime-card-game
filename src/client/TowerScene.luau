--!strict
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local player = Players.LocalPlayer
local TowerScene = {}
export type View = { Open: () -> boolean, Close: () -> (), SetFloor: (number) -> () }

local function reduced(): boolean
	return player:GetAttribute("ReduceArenaEffects") == true
end

local function applyLight(): () -> ()
	local ambient = Lighting.Ambient
	local outdoor = Lighting.OutdoorAmbient
	local brightness = Lighting.Brightness
	local clock = Lighting.ClockTime
	local exposure = Lighting.ExposureCompensation
	local shadows = Lighting.GlobalShadows
	local detached: { Instance } = {}
	local disabled: { PostEffect } = {}
	for _, layer in Lighting:GetChildren() do
		if layer:IsA("Sky") or layer:IsA("Atmosphere") then
			table.insert(detached, layer)
			layer.Parent = nil
		elseif (layer:IsA("DepthOfFieldEffect") or layer:IsA("SunRaysEffect")) and layer.Enabled then
			table.insert(disabled, layer)
			layer.Enabled = false
		end
	end

	Lighting.Ambient = Color3.fromRGB(105, 94, 146)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 153, 191)
	Lighting.Brightness = 2.45
	Lighting.ClockTime = 13.4
	Lighting.ExposureCompensation = 0.08
	Lighting.GlobalShadows = true
	local sky = Instance.new("Sky")
	sky.Name = "TowerDaylight"
	sky.CelestialBodiesShown = false
	sky.StarCount = 0
	sky.Parent = Lighting
	local haze = Instance.new("Atmosphere")
	haze.Name = "TowerHaze"
	haze.Color = Color3.fromRGB(192, 216, 255)
	haze.Decay = Color3.fromRGB(105, 115, 193)
	haze.Density = 0.17
	haze.Haze = 0.63
	haze.Glare = 0
	haze.Parent = Lighting

	return function()
		sky:Destroy()
		haze:Destroy()
		Lighting.Ambient = ambient
		Lighting.OutdoorAmbient = outdoor
		Lighting.Brightness = brightness
		Lighting.ClockTime = clock
		Lighting.ExposureCompensation = exposure
		Lighting.GlobalShadows = shadows
		for _, layer in detached do
			layer.Parent = Lighting
		end
		for _, layer in disabled do
			if layer.Parent == Lighting then
				layer.Enabled = true
			end
		end
	end
end

local function cloneAvatar(spot: BasePart): Model?
	local character = player.Character
	if not character then
		return nil
	end
	local archivable = character.Archivable
	character.Archivable = true
	local avatar = character:Clone()
	character.Archivable = archivable
	if not avatar then
		return nil
	end
	local root = avatar:FindFirstChild("HumanoidRootPart")
	local humanoid = avatar:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		avatar:Destroy()
		return nil
	end

	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	local soleY = math.huge
	for _, child in avatar:GetDescendants() do
		if
			child:IsA("LuaSourceContainer")
			or child:IsA("Tool")
			or child:IsA("Animator")
			or child:IsA("BillboardGui")
			or child:IsA("ProximityPrompt")
			or child:IsA("ForceField")
			or child:IsA("Highlight")
			or child:IsA("ParticleEmitter")
			or child:IsA("Trail")
			or child:IsA("Beam")
		then
			child:Destroy()
		elseif child:IsA("BasePart") then
			child.Anchored = true
			child.CanCollide, child.CanTouch, child.CanQuery = false, false, false
			child.LocalTransparencyModifier = 0
			local name = child.Name
			if name == "LeftFoot" or name == "RightFoot" or name == "Left Leg" or name == "Right Leg" then
				local half = child.Size / 2
				local cf = child.CFrame
				local yExtent = math.abs(cf.XVector.Y) * half.X
					+ math.abs(cf.YVector.Y) * half.Y
					+ math.abs(cf.ZVector.Y) * half.Z
				soleY = math.min(soleY, child.Position.Y - yExtent)
			end
		elseif child:IsA("Decal") then
			child.LocalTransparencyModifier = 0
		end
	end
	local rootHeight = if soleY < math.huge then root.Position.Y - soleY else humanoid.HipHeight + root.Size.Y / 2
	local rootAt = spot.CFrame * CFrame.new(0, rootHeight, 0)
	avatar.Name = "LocalTowerAvatar"
	avatar:PivotTo(rootAt * root.CFrame:ToObjectSpace(avatar:GetPivot()))
	avatar.Parent = workspace
	return avatar
end

local function watchTowerPlayers()
	type Watch = {
		restore: { [Instance]: () -> () },
		descendants: RBXScriptConnection?,
		attribute: RBXScriptConnection,
		character: RBXScriptConnection,
		removing: RBXScriptConnection,
	}
	local watches: { [Player]: Watch } = {}

	local function show(watch: Watch)
		if watch.descendants then
			watch.descendants:Disconnect()
			watch.descendants = nil
		end
		for _, restore in watch.restore do
			restore()
		end
		table.clear(watch.restore)
	end

	local function watch(other: Player)
		local function refresh()
			local entry = watches[other]
			show(entry)
			local character = other.Character
			if not character or other:GetAttribute("InTower") ~= true then
				return
			end
			local function hide(item: Instance)
				if item:IsA("BasePart") or item:IsA("Decal") then
					local before = item.LocalTransparencyModifier
					item.LocalTransparencyModifier = 1
					entry.restore[item] = function()
						item.LocalTransparencyModifier = before
					end
				elseif
					item:IsA("BillboardGui")
					or item:IsA("ParticleEmitter")
					or item:IsA("Trail")
					or item:IsA("Beam")
					or item:IsA("Light")
					or item:IsA("Highlight")
				then
					local before = item.Enabled
					item.Enabled = false
					entry.restore[item] = function()
						item.Enabled = before
					end
				end
			end
			for _, item in character:GetDescendants() do
				hide(item)
			end
			entry.descendants = character.DescendantAdded:Connect(hide)
		end
		watches[other] = {
			restore = {},
			attribute = other:GetAttributeChangedSignal("InTower"):Connect(refresh),
			character = other.CharacterAdded:Connect(refresh),
			removing = other.CharacterRemoving:Connect(function()
				show(watches[other])
			end),
		}
		refresh()
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(other)
		local entry = watches[other]
		if entry then
			show(entry)
			entry.attribute:Disconnect()
			entry.character:Disconnect()
			entry.removing:Disconnect()
			watches[other] = nil
		end
	end)
	for _, other in Players:GetPlayers() do
		watch(other)
	end
end

function TowerScene.new(playerGui: PlayerGui): View
	local transitionGui = Instance.new("ScreenGui")
	transitionGui.Name = "TowerTransition"
	transitionGui.IgnoreGuiInset = true
	transitionGui.ScreenInsets = Enum.ScreenInsets.None
	transitionGui.ResetOnSpawn = false
	transitionGui.DisplayOrder = 20
	transitionGui.Enabled = false
	transitionGui.Parent = playerGui
	local white = Instance.new("Frame")
	white.Name = "Fade"
	white.Size = UDim2.fromScale(1, 1)
	white.BackgroundColor3 = Color3.new(1, 1, 1)
	white.BackgroundTransparency = 1
	white.BorderSizePixel = 0
	white.Active = true
	white.Parent = transitionGui

	local sequence = 0
	local running: Tween? = nil
	local restore: (() -> ())? = nil
	local scenery: Model? = nil
	local floor: number? = nil
	local sign: TextLabel? = nil
	local signConnection: RBXScriptConnection? = nil

	local function updateSign()
		if sign then
			sign.RichText = true
			sign.Text = if floor
				then ('FLOOR <font color="#FF65D2">%d</font> / %d'):format(floor, Config.TowerFloors)
				else ""
		end
	end

	local function linkSign(arena: Instance)
		local signPart = arena:FindFirstChild("FloorSign")
		local surface = signPart and signPart:FindFirstChild("FloorDisplay")
		local text = surface and surface:FindFirstChild("FloorText")
		if text and text:IsA("TextLabel") then
			sign = text
			updateSign()
		end
	end

	local function fade(transparency: number, seconds: number)
		if running then
			running:Cancel()
			running = nil
		end
		if reduced() then
			white.BackgroundTransparency = transparency
			return
		end
		local tween = TweenService:Create(white, TweenInfo.new(seconds), { BackgroundTransparency = transparency })
		running = tween
		tween:Play()
		tween.Completed:Wait()
		if running == tween then
			running = nil
		end
	end

	local function stopParticles()
		if scenery then
			for _, instance in scenery:GetDescendants() do
				if instance:IsA("ParticleEmitter") and instance.Name == "TowerFlame" then
					instance.Enabled = not reduced()
					if reduced() then
						instance:Clear()
					end
				end
			end
		end
	end
	player:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(stopParticles)
	watchTowerPlayers()

	return {
		SetFloor = function(value: number)
			floor = value
			updateSign()
		end,
		Open = function(): boolean
			sequence += 1
			local token = sequence
			if restore then
				fade(1, Config.TowerArenaFadeIn)
				if token ~= sequence then
					return false
				end
				transitionGui.Enabled = false
				return true
			end
			local deadline = os.clock() + Config.TowerArenaStreamTimeout
			local function awaitChild(parent: Instance, name: string): Instance?
				return parent:FindFirstChild(name) or parent:WaitForChild(name, math.max(0, deadline - os.clock()))
			end
			local arena = awaitChild(workspace, "TowerArena")
			local detail = arena and awaitChild(arena, "Scenery")
			local view = arena and awaitChild(arena, "View")
			local stand = arena and awaitChild(arena, "AvatarSpot")
			local camera = workspace.CurrentCamera
			if
				token ~= sequence
				or not arena
				or not camera
				or not (view and view:IsA("BasePart") and stand and stand:IsA("BasePart"))
				or not (detail and detail:IsA("Model"))
			then
				return false
			end

			transitionGui.Enabled = not reduced()
			fade(0, Config.TowerArenaFadeOut)
			if token ~= sequence then
				return false
			end
			local originalType, originalSubject = camera.CameraType, camera.CameraSubject
			local originalPose, originalFocus, originalFov = camera.CFrame, camera.Focus, camera.FieldOfView
			local undoLight = applyLight()
			local avatar = cloneAvatar(stand)
			scenery = detail
			stopParticles()
			linkSign(arena)
			signConnection = arena.DescendantAdded:Connect(function(instance)
				if instance.Name == "FloorText" then
					linkSign(arena)
				end
			end)
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = view.CFrame
			camera.Focus = CFrame.new(view.Position + view.CFrame.LookVector * 35)
			camera.FieldOfView = Config.TowerArenaFieldOfView
			restore = function()
				scenery = nil
				if signConnection then
					signConnection:Disconnect()
					signConnection = nil
				end
				local displayed = sign
				sign = nil
				if displayed and displayed.Parent then
					displayed.Text = ""
				end
				undoLight()
				if avatar then
					avatar:Destroy()
				end
				if workspace.CurrentCamera == camera then
					camera.CFrame, camera.Focus, camera.FieldOfView = originalPose, originalFocus, originalFov
					if originalSubject and originalSubject.Parent then
						camera.CameraSubject = originalSubject
					end
					camera.CameraType = originalType
				end
			end
			fade(1, Config.TowerArenaFadeIn)
			if token ~= sequence then
				return false
			end
			transitionGui.Enabled = false
			return true
		end,
		Close = function()
			floor = nil
			sequence += 1
			local token = sequence
			if restore then
				transitionGui.Enabled = not reduced()
				fade(0, Config.TowerArenaFadeOut)
				if token ~= sequence then
					return
				end
				restore()
				restore = nil
				fade(1, Config.TowerArenaFadeIn)
			elseif running then
				running:Cancel()
				running = nil
			end
			if token == sequence then
				white.BackgroundTransparency = 1
				transitionGui.Enabled = false
			end
		end,
	}
end

return TowerScene
