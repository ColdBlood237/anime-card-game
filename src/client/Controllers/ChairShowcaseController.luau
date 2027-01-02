--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)

type Profile = { skins: { [string]: boolean }, skin: string }
type Display = {
	id: string,
	model: Model,
	price: string,
}
type ChairAnimation = {
	pivot: CFrame,
	scale: number,
	floats: boolean,
	moving: boolean,
	parts: { [BasePart]: { at: CFrame, size: Vector3, offset: number, animated: boolean } },
	motion: string,
	lights: { { light: PointLight, brightness: number } },
}

local player = Players.LocalPlayer
local ChairShowcase = {}
local profile: Profile? = nil
local displays: { [ProximityPrompt]: Display } = {}
local animations: { [Instance]: ChairAnimation } = {}

local function trackMotion(model: Model, motion: string, pivot: CFrame, floats: boolean)
	local parts = {}
	local lights = {}
	local scale = model:GetScale()
	for _, item in model:GetChildren() do
		if not item:IsA("BasePart") then
			continue
		end
		local animated = item.Name:sub(1, 6) == "Motion"
		-- At a table only the decorative pieces move. The chair follows the fixed seat pose.
		if animated or (floats and item.Name ~= "ChairLabel" and item.Name ~= "ChairPromptAnchor") then
			local at = pivot:ToObjectSpace(item.CFrame)
			parts[item] = { at = at, size = item.Size, offset = at.Position.X / scale, animated = animated }
		end
		if motion == "FrostFlame" then
			local light = item:FindFirstChildOfClass("PointLight")
			if light then
				table.insert(lights, { light = light, brightness = light.Brightness })
			end
		end
	end
	animations[model] = {
		pivot = pivot,
		scale = scale,
		floats = floats,
		moving = false,
		parts = parts,
		motion = motion,
		lights = lights,
	}
end

local function refreshPrompts()
	local current = profile
	local available = current ~= nil and not player:GetAttribute("InCardMatch") and not player:GetAttribute("InTower")
	for prompt, display in displays do
		prompt.ActionText = if current and current.skin == display.id
			then "Equipped"
			elseif current and current.skins[display.id] then "Equip"
			else "Buy for " .. display.price
		prompt.Enabled = available
	end
end

function ChairShowcase.UpdateProfile(current: Profile)
	profile = current
	refreshPrompts()
end

