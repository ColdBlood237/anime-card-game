--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local ChairModels = require(ReplicatedStorage.Shared.ChairModels)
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
local GATE_RED = Color3.fromRGB(187, 39, 49)
local GATE_EDGE = Color3.fromRGB(221, 56, 58)
local GATE_DARK = Color3.fromRGB(40, 35, 46)
local BOARD_GOLD = Color3.fromRGB(232, 175, 62)
local GLOW_GOLD = Color3.fromRGB(255, 222, 90)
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
		item.CanCollide = name == "BoardBack" or name == "PillarBase"
		return item
	end
	-- In this frame +Z points away from the walkway, so "behind" is +Z.
	local behind = 0.9

	-- The pillars sit behind the board. The collars and shallow, swept eaves
	-- give the gate a stronger silhouette when seen from the walkway.
	local function roundGatePiece(name: string, diameter: number, height: number, x: number, y: number, color: Color3)
		piece(
			name,
			Vector3.new(height, diameter, diameter),
			CFrame.new(x, y, behind) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			nil,
			Enum.PartType.Cylinder
		)
	end
	for _, side in { -1, 1 } do
		local x = side * 4.35
		roundGatePiece("PillarBase", 1.95, 0.62, x, 0.31, GATE_DARK)
		roundGatePiece("BaseCollar", 1.55, 0.2, x, 0.66, GATE_EDGE)
		roundGatePiece("Pillar", 1.34, 10.2, x, 5.57, GATE_RED)
		roundGatePiece("Capital", 1.7, 0.5, x, 10.54, GATE_EDGE)
		piece(
			"Eave",
			Vector3.new(1.8, 0.62, 1.72),
			CFrame.new(side * 7.68, 11.23, behind) * CFrame.Angles(0, 0, math.rad(side * 8)),
			GATE_RED
		)
		piece(
			"RoofTip",
			Vector3.new(1.8, 0.27, 2.15),
			CFrame.new(side * 8.18, 11.73, behind) * CFrame.Angles(0, 0, math.rad(side * 8)),
			GATE_DARK
		)
	end
	piece("TieBeam", Vector3.new(13.6, 0.86, 0.98), CFrame.new(0, 9.16, behind), GATE_RED)
	piece("TieBeamLip", Vector3.new(13.9, 0.13, 1.08), CFrame.new(0, 9.62, behind), GATE_EDGE)
	piece("Strut", Vector3.new(0.8, 1.5, 0.72), CFrame.new(0, 10.35, behind), GATE_RED)
	piece("TopBeam", Vector3.new(14.2, 0.76, 1.72), CFrame.new(0, 11.15, behind), GATE_RED)
	piece("TopCap", Vector3.new(15.1, 0.3, 2.15), CFrame.new(0, 11.65, behind), GATE_DARK)

	local titlePart = piece("TitlePlate", Vector3.new(9.2, 1.15, 0.05), CFrame.new(0, 9.85, 0), GATE_DARK)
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
	title.Text = "👍 LIKE & VOTE! 👍"
	title.TextColor3 = Color3.fromRGB(255, 226, 60)
	title.Parent = titleGui
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Color3.fromRGB(11, 22, 64)
	titleStroke.Thickness = 5
	titleStroke.LineJoinMode = Enum.LineJoinMode.Round
	titleStroke.Parent = title

	-- A slim lit edge around a solid gold housing, with the display inset from the edge.
	local boardHeight = 5.225
	piece("BoardBack", Vector3.new(11, 7.15, 0.46), CFrame.new(0, boardHeight, 0.05), BOARD_GOLD)
	local glow =
		piece("Glow", Vector3.new(10.92, 7.07, 0.13), CFrame.new(0, boardHeight, -0.2), GLOW_GOLD, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = GLOW_GOLD
	light.Brightness = 0.65
	light.Range = 9
	light.Parent = glow
	local board = piece("Board", Vector3.new(10.36, 6.51, 0.12), CFrame.new(0, boardHeight, -0.27), BOARD_GOLD)
	board:SetAttribute("ChallengerBoard", true)
	for _, side in { -1, 1 } do
		-- Sparkles drifting at the board's feet (the client turns them off with reduced effects).
		local spot = Instance.new("Attachment")
		spot.Name = "Sparkles"
		spot.Position = Vector3.new(side * 4.6, -3.2, -0.25)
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
		-- Match the portrait centers at 21% and 79% of the board face.
		local x = board.Size.X * 0.29 * (if i == 1 then 1 else -1)
		local accent = PAD_ACCENTS[i]
		local pad = piece("Pad" .. i, Vector3.new(4, 0.22, 4), CFrame.new(x, 0.11, -4.1), accent)
		pad.CanCollide = true
		pad:SetAttribute("VoteOption", i)
		-- The rear edge rises four degrees so the portrait faces the walkway.
		local plate = piece(
			"Portrait" .. i,
			Vector3.new(3.86, 3.86, 0.27),
			CFrame.new(x, 0.225, -4.1) * CFrame.Angles(math.rad(86), 0, 0),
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
		back.Size = UDim2.new(1, -12, 1, -12)
		back.Position = UDim2.fromOffset(6, 6)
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
		portrait.Position = UDim2.fromScale(0.5, 0.5)
		portrait.Size = UDim2.fromScale(0.9, 0.9)
		portrait.Image = "rbxassetid://116426301127887" -- the UI art sheet (client/UI/Art.luau)
		portrait.ImageRectOffset = (if PAD_ART[i] == "ability" then Vector2.new(0, 1) else Vector2.new(1, 0)) * 256
		portrait.ImageRectSize = Vector2.new(256, 256)
		portrait.ScaleType = Enum.ScaleType.Fit
		portrait.Parent = back

		-- Readable name floating just above the pad.
		local tag = Instance.new("Attachment")
		tag.Name = "NameTag"
		tag.Position = Vector3.new(0, 1.88, 1.3)
		tag.Parent = pad
		local nameSign = Instance.new("BillboardGui")
		nameSign.Name = "PadName"
		nameSign.Adornee = tag
		nameSign.Size = UDim2.new(3.2, 28, 0.45, 8)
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
		mount.Position = Vector3.new(0, 1.3, -0.35)
		mount.Parent = pad
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ChallengerPrompt"
		prompt.ActionText = "Vote"
		prompt.ObjectText = string.upper(name)
		prompt.MaxActivationDistance = 3.5
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("VoteOption", i)
		prompt.Parent = mount
	end

	-- Small side sign: an optional reminder to like the game (no goals or promises).
	local signAt = CFrame.new(-9.45, 0, -1.35) * CFrame.Angles(0, math.rad(-13), 0)
	piece(
		"SignPost",
		Vector3.new(0.5, 2.55, 0.48),
		signAt * CFrame.new(0, 1.275, 0.1),
		Color3.fromRGB(92, 58, 36),
		Enum.Material.Wood
	)
	piece(
		"SignFrame",
		Vector3.new(6.7, 3, 0.24),
		signAt * CFrame.new(0, 3.65, 0),
		Color3.fromRGB(72, 45, 39),
		Enum.Material.Wood
	)
	local sign = piece(
		"LikeSign",
		Vector3.new(6.43, 2.73, 0.08),
		signAt * CFrame.new(0, 3.65, -0.13),
		Color3.fromRGB(230, 187, 99)
	)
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
	signText("Enjoying the game?\nGive it a thumbs-up on Roblox!", 0.44, 0.5, Color3.new(1, 1, 1), 3)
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
	local lobby = workspace:FindFirstChild("Lobby")
	local art = lobby and lobby:FindFirstChild("Lobby Art")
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
			pos = Vector3.new(-9, 1.5, -33)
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
			-- The authored lobby counter supplies the showroom geometry.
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
				elseif page == "Feedback" then
					updated:FireClient(player, { writeFeedback = true })
				else
					updated:FireClient(player, { openPage = page })
				end
			end
		end)
		if page == "Feedback" then
			buildMailbox(part, label)
			-- In front of the slot at chest height, well below the floating sign.
			local mount = Instance.new("Attachment")
			mount.Name = "MailboxPromptMount"
			mount.Position = Vector3.new(0, 2.6, 1.9)
			mount.Parent = part
			prompt.Name = "WriteFeedback"
			prompt.Parent = mount
		else
			prompt.Parent = part
		end
		if page == "Skins" and not gallery then
			for i = 2, #Catalog.Skins do
				local skin = Catalog.Skins[i]
				local pivot = CFrame.new(pos + Vector3.new((i - 4.5) * 2.7, 1.8, -3))
				ChairModels.Create(skin.id, pivot).Parent = folder
			end
		end
	end

	-- The world leaderboards are built by LeaderboardService.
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
		task.wait(1)
	end
end

return LobbyWorld
