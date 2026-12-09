--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local ChairModels = require(ReplicatedStorage.Shared.ChairModels)
local RankingDisplay = require(script.Parent.RankingDisplay)
local Progression = require(script.Parent.ProgressionService)
local Cards = require(script.Parent.Parent.Data.Cards)
local updated = ReplicatedStorage.Remotes.LobbyUpdated :: RemoteEvent
local effects = ReplicatedStorage.Remotes.MatchEffect :: RemoteEvent

local LobbyWorld = {}

local PANELS = {
	{ "Skins", "CHAIR SHOWROOM", -31, -15 },
	{ "Shop", "EXCLUSIVES & BUNDLES", -26, 13 },
	{ "Free", "FREE GIFT", 28, 12 },
	{ "Vote", "SUPPORT & VOTE", -17, -23 },
	{ "Feedback", "MAILBOX", 0, -23 },
	{ "Toy", "FOAM GLOVE", -26, 19 },
	{ "Ranks", "LEADERBOARDS", 0, 15 },
}

local function makeSign(parent: Instance, name: string, position: Vector3, width: number, height: number, text: string)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored, part.CanCollide, part.CanTouch = true, false, false
	part.Size = Vector3.new(2.4, 0.6, 2.4)
	part.Position = position
	part.Color = Color3.fromRGB(31, 107, 255)
	part.Material = Enum.Material.Neon
	part.Parent = parent

	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(width, height)
	board.StudsOffset = Vector3.new(0, 2.55, 0)
	board.MaxDistance = 36
	board.AlwaysOnTop = true
	board:AddTag("ArenaBillboard")
	board.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(11, 22, 64)
	label.BackgroundTransparency = 0.16
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.Parent = board
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 9)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromHex("4FA3FF")
	stroke.Thickness = 2
	stroke.Parent = label
	return part, label
end

-- Mailbox colours (Look & feel: electric blue, navy outlines, chunky toy shapes).
local MAIL_BLUE = Color3.fromRGB(31, 92, 230) -- royal-blue shell
local MAIL_RIM = Color3.fromRGB(90, 180, 255) -- thin bright rim around the front panel
local MAIL_NAVY = Color3.fromRGB(14, 26, 78) -- recessed front panel
local MAIL_SLOT = Color3.fromRGB(226, 238, 255)
local MAIL_FLAG = Color3.fromRGB(235, 40, 48)
local MAIL_WOOD = Color3.fromRGB(92, 58, 36)
local MAIL_FOOT = Color3.fromRGB(128, 134, 148)

-- Box measurements (studs). The front (mail slot) faces +Z, the centre aisle.
local BOX_WIDTH = 1.6
local BOX_DEPTH = 2.3
local BOX_WALL = 0.75 -- flat sides below the rounded top
local POST_HEIGHT = 2.2
local FOOT_HEIGHT = 0.25

local function mailPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local item = Instance.new("Part")
	item.Name = name
	item.Shape = shape or Enum.PartType.Block
	item.Size = size
	item.CFrame = cframe
	item.Color = color
	item.Material = material or Enum.Material.SmoothPlastic
	item.TopSurface, item.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	item.Anchored, item.CanCollide, item.CanTouch, item.CanQuery = true, false, false, false
	item.CastShadow = true
	item.Parent = parent
	return item
end

-- A flat "tombstone" (rectangle with a half-circle on top) facing +Z: the shape of the
-- box's front. `bottom` is its lower edge; `z` its depth.
local function archPanel(
	parent: Instance,
	name: string,
	at: CFrame,
	width: number,
	wall: number,
	thick: number,
	color: Color3
)
	mailPart(parent, name .. "Wall", Vector3.new(width, wall, thick), at * CFrame.new(0, wall / 2, 0), color)
	-- A cylinder's axis is X: turn it to face +Z.
	mailPart(
		parent,
		name .. "Arch",
		Vector3.new(thick, width, width),
		at * CFrame.new(0, wall, 0) * CFrame.Angles(0, math.rad(90), 0),
		color,
		nil,
		Enum.PartType.Cylinder
	)
