--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rarity = require(ReplicatedStorage.Shared.Rarity)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

export type ImageRect = { x: number, y: number, size: number }
export type Card = {
	id: string,
	name: string,
	anime: string,
	image: string,
	imageRect: ImageRect?,
	rarity: string,
}
export type View = { root: Frame, SetCard: (Card) -> (), Play: () -> (), Stop: () -> (), Destroy: () -> () }

local SIZE = 320
local INK = Color3.fromHex("141420")
local WHITE = Color3.new(1, 1, 1)
-- 512 px cells in two 2×2 pages per rarity. See assets/ui/rarity_frames.py.
local FRAMES: { [string]: { string } } = {
	epic = { "rbxassetid://138535521770862", "rbxassetid://117009575814745" },
	legendary = { "rbxassetid://81784050897219", "rbxassetid://124544245525885" },
}
local EFFECTS = "rbxassetid://110808270268472"
local FRAME_FPS = 12
local RARE_LAP = 2
local SHINE_SECONDS = 0.5
local MAX_FRAME_REACH = 1.29
local player = Players.LocalPlayer
local rng = Random.new()

type Motion = { update: (number) -> (), reset: () -> (), visible: boolean }
local playing: { [Frame]: Motion } = {}
local heartbeat: RBXScriptConnection? = nil

local function onScreen(root: Frame): boolean
	local pos, size = root.AbsolutePosition, root.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return false
	end
	local node: Instance? = root
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
			if node.ClipsDescendants then
				local p, s = node.AbsolutePosition, node.AbsoluteSize
				if pos.X + size.X <= p.X or pos.X >= p.X + s.X or pos.Y + size.Y <= p.Y or pos.Y >= p.Y + s.Y then
					return false
				end
			end
		elseif node:IsA("ScreenGui") or node:IsA("BillboardGui") then
			return node.Enabled and node:IsDescendantOf(player)
		end
		node = node.Parent
	end
	return false
end

local function disconnectIdle()
	if not next(playing) and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

local function runEffects()
	if heartbeat then
		return
	end
	local visibilityAge = 0.13
	heartbeat = RunService.Heartbeat:Connect(function(dt)
		visibilityAge += dt
		local refresh = visibilityAge >= 0.12
		local reduced = player:GetAttribute("ReduceArenaEffects") == true
		for root, motion in playing do
			if refresh or reduced then
				local visible = not reduced and onScreen(root)
				if motion.visible and not visible then
					motion.reset()
				end
				motion.visible = visible
			end
			if motion.visible then
				motion.update(dt)
			end
		end
		if refresh then
			visibilityAge = 0
		end
	end)
end

local function sprite(parent: Instance, name: string, z: number): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.ScaleType = Enum.ScaleType.Stretch
	image.ZIndex = z
	image.Parent = parent
	return image
end

local function effect(image: ImageLabel, cell: number)
	image.Image = EFFECTS
	image.ImageRectOffset = Vector2.new(cell * 96, 0)
	image.ImageRectSize = Vector2.new(96, 96)
end

local function text(
	parent: Instance,
	name: string,
	y: number,
	height: number,
	color: Color3,
	outline: Color3,
	thickness: number
): TextLabel
	local label = Style.Text(parent, name, height, color, Style.TitleFont)
	label.Position = UDim2.fromOffset(8, y)
	label.Size = UDim2.fromOffset(SIZE - 16, height)
	label.ZIndex = 5
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = outline
		stroke.Thickness = thickness
	end
	return label
end

local function edgePoint(lap: number): Vector2
	local radius = 12 / SIZE
	local straight = 1 - 2 * radius
	local sideLength = straight + radius * math.pi / 2
	local distance = (lap % 1) * 4 * sideLength
	local side = math.floor(distance / sideLength)
	local offset = distance - side * sideLength
	local x, y = radius + offset, 0
	if offset > straight then
		local angle = (offset - straight) / radius - math.pi / 2
		x, y = 1 - radius + math.cos(angle) * radius, radius + math.sin(angle) * radius
	end
	if side == 1 then
		return Vector2.new(1 - y, x)
	elseif side == 2 then
		return Vector2.new(1 - x, 1 - y)
	elseif side == 3 then
		return Vector2.new(y, 1 - x)
	end
	return Vector2.new(x, y)
end