local function startChairMotion()
	local function setFireEffect(effect: Instance)
		local enabled = player:GetAttribute("ReduceArenaEffects") ~= true
		if effect:IsA("ParticleEmitter") then
			effect.Enabled = enabled
			if not enabled then
				effect:Clear()
			end
		elseif effect:IsA("PointLight") then
			effect.Enabled = enabled
		end
	end
	local function refreshFireEffects()
		for _, effect in CollectionService:GetTagged("ChairFireEffect") do
			setFireEffect(effect)
		end
	end
	CollectionService:GetInstanceAddedSignal("ChairFireEffect"):Connect(setFireEffect)
	player:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(refreshFireEffects)
	refreshFireEffects()

	local function registerSeatChair(model: Instance)
		local motion = model:GetAttribute("ChairMotion")
		local seat = model.Parent
		if model:IsA("Model") and seat and seat:IsA("Seat") and type(motion) == "string" and not animations[model] then
			trackMotion(model, motion, seat.CFrame, false)
		end
	end
	CollectionService:GetInstanceAddedSignal("AnimatedSeatChair"):Connect(registerSeatChair)
	CollectionService:GetInstanceRemovedSignal("AnimatedSeatChair"):Connect(function(model)
		animations[model] = nil
	end)
	for _, model in CollectionService:GetTagged("AnimatedSeatChair") do
		registerSeatChair(model)
	end

	local elapsed = 0
	local lastTick = -1
	RunService.Heartbeat:Connect(function(delta)
		elapsed += delta
		local tick = math.floor(elapsed * 24)
		if tick == lastTick then
			return
		end
		lastTick = tick
		local camera = workspace.CurrentCamera
		local reduced = player:GetAttribute("ReduceArenaEffects")
		for _, animation in animations do
			local pivot = animation.pivot
			local moving = camera ~= nil and not reduced and (camera.CFrame.Position - pivot.Position).Magnitude <= 55
			for i, entry in animation.lights do
				-- An uneven flicker, different for each flame.
				local flicker = 1 + 0.55 * math.noise(elapsed * 3.1, i * 7.3)
				entry.light.Brightness = if moving then entry.brightness * flicker else entry.brightness
			end
			if not moving then
				if animation.moving then
					for part, rest in animation.parts do
						part.CFrame = pivot * rest.at
						part.Size = rest.size
					end
					animation.moving = false
				end
				continue
			end
			animation.moving = true
			local scale = animation.scale
			local wave = math.sin(elapsed * (2 * math.pi) / 2.4)
			local pose = pivot
			if animation.floats then
				local bob = math.sin(elapsed * (2 * math.pi) / 3.8 + pivot.Position.X * 0.28)
				pose = pivot * CFrame.new(0, 0.62 + 0.18 * bob, 0) * CFrame.Angles(0, elapsed * 2 * math.pi / 18, 0)
			end
			for part, rest in animation.parts do
				local at = rest.at
				if rest.animated then
					if animation.motion == "Soar" or animation.motion == "Sweep" then
						local sign = if part.Name:sub(1, 7) == "MotionL" then -1 else 1
						local slow = animation.motion == "Soar"
						local amplitude = if slow then 24 else 33
						local period = if slow then 2.4 else 1.6
						local hinge = CFrame.new(sign * 0.8 * scale, 1.45 * scale, 0.94 * scale)
						local angle = math.rad(sign * amplitude) * math.sin(elapsed * 2 * math.pi / period)
						at = hinge * CFrame.Angles(0, angle, 0) * hinge:ToObjectSpace(at)
					elseif animation.motion == "Orbit" then
						local hub = CFrame.new(0, 1.55 * scale, 0.54 * scale)
						at = hub * CFrame.Angles(0, 0, -elapsed * 2 * math.pi / 4.8) * hub:ToObjectSpace(at)
					elseif animation.motion == "Embers" then
						local phase = (elapsed * 0.8 + rest.offset) % 1
						local drift = math.sin(phase * 2 * math.pi) * 0.12
						at += Vector3.new(drift, 1.55 * phase, 0) * scale
						part.Size = rest.size * (0.12 + math.sin(phase * math.pi))
					elseif animation.motion == "Stars" then
						local twinkle = math.sin(elapsed * 2 * math.pi / 2.4 + rest.offset * 6)
						part.Size = rest.size * (0.68 + 0.32 * twinkle)
					elseif animation.motion == "Pulse" then
						part.Size = rest.size * (1 + 0.10 * wave)
					end
				end
				part.CFrame = pose * at
			end
		end
	end)
end

function ChairShowcase.Start()
	startChairMotion()

	local stations = workspace:WaitForChild("ArenaLobbyStations")
	local showcase = stations:WaitForChild("ChairShowcase", 30)
	if not showcase then
		return
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "ShowcaseFocus"
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.62
	highlight.OutlineTransparency = 0.25
	highlight.Enabled = false
	highlight.Parent = showcase

	local activePrompt: ProximityPrompt?
	local function register(instance: Instance)
		if
			not instance:IsA("ProximityPrompt")
			or instance.Name ~= "ShowcaseChairPrompt"
			or displays[instance]
			or not instance:IsDescendantOf(showcase)
		then
			return
		end
		local model = instance:FindFirstAncestorOfClass("Model")
		local id = model and model:GetAttribute("ShowcaseSkin")
		if not model or not model:IsA("Model") or type(id) ~= "string" then
			return
		end
		for _, skin in Catalog.Skins do
			if skin.id == id then
				trackMotion(model, model:GetAttribute("ShowcaseMotion") :: string, model:GetPivot(), true)
				displays[instance] = {
					id = id,
					model = model,
					price = Catalog.SkinPriceText(skin),
				}
				refreshPrompts()
				return
			end
		end
	end

	showcase.DescendantAdded:Connect(register)
	showcase.DescendantRemoving:Connect(function(instance)
		if not instance:IsA("ProximityPrompt") then
			return
		end
		local display = displays[instance]
		if display then
			animations[display.model] = nil
			displays[instance] = nil
		end
		if activePrompt == instance then
			activePrompt = nil
			highlight.Enabled = false
			highlight.Adornee = nil
		end
	end)
	for _, instance in showcase:GetDescendants() do
		register(instance)
	end

	ProximityPromptService.PromptShown:Connect(function(prompt)
		register(prompt)
		local display = displays[prompt]
		if display then
			activePrompt = prompt
			highlight.Adornee = display.model
			highlight.Enabled = true
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		if prompt == activePrompt then
			activePrompt = nil
			highlight.Enabled = false
			highlight.Adornee = nil
		end
	end)
	for _, attribute in { "InCardMatch", "InTower" } do
		player:GetAttributeChangedSignal(attribute):Connect(refreshPrompts)
	end
end

return ChairShowcase