end

-- The walk-up feedback mailbox: a royal-blue box with a rounded top on one dark wooden
-- post and a low grey foot, a red flag on its side, and the FEEDBACK sign floating above.
local function buildMailbox(base: Part, label: TextLabel)
	base.Name = "FeedbackMailbox"
	-- Stand on the real floor (the hall platform sits above the lobby anchor).
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { base.Parent :: Instance }
	local hit = workspace:Raycast(base.Position + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), params)
	local floor = if hit then hit.Position.Y else base.Position.Y - 0.15
	local ground = CFrame.new(base.Position.X, floor, base.Position.Z)

	-- The base part is the low grey foot (it also carries the prompt and the sign).
	base.Size = Vector3.new(1.5, FOOT_HEIGHT, 1.1)
	base.CFrame = ground * CFrame.new(0, FOOT_HEIGHT / 2, 0)
	base.Color = MAIL_FOOT
	base.Material = Enum.Material.SmoothPlastic
	base.Transparency = 0
	base.CanCollide = true
	local model = Instance.new("Model")
	model.Name = "Mailbox"
	model.Parent = base

	-- One narrow wooden post, centred under the box.
	mailPart(
		model,
		"Post",
		Vector3.new(0.42, POST_HEIGHT, 0.42),
		ground * CFrame.new(0, FOOT_HEIGHT + POST_HEIGHT / 2, 0),
		MAIL_WOOD,
		Enum.Material.Wood
	)

	-- Shell: flat sides with a half-cylinder roof running front to back.
	local bottom = FOOT_HEIGHT + POST_HEIGHT
	local boxBase = ground * CFrame.new(0, bottom, 0)
	mailPart(
		model,
		"Body",
		Vector3.new(BOX_WIDTH, BOX_WALL, BOX_DEPTH),
		boxBase * CFrame.new(0, BOX_WALL / 2, 0),
		MAIL_BLUE
	)
	mailPart(
		model,
		"Roof",
		Vector3.new(BOX_DEPTH, BOX_WIDTH, BOX_WIDTH),
		boxBase * CFrame.new(0, BOX_WALL, 0) * CFrame.Angles(0, math.rad(90), 0),
		MAIL_BLUE,
		nil,
		Enum.PartType.Cylinder
	)

	-- Front: thin bright rim around a navy panel, with a pale slot near the top.
	local front = boxBase * CFrame.new(0, 0, BOX_DEPTH / 2)
	-- Concentric with the roof: a band of blue shell, then the thin rim, then the panel.
	archPanel(model, "Rim", front * CFrame.new(0, 0.1, 0.02), BOX_WIDTH - 0.22, BOX_WALL - 0.1, 0.04, MAIL_RIM)
	archPanel(model, "Panel", front * CFrame.new(0, 0.16, 0.035), BOX_WIDTH - 0.34, BOX_WALL - 0.16, 0.04, MAIL_NAVY)
	mailPart(
		model,
		"Slot",
		Vector3.new(0.64, 0.13, 0.03),
		front * CFrame.new(0, BOX_WALL + 0.32, 0.06),
		MAIL_SLOT,
		Enum.Material.Neon
	)

	-- A small red flag, raised on the right side near the front.
	local side = boxBase * CFrame.new(BOX_WIDTH / 2 + 0.05, 0, BOX_DEPTH / 2 - 0.55)
	mailPart(model, "FlagArm", Vector3.new(0.08, 0.95, 0.12), side * CFrame.new(0, BOX_WALL + 0.25, 0), MAIL_FLAG)
	mailPart(model, "Flag", Vector3.new(0.08, 0.34, 0.46), side * CFrame.new(0, BOX_WALL + 0.56, 0.2), MAIL_FLAG)
	mailPart(model, "FlagPin", Vector3.new(0.06, 0.16, 0.16), side * CFrame.new(-0.02, BOX_WALL - 0.05, 0), MAIL_NAVY)

	-- Floating sign centred above the box: FEEDBACK, then a smaller light-blue line.
	local sign = label.Parent :: BillboardGui
	sign.Name = "FeedbackSign"
	sign.StudsOffset = Vector3.zero
	sign.StudsOffsetWorldSpace = Vector3.new(0, bottom + BOX_WALL + BOX_WIDTH / 2 - FOOT_HEIGHT / 2 + 1.55, 0)
	sign.Size = UDim2.new(5.2, 70, 1.9, 24) -- mostly studs, with a pixel floor for the far walkway
	sign.MaxDistance = 70
	sign.AlwaysOnTop = false -- part of the room: the box and nearby stands can hide it
	sign.LightInfluence = 0
	label:Destroy()
	local function signLine(name: string, text: string, y: number, height: number, color: Color3, outline: number)
		local line = Instance.new("TextLabel")
		line.Name = name
		line.BackgroundTransparency = 1
		line.AnchorPoint = Vector2.new(0.5, 0)
		line.Position = UDim2.fromScale(0.5, y)
		line.Size = UDim2.fromScale(1, height)
		line.Font = Enum.Font.FredokaOne
		line.TextScaled = true
		line.Text = text
		line.TextColor3 = color
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(11, 22, 64)
		stroke.Thickness = outline
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = line
		line.Parent = sign
	end
	signLine("Title", "FEEDBACK", 0, 0.66, Color3.new(1, 1, 1), 4)
	signLine("Subtitle", "Tell us what you think!", 0.62, 0.34, Color3.fromRGB(150, 210, 255), 3)