local function makeShine(parent: Frame): (Frame, UIGradient)
	local shine = Theme.MakeFrame(parent, "Shine", WHITE, 12)
	shine.Size = UDim2.fromScale(1, 1)
	shine.ZIndex = 3
	shine.Visible = false
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 30
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.32, 1),
		NumberSequenceKeypoint.new(0.43, 0.4),
		NumberSequenceKeypoint.new(0.52, 1),
		NumberSequenceKeypoint.new(0.58, 0.66),
		NumberSequenceKeypoint.new(0.67, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = shine
	return shine, gradient
end

local RarityCard = { MaxFrameReach = MAX_FRAME_REACH }

function RarityCard.new(parent: Instance, initialCard: Card, slotBorder: Color3?): View
	local root = Theme.MakeFrame(parent, "RarityCard", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	local design = Theme.MakeFrame(root, "Design", nil, 0)
	design.Size = UDim2.fromOffset(SIZE, SIZE)
	design.AnchorPoint = Vector2.new(0.5, 0.5)
	design.Position = UDim2.fromScale(0.5, 0.5)
	local scale = Instance.new("UIScale")
	scale.Parent = design
	local function resize()
		local s = root.AbsoluteSize
		local inherited = 1
		local node: Instance? = root
		while node and node:IsA("GuiObject") do
			local parentScale = node:FindFirstChildOfClass("UIScale")
			if parentScale then
				inherited *= parentScale.Scale
			end
			node = node.Parent
		end
		scale.Scale = math.max(0.001, math.min(s.X, s.Y) / (SIZE * math.max(0.001, inherited)))
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()

	local radius = if slotBorder then 23 else 12
	local portrait = Theme.MakeFrame(design, "Portrait", Color3.fromHex("26243A"), radius)
	portrait.Size = UDim2.fromScale(1, 1)
	portrait.ClipsDescendants = true
	local case = portrait
	if slotBorder then
		case = Theme.MakeFrame(design, "CaseBorder", nil, radius)
		case.Size = UDim2.fromScale(1, 1)
		case.ZIndex = 2
	end
	local image = sprite(portrait, "Character", 2)
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Crop
	Theme.AddCorner(image, radius)
	local initials = Style.Text(portrait, "Initials", 90, WHITE, Style.TitleFont)
	initials.Position = UDim2.fromScale(0.15, 0.22)
	initials.Size = UDim2.fromScale(0.7, 0.45)
	local shine, shineGradient = makeShine(portrait)
	local fade = Theme.MakeFrame(portrait, "WhiteFade", WHITE, 12)
	fade.Size = UDim2.fromScale(1, 1)
	fade.ZIndex = 4
	fade.Visible = slotBorder == nil
	local fadeGradient = Instance.new("UIGradient")
	fadeGradient.Rotation = 90
	fadeGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	fadeGradient.Parent = fade
	if slotBorder then
		local edge = Theme.AddStroke(case, 12, INK)
		edge.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		local lip = Theme.AddStroke(case, 5, slotBorder)
		lip.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		lip.ZIndex = 1
	else
		Theme.AddStroke(case, 3, INK)
	end
	local blueLip = Theme.AddStroke(case, 2, Rarity.Details.rare.light)
	blueLip.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local blueGlow = Theme.AddStroke(case, 5, Rarity.Details.rare.color, 0.62)
	local name = text(design, "CharacterName", 241, 37, WHITE, INK, 3)
	local series = text(design, "Series", 279, 17, Color3.fromHex("8A8A99"), WHITE, 1)
	local rarity = text(design, "RarityName", 298, 26, WHITE, INK, 3)
	name.Visible, series.Visible, rarity.Visible = slotBorder == nil, slotBorder == nil, slotBorder == nil
	local rarityGradient = Instance.new("UIGradient")
	rarityGradient.Rotation = 90
	rarityGradient.Color = ColorSequence.new(Rarity.Details.legendary.color, Rarity.Details.legendary.light)
	rarityGradient.Parent = rarity

	local aura = sprite(design, "AnimatedFrame", 3)
	local bolt = sprite(design, "Lightning", 4)
	bolt.Size = UDim2.fromOffset(43, 43)
	local sparks: { ImageLabel } = {}
	local kind = "common"
	local elapsed, lastFrame = 0, -1
	local nextBolt, boltEnds = 0.4, 0
	local wantsMotion = false

	local function flip(index: number)
		local pages = FRAMES[kind]
		if not pages or lastFrame == index then
			return
		end
		lastFrame = index
		local slot = index % 4
		aura.Image = pages[index // 4 + 1]
		aura.ImageRectOffset = Vector2.new(slot % 2, slot // 2) * 512
		aura.ImageRectSize = Vector2.new(512, 512)
	end
	local function reset()
		elapsed, lastFrame = 0, -1
		nextBolt, boltEnds = 0.4, 0
		flip(0)
		bolt.Visible, shine.Visible = false, false
		for _, dot in sparks do
			dot.Visible = false
		end
	end
	local function update(dt: number)
		elapsed += dt
		if kind == "rare" then
			for i, dot in sparks do
				local phase = ((i - 1) // 4) * 0.5
				local lag = ((i - 1) % 4) * 0.012
				local p = edgePoint(elapsed / RARE_LAP + phase - lag)
				dot.Position = UDim2.fromScale(p.X, p.Y)
				dot.Visible = true
			end
			return
		end
		flip(math.floor(elapsed * FRAME_FPS) % 8)
		if kind == "epic" and elapsed >= nextBolt then
			local point = edgePoint(rng:NextNumber())
			bolt.Position = UDim2.fromScale(point.X, point.Y)
			bolt.Rotation = rng:NextInteger(0, 359)
			effect(bolt, rng:NextInteger(0, 4))
			boltEnds = elapsed + rng:NextNumber(1, 2) / FRAME_FPS
			nextBolt = elapsed + rng:NextNumber(0.3, 0.6)
		end
		bolt.Visible = kind == "epic" and elapsed < boltEnds
		local period = if kind == "legendary" then 2.2 else 3
		local firstShine = if kind == "legendary" then 1.5 else 0.9
		local phase = (elapsed - firstShine) % period
		shine.Visible = slotBorder == nil and elapsed >= firstShine and phase <= SHINE_SECONDS
		if shine.Visible then
			shineGradient.Offset = Vector2.new(-1.15 + 2.3 * phase / SHINE_SECONDS, 0)
		end
	end

	local function untrack()
		playing[root] = nil
		disconnectIdle()
	end
	local function track()
		if wantsMotion and kind ~= "common" and not playing[root] then
			playing[root] = { update = update, reset = reset, visible = false }
			runEffects()
		end
	end
	local view = {} :: View
	view.root = root
	function view.SetCard(card: Card)
		untrack()
		kind = if Rarity.Rank(card.rarity) > 0 then card.rarity else "common"
		local info = Rarity.Get(kind)
		root:SetAttribute("Rarity", kind)
		name.Text, series.Text, rarity.Text = card.name, card.anime, info.name
		rarity.TextColor3 = if kind == "epic" then info.color else info.light
		rarityGradient.Enabled = kind == "legendary"
		if rarityGradient.Enabled then
			rarity.TextColor3 = WHITE
		end
		initials.Text = string.match(card.name, "%w") or "?"
		initials.TextColor3 = info.light
		image.Visible = card.image ~= "" and card.image ~= "PLACEHOLDER"
		image.Image = if image.Visible then card.image else ""
		local crop = card.imageRect
		image.ImageRectOffset = if crop then Vector2.new(crop.x, crop.y) else Vector2.zero
		image.ImageRectSize = if crop then Vector2.new(crop.size, crop.size) else Vector2.zero
		blueLip.Enabled = kind == "rare"
		blueGlow.Enabled = blueLip.Enabled
		aura.Visible = FRAMES[kind] ~= nil
		local reach = if kind == "legendary" then MAX_FRAME_REACH else 1.24
		aura.Size = UDim2.fromScale(reach, reach)
		if kind == "rare" and #sparks == 0 then
			for i = 1, 8 do
				local dot = sprite(design, "Spark", 6)
				local lag = (i - 1) % 4
				local size = 22 - lag * 4
				dot.Size = UDim2.fromOffset(size, size)
				dot.ImageColor3 = if lag == 0 then WHITE else Rarity.Details.rare.light
				dot.ImageTransparency = lag * 0.21
				effect(dot, 5)
				table.insert(sparks, dot)
			end
		end
		reset()
		track()
	end
	function view.Play()
		wantsMotion = true
		track()
	end
	function view.Stop()
		wantsMotion = false
		untrack()
		reset()
	end
	function view.Destroy()
		untrack()
		root:Destroy()
	end
	root.Destroying:Connect(untrack)
	view.SetCard(initialCard)
	return view
end

return RarityCard