end

-- Challenger Vote station: a red gate over a glowing gold vote board, two low angled
-- portrait pads in front (one per configured candidate) and a small "like the game"
-- side sign. Built here so it lives in the repo; it takes the place (and spot) of the
-- Studio stand. The board's numbers, the pad prompts' text, the YOUR VOTE marker and the
-- Like & Vote dialog are drawn per player by VoteStationController; votes still go
-- through the existing "Vote" request (one per player per week, counted per server).
local GATE_RED = Color3.fromRGB(220, 44, 44)
local GATE_DARK = Color3.fromRGB(42, 30, 40)
local BOARD_GOLD = Color3.fromRGB(248, 196, 64)
local GLOW_GOLD = Color3.fromRGB(255, 214, 60)
-- Accent per candidate (LobbyCatalog.VoteOptions order): Storm Sentinel, Solar Striker.
local PAD_ACCENTS = { Color3.fromRGB(79, 163, 255), Color3.fromRGB(255, 160, 30) }
local PAD_ART = { "ability", "strength" } -- Art sheet cells used as the candidates' portraits

local function floorBelow(position: Vector3, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), params)
	return if hit then hit.Position.Y else position.Y
end

local function buildVoteStation(folder: Instance, centre: Vector3, ignore: { Instance })
	local floor = floorBelow(centre, ignore)
	-- Faces +Z (the walkway): a part's Front face looks along its LookVector.
	local ground = CFrame.new(centre.X, floor, centre.Z) * CFrame.Angles(0, math.pi, 0)
	local station = Instance.new("Model")
	station.Name = "ChallengerVote"
	station.Parent = folder
	local function piece(
		name: string,
		size: Vector3,
		at: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		local item = mailPart(station, name, size, ground * at, color, material, shape)
		item.CanCollide = name == "Board" or name == "PillarBase"
		return item
	end
	-- In this frame +Z points away from the walkway, so "behind" is +Z.
	local behind = 1.3

	-- Gate: two red pillars on dark bases, a tie beam and a two-layer top beam.
	for _, side in { -1, 1 } do
		piece("PillarBase", Vector3.new(1.4, 0.6, 1.4), CFrame.new(side * 5.3, 0.3, behind), GATE_DARK)
		piece(
			"Pillar",
			Vector3.new(7.6, 0.9, 0.9),
			CFrame.new(side * 5.3, 4.4, behind) * CFrame.Angles(0, 0, math.rad(90)),
			GATE_RED,
			nil,
			Enum.PartType.Cylinder
		)
		-- Upturned ends of the top beam.
		piece(
			"BeamTip",
			Vector3.new(1.8, 0.38, 1.3),
			CFrame.new(side * 7.25, 8.52, behind) * CFrame.Angles(0, 0, math.rad(side * 9)),
			GATE_DARK
		)
	end
	piece("TieBeam", Vector3.new(11.6, 0.5, 0.6), CFrame.new(0, 6.75, behind), GATE_RED)
	piece("Strut", Vector3.new(0.6, 1.0, 0.5), CFrame.new(0, 7.35, behind), GATE_RED)
	piece("TopBeam", Vector3.new(12.6, 0.55, 1.0), CFrame.new(0, 7.95, behind), GATE_RED)
	piece("TopCap", Vector3.new(12.8, 0.38, 1.3), CFrame.new(0, 8.4, behind), GATE_DARK)

	-- CHALLENGER VOTE title across the tie beam.
	local titlePart = piece("TitlePlate", Vector3.new(10, 1.2, 0.05), CFrame.new(0, 7.0, behind - 0.45), GATE_DARK)
	titlePart.Transparency = 1
	local titleGui = Instance.new("SurfaceGui")
	titleGui.Name = "Title"
	titleGui.Face = Enum.NormalId.Front
	titleGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	titleGui.PixelsPerStud = 50
	titleGui.LightInfluence = 0
	titleGui.Parent = titlePart
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 1)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Text = "CHALLENGER VOTE"
	title.TextColor3 = Color3.fromRGB(255, 226, 60)
	title.Parent = titleGui
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Color3.fromRGB(11, 22, 64)
	titleStroke.Thickness = 5
	titleStroke.LineJoinMode = Enum.LineJoinMode.Round
	titleStroke.Parent = title

	-- The board: gold panel with a neon glow frame behind, on two short dark posts.
	local glow = piece("Glow", Vector3.new(9.4, 5.6, 0.25), CFrame.new(0, 3.4, 0.2), GLOW_GOLD, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = GLOW_GOLD
	light.Brightness = 1.2
	light.Range = 11
	light.Parent = glow
	local board = piece("Board", Vector3.new(8.8, 5.0, 0.35), CFrame.new(0, 3.4, 0), BOARD_GOLD)
	board:SetAttribute("ChallengerBoard", true)
	for _, side in { -1, 1 } do
		piece("BoardPost", Vector3.new(0.7, 0.95, 0.7), CFrame.new(side * 3.2, 0.48, 0.1), GATE_DARK)
		piece("PostBand", Vector3.new(0.82, 0.18, 0.82), CFrame.new(side * 3.2, 0.8, 0.1), GATE_RED)
		-- Sparkles drifting at the board's feet (the client turns them off with reduced effects).
		local spot = Instance.new("Attachment")
		spot.Name = "Sparkles"
		spot.Position = Vector3.new(side * 3.6, -2.2, -0.3)
		spot.Parent = board
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "VoteSparkles"
		sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkles.Color = ColorSequence.new(Color3.fromRGB(255, 236, 120))
		sparkles.LightEmission = 1
		sparkles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.32),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparkles.Lifetime = NumberRange.new(1.2, 1.8)
		sparkles.Rate = 3
		sparkles.Speed = NumberRange.new(0.3, 0.9)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Acceleration = Vector3.new(0, 0.6, 0)
		sparkles:AddTag("VoteSparkles")
		sparkles.Parent = spot
	end

	-- Two low angled portrait pads in front of the board.
	for i, name in Catalog.VoteOptions do
		local x = if i == 1 then 1.9 else -1.9 -- candidate 1 on the left as seen from the walkway
		local accent = PAD_ACCENTS[i]
		local pad = piece("Pad" .. i, Vector3.new(2.7, 0.3, 2.7), CFrame.new(x, 0.15, -3.6), accent)
		pad.CanCollide = true
		pad:SetAttribute("VoteOption", i)
		-- The portrait plate lies almost flat, tilted 16 degrees up toward the walkway. Its
		-- Front face carries the portrait, with "up" pointing away from the walkway so it
		-- reads the right way round for someone walking up.
		local plate = piece(
			"Portrait" .. i,
			Vector3.new(2.3, 2.3, 0.16),
			CFrame.new(x, 0.45, -3.6) * CFrame.Angles(math.rad(74), 0, 0),
			Color3.fromRGB(250, 246, 236)
		)
		local face = Instance.new("SurfaceGui")
		face.Name = "PortraitFace"
		face.Face = Enum.NormalId.Front
		face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		face.PixelsPerStud = 60
		face.LightInfluence = 0.2
		face.Parent = plate
		local back = Instance.new("Frame")
		back.Size = UDim2.new(1, -14, 1, -14)
		back.Position = UDim2.fromOffset(7, 7)
		back.BackgroundColor3 = Color3.new(1, 1, 1)
		back.BorderSizePixel = 0
		back.Parent = face
		local fill = Instance.new("UIGradient")
		fill.Color =
			ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.25), accent:Lerp(Color3.fromRGB(11, 22, 64), 0.55))
		fill.Rotation = 90
		fill.Parent = back
		local portrait = Instance.new("ImageLabel")
		portrait.Name = "Portrait"
		portrait.BackgroundTransparency = 1
		portrait.AnchorPoint = Vector2.new(0.5, 0.5)
		portrait.Position = UDim2.fromScale(0.5, 0.42)
		portrait.Size = UDim2.fromScale(0.72, 0.72)
		portrait.Image = "rbxassetid://116426301127887" -- the UI art sheet (client/UI/Art.luau)
		portrait.ImageRectOffset = (if PAD_ART[i] == "ability" then Vector2.new(0, 1) else Vector2.new(1, 0)) * 256
		portrait.ImageRectSize = Vector2.new(256, 256)
		portrait.ScaleType = Enum.ScaleType.Fit
		portrait.Parent = back
		local plateName = Instance.new("TextLabel")
		plateName.BackgroundTransparency = 1
		plateName.AnchorPoint = Vector2.new(0.5, 1)
		plateName.Position = UDim2.new(0.5, 0, 1, -6)
		plateName.Size = UDim2.new(1, -12, 0.2, 0)
		plateName.Font = Enum.Font.FredokaOne
		plateName.TextScaled = true
		plateName.TextColor3 = Color3.new(1, 1, 1)
		plateName.Text = string.upper(name)
		plateName.Parent = back
		local plateStroke = Instance.new("UIStroke")
		plateStroke.Color = Color3.fromRGB(11, 22, 64)
		plateStroke.Thickness = 2
		plateStroke.Parent = plateName

		-- Readable name floating just above the pad.
		local tag = Instance.new("Attachment")
		tag.Name = "NameTag"
		tag.Position = Vector3.new(0, 1.55, 0)
		tag.Parent = pad
		local nameSign = Instance.new("BillboardGui")
		nameSign.Name = "PadName"
		nameSign.Adornee = tag
		nameSign.Size = UDim2.new(2.6, 30, 0.45, 8)
		nameSign.MaxDistance = 45
		nameSign.LightInfluence = 0
		nameSign:AddTag("ArenaBillboard")
		nameSign.Parent = tag
		local nameText = Instance.new("TextLabel")
		nameText.BackgroundTransparency = 1
		nameText.Size = UDim2.fromScale(1, 1)
		nameText.Font = Enum.Font.FredokaOne
		nameText.TextScaled = true
		nameText.TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.35)
		nameText.Text = string.upper(name)
		nameText.Parent = nameSign
		local nameStroke = Instance.new("UIStroke")
		nameStroke.Color = Color3.fromRGB(11, 22, 64)
		nameStroke.Thickness = 3
		nameStroke.Parent = nameText

		-- Keyboard / gamepad / touch: the standard prompt. The voter's client handles it.
		local mount = Instance.new("Attachment")
		mount.Name = "VotePrompt"
		mount.Position = Vector3.new(0, 1.3, 0)
		mount.Parent = pad
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ChallengerPrompt"
		prompt.ActionText = "Vote"
		prompt.ObjectText = string.upper(name)
		prompt.MaxActivationDistance = 3.5 -- pads are 3.8 studs apart: only the one you stand at
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("VoteOption", i)
		prompt.Parent = mount
	end

	-- Small side sign: an optional reminder to like the game (no goals or promises).
	local signAt = CFrame.new(-7.6, 0, -1.2) * CFrame.Angles(0, math.rad(-22), 0)
	piece(
		"SignPost",
		Vector3.new(0.35, 2.6, 0.35),
		signAt * CFrame.new(0, 1.3, 0.1),
		Color3.fromRGB(92, 58, 36),
		Enum.Material.Wood
	)
	local sign =
		piece("LikeSign", Vector3.new(3.4, 1.9, 0.2), signAt * CFrame.new(0, 2.85, 0), Color3.fromRGB(245, 198, 80))
	local signGui = Instance.new("SurfaceGui")
	signGui.Name = "LikeSign"
	signGui.Face = Enum.NormalId.Front
	signGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	signGui.PixelsPerStud = 60
	signGui.LightInfluence = 0.2
	signGui.Parent = sign
	local function signText(text: string, y: number, height: number, color: Color3, outline: number)
		local line = Instance.new("TextLabel")
		line.BackgroundTransparency = 1
		line.Position = UDim2.new(0, 10, y, 0)
		line.Size = UDim2.new(1, -20, height, 0)
		line.Font = Enum.Font.FredokaOne
		line.TextScaled = true
		line.TextWrapped = true
		line.Text = text
		line.TextColor3 = color
		line.Parent = signGui
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(11, 22, 64)
		stroke.Thickness = outline
		stroke.Parent = line
	end
	signText("LIKE THE GAME!", 0.06, 0.34, Color3.fromRGB(150, 255, 70), 3)
	signText("Enjoying the game? Give it a thumbs-up on Roblox!", 0.44, 0.5, Color3.new(1, 1, 1), 2)
end

local function attachNameplate(player: Player, character: Model)
	local head = character:WaitForChild("Head", 5)
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "ArenaTitle"
	gui.MaxDistance = 32
	gui.Size = UDim2.fromOffset(180, 34)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.45, 0)
	gui.AlwaysOnTop = true
	gui:AddTag("ArenaBillboard")
	gui.Parent = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.TextStrokeTransparency = 0.15
	label.TextColor3 = Color3.fromRGB(255, 210, 31)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Size = UDim2.fromScale(1, 1)
	label.Parent = gui
	local function show()
		local streak = player:GetAttribute("LobbyStreak") or 0
		local leader = player:GetAttribute("LobbyStreakLeader") == true
		label.Text = string.format(
			"%s%s · $%s",
			if leader then "★ " else "",
			player:GetAttribute("LobbyTitle") or "Rookie",
			player:GetAttribute("LobbyCash") or 0
		)
		if (streak :: number) > 1 then
			label.Text ..= " · " .. tostring(streak) .. "W"
		end
	end
	show()
	local connections = {}
	for _, attr in { "LobbyStreak", "LobbyTitle", "LobbyCash", "LobbyStreakLeader" } do
		table.insert(connections, player:GetAttributeChangedSignal(attr):Connect(show))
	end
	gui.Destroying:Connect(function()
		for _, con in connections do
			con:Disconnect()
		end
	end)
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		attachNameplate(player, character)
	end)
	local character = player.Character
	if character then
		task.spawn(attachNameplate, player, character)
	end
end

local function giveToy(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if
		not backpack
		or backpack:FindFirstChild("Foam Glove")
		or (player.Character and player.Character:FindFirstChild("Foam Glove"))
	then
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = "Foam Glove"
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Ball
	handle.Color = Color3.fromRGB(255, 210, 31)
	handle.Material = Enum.Material.SmoothPlastic
	handle.Size = Vector3.new(0.75, 0.75, 0.75)
	handle.Massless, handle.CanCollide, handle.CanTouch = true, false, false
	handle.Parent = tool
	local last = -3
	tool.Activated:Connect(function()
		local character = player.Character
		if not character or tool.Parent ~= character or player:GetAttribute("InCardMatch") or os.clock() - last < 3 then
			return
		end
		last = os.clock()
		local origin = character:GetPivot().Position
		for _, other in Players:GetPlayers() do
			local target = other.Character
			if
				target
				and not other:GetAttribute("InCardMatch")
				and (target:GetPivot().Position - origin).Magnitude < 8
			then
				effects:FireClient(other, "Bonk")
			end
		end
	end)
	tool.Parent = backpack
end

function LobbyWorld.Init()
	local index = Instance.new("Folder")
	index.Name = "PublicCardIndex"
	for _, card in Cards.GetUniverseCards(nil) do
		local item = Instance.new("StringValue")
		item.Name = card.id
		item.Value = card.name
		item:SetAttribute("Series", card.anime)
		item:SetAttribute("Portrait", card.image)
		item:SetAttribute("Tier", Cards.GetTier(card))
		if card.imageRect then
			item:SetAttribute("RectX", card.imageRect.x)
			item:SetAttribute("RectY", card.imageRect.y)
			item:SetAttribute("RectSize", card.imageRect.size)
		end
		item.Parent = index
	end
	index.Parent = ReplicatedStorage
end

function LobbyWorld.Start()
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	local folder = Instance.new("Folder")
	folder.Name = "ArenaLobbyStations"
	folder.Parent = workspace
	local anchor = workspace:FindFirstChild("ArenaLobbyAnchor", true)
	local origin = if anchor and anchor:IsA("BasePart") then anchor.Position else Vector3.new(0, 0, 0)
	local casino = workspace:FindFirstChild("Casino")
	local art = casino and casino:FindFirstChild("Lobby Art")
	local gallery = art and art:FindFirstChild("Showroom")
	local counter = gallery and gallery:FindFirstChild("Counter")
	local kiosks = art and art:FindFirstChild("Rankings")
	local stations = art and art:FindFirstChild("Concourse Stations")
	local labels = {}
	for _, spec in PANELS do
		local page, title = spec[1] :: string, spec[2] :: string
		local pos = origin + Vector3.new(spec[3] :: number, 0.6, spec[4] :: number)
		local display = stations and stations:FindFirstChild(page)
		local stationAnchor = display and display:FindFirstChild("PromptAnchor")
		if page == "Skins" and counter and counter:IsA("BasePart") then
			pos = counter.Position + Vector3.new(0, 0.45, 0)
		elseif page == "Ranks" and kiosks then
			pos = Vector3.new(-42, 1.5, -37)
		elseif stationAnchor and stationAnchor:IsA("BasePart") then
			pos = stationAnchor.Position
		end
		if page == "Vote" then
			-- Rebuilt in code (see buildVoteStation); the Studio stand only marks the spot.
			local centre = if display and display:IsA("Model") then display:GetPivot().Position else pos
			if display then
				display:Destroy()
			end
			buildVoteStation(folder, centre, { folder })
			continue
		end
		local part, label = makeSign(folder, page, pos, 160, 42, title)
		if page == "Skins" and counter then
			-- The authored counter supplies the geometry in the enlarged casino.
			part.Transparency = 1
		end
		if stationAnchor then
			part.Transparency = 1
			label.Visible = false
		end
		labels[page] = label
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = if page == "Feedback" then "Write feedback" else "Open"
		prompt.ObjectText = title
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 8
		if page == "Feedback" then
			buildMailbox(part, label)
			-- In front of the slot at chest height, well below the floating sign.
			local mount = Instance.new("Attachment")
			mount.Name = "MailboxPromptMount"
			mount.Position = Vector3.new(0, 2.6, 1.9)
			mount.Parent = part
			prompt.Parent = mount
		else
			prompt.Parent = part
		end
		prompt.Triggered:Connect(function(player)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if
				root
				and root:IsA("BasePart")
				and (root.Position - part.Position).Magnitude < 12
				and not player:GetAttribute("InCardMatch")
			then
				if page == "Toy" then
					giveToy(player)
				else
					updated:FireClient(player, { openPage = page })
				end
			end
		end)
		if page == "Skins" and not gallery then
			for i = 2, #Catalog.Skins do
				local skin = Catalog.Skins[i]
				local pivot = CFrame.new(pos + Vector3.new((i - 4.5) * 2.7, 1.8, -3))
				ChairModels.Create(skin.id, pivot).Parent = folder
			end
		end
	end

	local rankings = {}
	local displays = {}
	for i, entry in
		{
			{ "Cash", "cash" },
			{ "Wins", "wins" },
			{ "Streaks", "bestStreak" },
			{ "Playtime", "playtime" },
			{
				"Tower",
				"floor",
			},
		}
	do
		local panel = kiosks and kiosks:FindFirstChild(entry[2])
		if panel and panel:IsA("BasePart") then
			displays[entry[2]] = RankingDisplay.Create(panel, "TOP " .. string.upper(entry[1]), entry[2])
			continue
		end
		local _, label = makeSign(folder, entry[1], origin + Vector3.new((i - 3) * 6, 2, 20), 139, 125, "")
		local leader = Instance.new("ImageLabel")
		leader.Name = "FirstPlace"
		leader.BackgroundColor3 = Color3.fromRGB(11, 22, 64)
		leader.Position = UDim2.new(0.5, -19, 0, -39)
		leader.Size = UDim2.fromOffset(38, 38)
		leader.Visible = false
		leader.Parent = label
		rankings[entry[2]] = { label = label, title = entry[1], leader = leader }
	end
	while true do
		local leader: Player? = nil
		local best = 1
		for _, player in Players:GetPlayers() do
			local streak = player:GetAttribute("LobbyStreak") or 0
			if (streak :: number) > best then
				best, leader = streak :: number, player
			end
		end
		for _, player in Players:GetPlayers() do
			player:SetAttribute("LobbyStreakLeader", player == leader)
		end
		local _, refresh = Catalog.GetStock(os.time())
		local left = math.max(0, refresh - os.time())
		labels.Skins.Text = string.format("CHAIR SHOWROOM\nNEW STOCK %02d:%02d", math.floor(left / 60), left % 60)
		local current = Progression.GetRankings()
		for key, update in displays do
			update(current[key])
		end
		for key, info in rankings do
			local lines = { "TOP " .. string.upper(info.title) }
			for i, entry in current[key] or {} do
				if i > 5 then
					break
				end
				table.insert(
					lines,
					string.format(
						"%d. %s · %s",
						i,
						entry.name,
						if key == "playtime" then math.floor(entry.score / 60) .. "m" else tostring(entry.score)
					)
				)
			end
			info.label.Text = table.concat(lines, "\n")
			local first = current[key] and current[key][1]
			info.leader.Visible = first ~= nil and type(first.userId) == "number" and first.userId > 0
			if info.leader.Visible then
				info.leader.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", first.userId)
			end
		end
		task.wait(1)
	end
end

return LobbyWorld
