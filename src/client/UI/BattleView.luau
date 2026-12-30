--!strict
-- The battle and result screens.
--
-- Showdown: each player's column (Roblox avatar, name, the five attribute rows with the
-- assigned card, and an AVG SCORE). Each clash pops both rows of one attribute, counts the
-- stats up and updates the averages. After the last clash the loser drops out and the
-- winner screen shows: crown, grade badge, the winner's build, a stat radar chart, and
-- Rematch / Leave buttons. Icons come from the Blender art sheet (Art.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Categories = require(ReplicatedStorage.Shared.ShowdownCategories)
local Config = require(ReplicatedStorage.Shared.Config)
local BotAvatar = require(ReplicatedStorage.Shared.BotAvatar)
local Art = require(script.Parent.Art)
local ArenaAudio = require(script.Parent.ArenaAudio)
local CardView = require(script.Parent.CardView)
local VersusBadge = require(script.Parent.VersusBadge)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)
local WinnerRadar = require(script.Parent.WinnerRadar)

-- The "Look & feel" palette (Style.luau), under the names this file uses.
local S = Style.Colors
local COLORS = {
	white = S.white,
	cream = Color3.fromRGB(238, 243, 255),
	ink = S.navy,
	muted = Color3.fromRGB(84, 96, 140),
	lemon = S.yellow,
	mint = S.green,
	pink = Color3.fromRGB(255, 120, 110),
	berry = S.red,
	sky = S.blueLight,
	lavender = S.purple,
	peach = S.yellowDark,
}
-- You are always blue, the opponent red.
local YOU_COLORS = { top = S.blueLight, bottom = S.blue }
local THEM_COLORS = { top = Color3.fromRGB(255, 120, 110), bottom = S.redDark }
-- Revealed stat numbers: gold for a won clash (briefly), pale red for a lost one.
local STAT_WIN = Color3.fromHex("FFD21F")
local STAT_LOSE = Color3.fromRGB(255, 170, 170)
local OUTLINE = Color3.fromHex("0A0A12")
local CONFETTI = {
	COLORS.pink,
	COLORS.lemon,
	COLORS.mint,
	COLORS.sky,
	COLORS.lavender,
	COLORS.peach,
}

local function sideColors(userId: number): { top: Color3, bottom: Color3 }
	return if userId == Players.LocalPlayer.UserId then YOU_COLORS else THEM_COLORS
end

local BattleView = {}

export type Fighter = {
	userId: number,
	name: string,
	cards: { [string]: CardView.CardInfo },
	portrait: CardView.CardInfo?,
	boss: boolean?, -- the Battle Tower boss (its card portrait is the avatar)
}
type Entry = { card: CardView.CardInfo, value: number }
export type Clash = { categoryId: string, entries: { Entry }, winner: number? }
export type Result = { totals: { number }, winner: number? }
export type RematchState = { voted: { number }, needed: number, endsAt: number, opponentLeft: boolean }
export type TowerResult = {
	floor: number,
	won: boolean,
	saved: boolean,
	complete: boolean,
	reward: number,
	nextReward: number?,
}
export type ResultState = { result: Result, rematch: RematchState?, tower: TowerResult?, tutorial: { step: number }? }
export type ForfeitState = { opponentName: string, endsAt: number }
export type Callbacks = { onRematch: () -> (), onLeave: () -> (), onTutorialNext: (() -> ())? }

type Row = { frame: Frame, portrait: Frame, value: TextLabel, valueScale: UIScale, flash: Frame }
type Column = {
	group: Frame,
	fade: CanvasGroup,
	rows: { Row },
	avg: TextLabel,
	home: UDim2,
	head: Frame,
	left: boolean,
}

local BOARD_ASPECT = 1.88
local FACE_OFF_REFERENCE = Vector2.new(1131, 850)
local FACE_OFF_PORTRAIT_EDGE = 300
local FACE_OFF_GAP_RATIO = 1.25
local COLUMN_EFFECT_PADDING = 16
local COLUMN_WIDTH = 0.16
local COLUMN_HEIGHT = 0.79
local PORTRAIT_HEIGHT = COLUMN_WIDTH * BOARD_ASPECT / COLUMN_HEIGHT
local ROW_PITCH = PORTRAIT_HEIGHT * 0.225
local OPENING_SNAP = 0.12
local CLASH_WINDUP = 0.05
local CLASH_SNAP = 0.055
local HEAD_REST = Vector2.new(0.5, 0.48)
-- Offsets measured relative to the avatar panel edge. The final beat loops back to rest.
local HEAD_POSES = {
	{ time = 0, offset = Vector2.zero },
	{ time = 0.65, offset = Vector2.new(-0.005, -0.02) },
	{ time = 1.5, offset = Vector2.new(0.009, 0) },
	{ time = 2.5, offset = Vector2.new(0.025, 0.04) },
	{ time = 3.8, offset = Vector2.zero },
}

local function headOffset(elapsed: number): Vector2
	local time = elapsed % HEAD_POSES[#HEAD_POSES].time
	for index = 2, #HEAD_POSES do
		local nextPose = HEAD_POSES[index]
		if time <= nextPose.time then
			local previous = HEAD_POSES[index - 1]
			local alpha = (time - previous.time) / (nextPose.time - previous.time)
			return previous.offset:Lerp(nextPose.offset, (1 - math.cos(math.pi * alpha)) / 2)
		end
	end
	return Vector2.zero
end

local function rect(item: GuiObject, x: number, y: number, width: number, height: number)
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(width, height)
end

local function tween(
	item: Instance,
	seconds: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	local duration = if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true then 0 else seconds
	local info = TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local t = TweenService:Create(item, info, props)
	t:Play()
	return t
end

local function label(parent: Instance, name: string, font: Enum.Font, color: Color3, maxSize: number): TextLabel
	return Theme.MakeLabel(parent, name, font, color, maxSize)
end

-- White display text with a thick dark outline, for titles.
local function titleLabel(parent: Instance, name: string, maxSize: number, color: Color3?): TextLabel
	local item = label(parent, name, Theme.DisplayFont, color or COLORS.white, maxSize)
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.ink
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = item
	return item
end

-- Counts a number label up from one value to another.
local function countTo(
	item: TextLabel,
	from: number,
	to: number,
	seconds: number,
	format: string,
	isCurrent: () -> boolean
)
	if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true or from == to then
		item.Text = format:format(to)
		return
	end
	item.Text = format:format(from)
	local value = Instance.new("NumberValue")
	value.Parent = item
	value.Value = from
	value.Changed:Connect(function(current: number)
		if isCurrent() and item.Parent then
			item.Text = format:format(current)
		end
	end)
	local t = tween(value, seconds, { Value = to })
	t.Completed:Connect(function()
		value:Destroy()
	end)
end

local function pop(scale: UIScale, size: number)
	scale.Scale = size * 0.6
	tween(scale, 0.35, { Scale = size }, Enum.EasingStyle.Back)
end

local function addScale(item: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = item
	return scale
end

local function avatar(
	parent: Instance,
	userId: number,
	name: string,
	portrait: CardView.CardInfo?,
	insidePanel: boolean?,
	thumbnailSize: Enum.ThumbnailSize?,
	botExpression: BotAvatar.Expression?
): Frame
	if portrait then
		local face = CardView.CreatePortrait(portrait)
		Theme.AddStroke(face, 3, COLORS.ink)
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = 1
		aspect.Parent = face
		face.Parent = parent
		return face
	end
	local frame = Theme.MakeFrame(parent, "Avatar", if insidePanel then nil else COLORS.cream, 14)
	if not insidePanel then
		Theme.AddStroke(frame, 3, COLORS.ink)
	end
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = frame
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	Theme.AddCorner(image, 14)
	if userId <= 0 then
		image.Name = "BotPortrait"
		image.ScaleType = Enum.ScaleType.Fit
		BotAvatar.Apply(image, botExpression or "neutral", if thumbnailSize then "bust" else nil)
		image.Parent = frame
		return frame
	end
	local fallback = label(frame, "Initial", Theme.DisplayFont, COLORS.muted, 60)
	rect(fallback, 0.15, 0.15, 0.7, 0.7)
	fallback.Text = string.upper(string.sub(name, 1, 1))
	image.Parent = frame
	task.spawn(function()
		local attempts = if thumbnailSize then 3 else 1
		for attempt = 1, attempts do
			local ok, content, ready = pcall(
				Players.GetUserThumbnailAsync,
				Players,
				userId,
				Enum.ThumbnailType.HeadShot,
				thumbnailSize or Enum.ThumbnailSize.Size150x150
			)
			if not image.Parent then
				return
			end
			if ok and ready and content ~= "" then
				image.Image = content
				fallback.Visible = false
				return
			end
			if attempt < attempts then
				task.wait(0.25)
			end
		end
	end)
	return frame
end

-- Black text outline that keeps the same weight relative to the text at any screen size
-- (the still has ~3–4 px at its size).
local function outline(item: TextLabel, ratio: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = OUTLINE
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = item
	local function fit()
		stroke.Thickness = math.clamp(item.AbsoluteSize.Y * ratio, 1, 6)
	end
	item:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

local function statText(parent: Instance, name: string, maxSize: number, ratio: number): TextLabel
	local item = label(parent, name, Theme.DisplayFont, COLORS.white, maxSize)
	outline(item, ratio)
	return item
end

-- One revealed-stat row, as in the reference still (winner_screen_reveal.PNG): no panel,
-- a big outlined attribute name + icon, the card name under it, then a rounded portrait
-- (near-black outline, rarity rim, glow for Rare+) with the stat number over its outer
-- bottom corner. `mirrored` puts the portrait on the left (the right-hand column).
-- The number starts hidden; reveal it with revealStat.
local function statRow(
	parent: Instance,
	name: string,
	category: { id: string, name: string },
	card: CardView.CardInfo,
	mirrored: boolean,
	scaleRim: boolean?
): Row
	local row = Instance.new("Frame")
	row.Name = name
	row.BackgroundTransparency = 1
	row.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = if mirrored then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.025, 0)
	layout.Parent = row
	local alignment = if mirrored then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right

	-- Text block: fills the space beside the portrait.
	local block = Instance.new("Frame")
	block.Name = "Text"
	block.BackgroundTransparency = 1
	block.Size = UDim2.fromScale(0, 1)
	block.LayoutOrder = if mirrored then 2 else 1
	block.Parent = row
	local grow = Instance.new("UIFlexItem")
	grow.FlexMode = Enum.UIFlexMode.Fill
	grow.Parent = block
	local function line(lineName: string, y: number, height: number): Frame
		local item = Instance.new("Frame")
		item.Name = lineName
		item.BackgroundTransparency = 1
		item.Position = UDim2.fromScale(0, y)
		item.Size = UDim2.fromScale(1, height)
		item.Parent = block
		local lineLayout = Instance.new("UIListLayout")
		lineLayout.FillDirection = Enum.FillDirection.Horizontal
		lineLayout.HorizontalAlignment = layout.HorizontalAlignment
		lineLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		lineLayout.SortOrder = Enum.SortOrder.LayoutOrder
		lineLayout.Padding = UDim.new(0.02, 0)
		lineLayout.Parent = item
		return item
	end
	local function fill(item: GuiObject, order: number)
		item.Size = UDim2.fromScale(0, 1)
		item.LayoutOrder = order
		local flex = Instance.new("UIFlexItem")
		flex.FlexMode = Enum.UIFlexMode.Fill
		flex.Parent = item
	end
	local iconSize = 0.47 / 0.45 -- the icon spans the name line's cap height and a bit more

	-- Attribute name (~45 % of the row) with its icon on the inner side.
	local nameLine = line("NameLine", 0.08, 0.45)
	local caption = statText(nameLine, "Category", 64, 0.09)
	caption.TextXAlignment = alignment
	caption.Text = if category.id == "ability" then "Abilities" else category.name
	fill(caption, if mirrored then 2 else 1)
	local icon = Art.Image(nil, category.id)
	icon.Size = UDim2.fromScale(iconSize, iconSize)
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	icon.LayoutOrder = if mirrored then 1 else 2
	icon.Parent = nameLine

	-- Card name (~22 %) ending under the icon's inner edge (a spacer stands in for the icon).
	local cardLine = line("CardLine", 0.55, 0.22)
	local cardName = statText(cardLine, "Card", 32, 0.1)
	cardName.TextXAlignment = alignment
	cardName.Text = card.name
	fill(cardName, if mirrored then 2 else 1)
	local spacer = Instance.new("Frame")
	spacer.Name = "Spacer"
	spacer.BackgroundTransparency = 1
	spacer.Size = UDim2.fromScale(iconSize * 0.45 / 0.22, iconSize * 0.45 / 0.22)
	spacer.SizeConstraint = Enum.SizeConstraint.RelativeYY
	spacer.LayoutOrder = if mirrored then 1 else 2
	spacer.Parent = cardLine

	-- Portrait slot (laid out); the portrait inside it moves freely during the clash.
	local slot = Instance.new("Frame")
	slot.Name = "Slot"
	slot.BackgroundTransparency = 1
	slot.Size = UDim2.fromScale(0.9, 0.9)
	slot.SizeConstraint = Enum.SizeConstraint.RelativeYY
	slot.LayoutOrder = if mirrored then 1 else 3
	slot.Parent = row
	local rim = CardView.GetRarityColor(card.rarity)
	local portrait = Instance.new("Frame")
	portrait.Name = "Portrait"
	portrait.AnchorPoint = Vector2.new(0.5, 0.5)
	portrait.Position = UDim2.fromScale(0.5, 0.5)
	portrait.Size = UDim2.fromScale(1, 1)
	portrait.BackgroundColor3 = COLORS.ink
	portrait.Parent = slot
	local roundness = UDim.new(0.11, 0) -- ~8 px at the reference size
	local corner = Instance.new("UICorner")
	corner.CornerRadius = roundness
	corner.Parent = portrait
	-- Fixed desktop rims otherwise fill the gaps between small result portraits.
	local inner: UIStroke? = nil
	local glow: Frame? = nil
	local glowStroke: UIStroke? = nil
	local outer = Theme.AddStroke(portrait, 3, OUTLINE)
	outer.BorderStrokePosition = Enum.BorderStrokePosition.Outer
	if card.rarity ~= "common" then
		inner = Theme.AddStroke(portrait, 2, rim)
		inner.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		-- Soft glow just outside the black outline.
		glow = Instance.new("Frame")
		glow.Name = "Glow"
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.Size = UDim2.new(1, 8, 1, 8)
		glow.BackgroundTransparency = 1
		glow.ZIndex = 0
		glow.Parent = portrait
		local glowCorner = Instance.new("UICorner")
		glowCorner.CornerRadius = roundness
		glowCorner.Parent = glow
		glowStroke = Theme.AddStroke(glow, 4, rim)
		glowStroke.Transparency = 0.55
	end
	if scaleRim then
		local function fitRim()
			local scale = math.clamp(portrait.AbsoluteSize.Y / 60, 0.3, 1)
			outer.Thickness = math.max(1, 3 * scale)
			if inner and glow and glowStroke then
				inner.Thickness = math.max(1, 2 * scale)
				glow.Size = UDim2.new(1, 8 * scale, 1, 8 * scale)
				glowStroke.Thickness = 4 * scale
			end
		end
		portrait:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitRim)
		fitRim()
	end
	local image = Instance.new("ImageLabel")
	image.Name = "Image"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Crop
	local hasImage = card.image ~= "" and card.image ~= "PLACEHOLDER"
	image.Image = if hasImage then card.image else ""
	local crop = card.imageRect
	image.ImageRectOffset = if crop then Vector2.new(crop.x, crop.y) else Vector2.zero
	image.ImageRectSize = if crop then Vector2.new(crop.size, crop.size) else Vector2.zero
	image.Parent = portrait
	local imageCorner = Instance.new("UICorner")
	imageCorner.CornerRadius = roundness
	imageCorner.Parent = image
	if not hasImage then
		local initials = statText(portrait, "Initials", 60, 0.06)
		initials.Size = UDim2.fromScale(1, 1)
		initials.Text = string.match(card.name, "%w") or "?"
	end
	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.BackgroundColor3 = COLORS.white
	flash.BackgroundTransparency = 1
	flash.Size = UDim2.fromScale(1, 1)
	flash.ZIndex = 3
	flash.Parent = portrait
	local flashCorner = Instance.new("UICorner")
	flashCorner.CornerRadius = roundness
	flashCorner.Parent = flash

	-- Stat number (~55 % of the portrait) over the outer bottom corner, no box.
	local value = statText(portrait, "Value", 96, 0.085)
	value.AnchorPoint = Vector2.new(if mirrored then 0 else 1, 1)
	value.Position = UDim2.fromScale(if mirrored then -0.04 else 1.04, 1.04)
	value.Size = UDim2.fromScale(1.3, 0.55)
	value.TextXAlignment = if mirrored then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
	value.ZIndex = 4
	value.Visible = false
	local valueScale = addScale(value)
	return { frame = row, portrait = portrait, value = value, valueScale = valueScale, flash = flash }
end

-- Shows a row's number. Motion (ours; the reference is a still): pops 1.6 → 1 with a
-- white flash on the portrait, optionally counts up, then gold for a win (0.5 s) or pale
-- red for a loss. Reduced effects: the number just appears.
local function revealStat(
	row: Row,
	amount: number,
	outcome: "win" | "lose" | "tie",
	count: boolean,
	isCurrent: () -> boolean
)
	local value = row.value
	value.Visible = true
	value.TextColor3 = if outcome == "lose" then STAT_LOSE else COLORS.white
	if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true then
		value.Text = tostring(amount)
		return
	end
	row.valueScale.Scale = 1.6
	tween(row.valueScale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	row.flash.BackgroundTransparency = 0.25
	tween(row.flash, 0.25, { BackgroundTransparency = 1 })
	if count then
		countTo(value, 0, amount, 0.35, "%.0f", isCurrent)
	else
		value.Text = tostring(amount)
	end
	if outcome == "win" then
		value.TextColor3 = STAT_WIN
		task.delay(0.5, function()
			if value.Parent and isCurrent() then
				tween(value, 0.2, { TextColor3 = COLORS.white })
			end
		end)
	end
end

local function impactBurst(parent: Frame, y: number, size: number)
	local burst = Instance.new("CanvasGroup")
	burst.Name = "Impact"
	burst.BackgroundTransparency = 1
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	burst.Position = UDim2.fromScale(0.5, y)
	burst.Size = UDim2.fromScale(size, size)
	burst.SizeConstraint = Enum.SizeConstraint.RelativeYY
	burst.ZIndex = 8
	burst.Parent = parent

	local center = Theme.MakeFrame(burst, "Flash", Color3.fromRGB(255, 164, 64), 100)
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.Size = UDim2.fromScale(0.10, 0.10)
	Theme.AddStroke(center, 2, Color3.fromRGB(255, 232, 150))
	tween(center, 0.16, { Size = UDim2.fromScale(0.28, 0.28), BackgroundTransparency = 1 })

	for index = 1, 10 do
		local angle = math.rad(index * 36 + (if index % 2 == 0 then 8 else -4))
		local direction = Vector2.new(math.cos(angle), math.sin(angle))
		local ray = Theme.MakeFrame(burst, "Ray", Color3.fromRGB(255, 221, 110), 1)
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Rotation = math.deg(angle)
		ray.Position = UDim2.fromScale(0.5 + direction.X * 0.13, 0.5 + direction.Y * 0.13)
		ray.Size = UDim2.fromScale(0.08, 0.035)
		Theme.AddStroke(ray, 1, Color3.fromRGB(91, 61, 25), 0.28)
		local radius = if index % 2 == 0 then 0.35 else 0.40
		tween(ray, 0.24, {
			Position = UDim2.fromScale(0.5 + direction.X * radius, 0.5 + direction.Y * radius),
			Size = UDim2.fromScale(if index % 2 == 0 then 0.26 else 0.17, 0.023),
		}, Enum.EasingStyle.Quart)
	end
	task.delay(0.095, function()
		if burst.Parent then
			local fade = tween(burst, 0.21, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			fade.Completed:Once(function()
				burst:Destroy()
			end)
		end
	end)
end

local function confetti(parent: Instance)
	local rng = Random.new()
	for _ = 1, 60 do
		local piece = Instance.new("Frame")
		piece.BorderSizePixel = 0
		piece.BackgroundColor3 = CONFETTI[rng:NextInteger(1, #CONFETTI)]
		piece.Size = UDim2.fromOffset(rng:NextInteger(8, 14), rng:NextInteger(12, 20))
		piece.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber(-0.25, -0.02))
		piece.Rotation = rng:NextNumber(0, 360)
		piece.ZIndex = 20
		piece.Parent = parent
		local seconds = rng:NextNumber(2.2, 4)
		local t = tween(piece, seconds, {
			Position = piece.Position + UDim2.fromScale(rng:NextNumber(-0.15, 0.15), 1.3),
			Rotation = piece.Rotation + rng:NextNumber(-540, 540),
		}, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		t.Completed:Connect(function()
			piece:Destroy()
		end)
	end
end

local REMATCH_TOP = Color3.fromHex("FF9A1F")
local REMATCH_BOTTOM = Color3.fromHex("FFE21A")
local RESULT_BUTTON_WIDTH = 0.29
local RESULT_BUTTON_ASPECT = 3.9
local RESULT_BUTTON_BOTTOM = 0.995
local RESULT_BUTTON_MIN_HEIGHT = 48 -- Keeps a 44 px target through the 0.92 press scale.
local URGENT_STATUS = Color3.fromHex("FF6340")

local function resultText(parent: Instance, name: string, maxSize: number, thickness: number): TextLabel
	local text = label(parent, name, Theme.DisplayFont, COLORS.white, maxSize)
	local stroke = Theme.AddStroke(text, thickness, Color3.new())
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	return text
end

local function resultHeading(
	parent: Frame,
	headingText: string,
	nameText: string,
	top: number,
	flipping: boolean
): Frame
	local root = Theme.MakeFrame(parent, "ResultHeading", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 8

	local ink = Color3.fromHex("0A0A0A")
	local heading = resultText(root, "Heading", 32, 3)
	heading.Text = headingText
	heading.TextColor3 = Color3.new(1, 1, 1)
	heading.AnchorPoint = Vector2.new(0.5, 0)
	local headingPosition = UDim2.fromScale(0.5, top)
	rect(heading, 0.5, top, 0.52, 0.052)
	local headingStroke = heading:FindFirstChildOfClass("UIStroke") :: UIStroke
	headingStroke.Color = ink
	local topColor, bottomColor = Color3.fromHex("FFE81A"), Color3.fromHex("FF9A0A")
	if headingText == "RUNNER-UP" then
		topColor, bottomColor = Color3.fromHex("F2F4F8"), Color3.fromHex("9AA3B5")
	elseif headingText == "DRAW" then
		topColor, bottomColor = Color3.new(1, 1, 1), Color3.fromHex("D2D7E0")
	elseif headingText == "DEFEATED" then -- Battle Tower loss or tie
		topColor, bottomColor = Color3.fromHex("FF4A3D"), Color3.fromHex("8E0A0A")
	elseif headingText == "BOSS" then -- Battle Tower, flipped to the boss
		topColor, bottomColor = Color3.fromHex("FF9A3D"), Color3.fromHex("D9261C")
	end
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(topColor, bottomColor)
	gradient.Rotation = 90
	gradient.Parent = heading

	local nameGroup = Theme.MakeFrame(root, "Name", nil, 0)
	nameGroup.AnchorPoint = Vector2.new(0.5, 0.5)
	rect(nameGroup, 0.5, top + 0.11, 0.72, 0.12)
	local scale = addScale(nameGroup)
	local name = resultText(nameGroup, "Face", 80, 5)
	name.Text = nameText
	name.TextColor3 = Color3.new(1, 1, 1)
	name.Size = UDim2.fromScale(1, 1)
	name.ZIndex = 2
	local nameStroke = name:FindFirstChildOfClass("UIStroke") :: UIStroke
	nameStroke.Color = ink

	local shadow = name:Clone()
	shadow.Name = "Shadow"
	shadow.Position = UDim2.fromOffset(2, 3)
	shadow.ZIndex = 1
	shadow.TextColor3 = ink
	shadow.TextTransparency = 0.35
	local shadowStroke = shadow:FindFirstChildOfClass("UIStroke") :: UIStroke
	shadowStroke.Transparency = 0.35
	shadow.Parent = nameGroup

	local player = Players.LocalPlayer
	local animations: { Tween } = {}
	local motionEnabled = player:GetAttribute("ReduceArenaEffects") ~= true
	if motionEnabled then
		if flipping then
			scale.Scale = 1.15
			table.insert(animations, tween(scale, 0.15, { Scale = 1 }))
		else
			heading.Position -= UDim2.fromOffset(0, 20)
			heading.TextTransparency, headingStroke.Transparency = 1, 1
			table.insert(animations, tween(heading, 0.2, { Position = headingPosition }, Enum.EasingStyle.Back))
			table.insert(animations, tween(heading, 0.2, { TextTransparency = 0 }))
			table.insert(animations, tween(headingStroke, 0.2, { Transparency = 0 }))
			nameGroup.Visible = false
			scale.Scale = 1.5
			nameGroup.Rotation = -3
			task.delay(0.08, function()
				if not root.Parent or not motionEnabled then
					return
				end
				nameGroup.Visible = true
				table.insert(animations, tween(scale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back))
				table.insert(animations, tween(nameGroup, 0.28, { Rotation = 0 }, Enum.EasingStyle.Back))
			end)
		end
	end

	local highlight: TextLabel? = nil
	if motionEnabled and headingText == "WINNER" then
		local shine = label(heading, "Shimmer", Theme.DisplayFont, Color3.new(1, 1, 1), 32)
		shine.Text = headingText
		shine.Size = UDim2.fromScale(1, 1)
		shine.ZIndex = 2
		shine.TextTransparency = 0.2
		highlight = shine
		local sweep = Instance.new("UIGradient")
		sweep.Rotation = 12
		sweep.Offset = Vector2.new(-1, 0)
		sweep.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.43, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.57, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		sweep.Parent = shine
		local shimmer = TweenService:Create(
			sweep,
			TweenInfo.new(0.65, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, 1.85),
			{
				Offset = Vector2.new(1, 0),
			}
		)
		table.insert(animations, shimmer)
		shimmer:Play()
	end

	if motionEnabled then
		local function stop()
			motionEnabled = false
			for _, animation in animations do
				animation:Cancel()
			end
			table.clear(animations)
		end
		local connection = player:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(function()
			if player:GetAttribute("ReduceArenaEffects") ~= true then
				return
			end
			stop()
			heading.Position = headingPosition
			heading.TextTransparency, headingStroke.Transparency = 0, 0
			nameGroup.Visible, nameGroup.Rotation, scale.Scale = true, 0, 1
			if highlight then
				highlight.Visible = false
			end
		end)
		root.Destroying:Connect(function()
			connection:Disconnect()
			stop()
		end)
	end
	return root
end

local function button(parent: Instance, name: string, kind: "amber" | "red", text: string): (TextButton, TextLabel)
	local red = kind == "red"
	local item = Instance.new("TextButton")
	item.Name = name
	item.AutoButtonColor = false
	item.BackgroundColor3 = COLORS.white
	item.BorderSizePixel = 0
	item.Text = ""
	Theme.AddCorner(item, 4)
	local borderColor = Color3.fromHex(if red then "4A0505" else "7A3E00")
	local edge = Theme.AddStroke(item, 2, borderColor)
	edge.BorderStrokePosition = Enum.BorderStrokePosition.Outer
	local rim = Theme.AddStroke(item, 1.5, Color3.fromHex(if red then "FF8A80" else "FFE9A0"))
	rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local gradient = Instance.new("UIGradient")
	gradient.Color = if red
		then ColorSequence.new(Color3.fromHex("FF2A1F"), Color3.fromHex("9E0A0A"))
		else ColorSequence.new(REMATCH_TOP, REMATCH_BOTTOM)
	gradient.Rotation = 90
	gradient.Parent = item

	local main = resultText(item, "Label", 44, 3)
	rect(main, 0.05, 0.245, 0.9, 0.51)
	main.Text = text
	item.Parent = parent
	return item, main
end

local function resultButtonOpacity(item: TextButton, transparency: number, duration: number)
	tween(item, duration, { BackgroundTransparency = transparency })
	for _, child in item:GetDescendants() do
		if child:IsA("TextLabel") then
			tween(child, duration, { TextTransparency = transparency })
		elseif child:IsA("UIStroke") then
			tween(child, duration, { Transparency = transparency })
		end
	end
end

local function mountResultButton(item: TextButton, x: number, entranceDelay: number)
	local position = UDim2.fromScale(x, RESULT_BUTTON_BOTTOM)
	item.Selectable = true
	item.AnchorPoint = Vector2.new(0.5, 1)
	item.Position = position
	item.SizeConstraint = Enum.SizeConstraint.RelativeXX
	item.Size = UDim2.fromScale(RESULT_BUTTON_WIDTH, RESULT_BUTTON_WIDTH / RESULT_BUTTON_ASPECT)
	local touchSize = Instance.new("UISizeConstraint")
	touchSize.MinSize = Vector2.new(0, RESULT_BUTTON_MIN_HEIGHT)
	touchSize.Parent = item

	local scale = addScale(item)
	local hovered, selected, pressed = false, false, false
	local function updateMotion(duration: number)
		local animate = item.Interactable and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true
		local highlight = animate and (hovered or selected)
		local target = if animate and pressed then 0.92 elseif highlight then 1.05 else 1
		tween(scale, if animate then duration else 0, { Scale = target })
		tween(item, if animate then duration else 0, { Rotation = if highlight then -3 else 0 })
	end
	item.MouseEnter:Connect(function()
		hovered = true
		updateMotion(0.13)
	end)
	item.MouseLeave:Connect(function()
		hovered, pressed = false, false
		updateMotion(0.13)
	end)
	item.SelectionGained:Connect(function()
		selected = true
		updateMotion(0.13)
	end)
	item.SelectionLost:Connect(function()
		selected, pressed = false, false
		updateMotion(0.13)
	end)
	item:GetPropertyChangedSignal("Interactable"):Connect(function()
		pressed = false
		updateMotion(0.13)
	end)
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA
	end
	item.InputBegan:Connect(function(input: InputObject)
		if item.Interactable and isPress(input) then
			pressed = true
			updateMotion(0.05)
		end
	end)
	item.InputEnded:Connect(function(input: InputObject)
		if isPress(input) then
			pressed = false
			updateMotion(0.10)
		end
	end)

	if item.Visible and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true then
		item.Position = position + UDim2.fromOffset(0, 40)
		resultButtonOpacity(item, 1, 0)
		task.delay(entranceDelay, function()
			if item.Parent then
				tween(item, 0.25, { Position = position }, Enum.EasingStyle.Back)
				resultButtonOpacity(item, if item:GetAttribute("OpponentLeft") then 0.5 else 0, 0.25)
			end
		end)
	end
end

local function desaturate(color: Color3): Color3
	local lightness = color.R * 0.2126 + color.G * 0.7152 + color.B * 0.0722
	return color:Lerp(Color3.new(lightness, lightness, lightness), 0.30)
end

local function lockRematch(item: TextButton, opponentLeft: boolean)
	item.Interactable = false
	item.Selectable = false
	local main = item:FindFirstChild("Label") :: TextLabel
	main.Text = if opponentLeft then "REMATCH" else "WAITING…"
	if opponentLeft then
		item:SetAttribute("OpponentLeft", true)
		resultButtonOpacity(item, 0.5, 0)
	else
		local gradient = item:FindFirstChildOfClass("UIGradient") :: UIGradient
		gradient.Color = ColorSequence.new(desaturate(REMATCH_TOP), desaturate(REMATCH_BOTTOM))
	end
end

local function resultFooterTop(size: Vector2): number
	return size.Y * RESULT_BUTTON_BOTTOM
		- math.max(RESULT_BUTTON_MIN_HEIGHT, size.X * RESULT_BUTTON_WIDTH / RESULT_BUTTON_ASPECT)
end

local function winnerAvatar(parent: GuiObject, tower: boolean, isCurrent: () -> boolean)
	local block = Theme.MakeFrame(parent, "WinnerAvatar", nil, 0)
	block.Size = UDim2.fromScale(1, 1)
	local mount = Theme.MakeFrame(block, "PortraitMount", nil, 0)
	local portrait = Theme.MakeFrame(mount, "PortraitCard", COLORS.white, 8)
	portrait.Size = UDim2.fromScale(1, 1)
	portrait.ClipsDescendants = true
	Theme.AddGradient(portrait, Color3.fromHex("06142E"), Color3.fromHex("0F5BB0"))
	local border = Theme.AddStroke(portrait, 4, Color3.fromHex("05070D"))
	border.BorderStrokePosition = Enum.BorderStrokePosition.Outer
	local rim = Theme.AddStroke(portrait, 2, Color3.fromHex("7CC8FF"))
	rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	rim.ZIndex = 2
	local cardScale = addScale(mount)
	local face: Frame? = nil

	local crown = Art.Image(mount, "crownWinner")
	crown.AnchorPoint = Vector2.new(0.5, 0.5)
	crown.Size = UDim2.fromScale(0.31, 0.31)
	crown.ZIndex = 5
	crown.Visible = false
	local crownHome = UDim2.fromScale(0.5, 0.025)
	local crownBob: Tween? = nil
	local glint = Theme.MakeFrame(crown, "Glint", nil, 0)
	glint.AnchorPoint = Vector2.new(0.5, 0.5)
	glint.Size = UDim2.fromScale(0.22, 0.22)
	glint.ZIndex = 6
	glint.Visible = false
	local rays = {}
	for _, rotation in { 0, 90 } do
		local ray = Theme.MakeFrame(glint, "Highlight", COLORS.white, 20)
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		rect(ray, 0.5, 0.5, 0.16, 1)
		ray.Rotation = rotation
		ray.ZIndex = 6
		table.insert(rays, ray)
	end

	local grade: ImageLabel? = nil
	local score = Theme.MakeFrame(block, "Average", COLORS.white, 6)
	Theme.AddStroke(score, 2, Color3.fromHex("05070D"))
	Theme.AddGradient(score, Color3.fromHex("0A1A3A"), Color3.fromHex("13407F"))
	local caption = label(score, "Caption", Theme.DisplayFont, COLORS.white, 28)
	rect(caption, 0.05, 0.06, 0.9, 0.36)
	caption.Text = "AVG SCORE"
	outline(caption, 0.12)
	local value = label(score, "Value", Theme.DisplayFont, COLORS.white, 48)
	rect(value, 0.05, 0.39, 0.9, 0.57)
	outline(value, 0.11)
	local valueScale = addScale(value)

	local flip: TextButton? = nil
	local function layout()
		local width, height = block.AbsoluteSize.X, block.AbsoluteSize.Y
		if width < 1 or height < 1 then
			return
		end
		local start = width * 0.347
		local compact = not tower and height < 420
		local endAt = width * 0.646
		local widthLimit = if tower then width * 0.21 else math.max(1, (endAt - start - 44) / 1.22)
		local edge =
			math.min(width * (if tower then 0.21 else 0.18), height * (if tower then 0.35 else 0.39), widthLimit)
		local x = if tower then width * 0.5 - edge / 2 else start
		local y = height * (if tower then 0.30 else 0.255)
		mount.Position = UDim2.fromOffset(x, y)
		mount.Size = UDim2.fromOffset(edge, edge)
		local scoreGap = if compact then math.min(12, height * 0.05) else edge * 0.03
		score.Position = UDim2.fromOffset(x, y + edge + scoreGap)
		score.Size = UDim2.fromOffset(edge, edge * 0.30)
		if flip then
			local left = x + edge * 1.22
			flip.AnchorPoint = Vector2.new(0, 0.5)
			flip.Position = UDim2.fromOffset(left, y + edge * (if compact then 0.55 else 0.87))
			flip.Size = UDim2.fromOffset(math.min(math.max(44, edge * 0.4), endAt - left), math.max(44, edge * 0.17))
		end
	end
	block:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	local revision = 0
	local function stopBob()
		if crownBob then
			crownBob:Cancel()
			crownBob = nil
		end
	end
	block.Destroying:Connect(stopBob)
	task.spawn(function()
		while isCurrent() and block.Parent do
			task.wait(3)
			if
				isCurrent()
				and block.Parent
				and crownBob
				and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true
			then
				glint.Visible = true
				glint.Position = UDim2.fromScale(0.29, 0.35)
				for _, ray in rays do
					ray.BackgroundTransparency = 0.12
					tween(ray, 0.32, { BackgroundTransparency = 1 })
				end
				tween(glint, 0.32, { Position = UDim2.fromScale(0.71, 0.45) })
			end
		end
	end)

	return {
		SetFlip = function(control: TextButton)
			flip = control
			control.Parent = block
			layout()
		end,
		Show = function(fighter: Fighter, won: boolean, average: number, flipping: boolean, draw: boolean)
			revision += 1
			local stamp = revision
			local function current(): boolean
				return isCurrent() and block.Parent ~= nil and revision == stamp
			end
			local reduced = Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true
			if face then
				face:Destroy()
			end
			local head = avatar(
				portrait,
				fighter.userId,
				fighter.name,
				fighter.portrait,
				true,
				Enum.ThumbnailSize.Size420x420,
				if draw then "neutral" elseif won then "victory" else "sad"
			)
			head.AnchorPoint = Vector2.new(0.5, 0.5)
			rect(head, 0.5, 0.53, 0.91, 0.91)
			face = head
			if not reduced and not flipping then
				cardScale.Scale = 0.85
				tween(cardScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			end

			stopBob()
			glint.Visible = false
			if reduced then
				crown.Visible = won
				crown.ImageTransparency = 0
				crown.Position = crownHome
			elseif won then
				crown.Visible = true
				crown.ImageTransparency = if flipping then 1 else 0
				crown.Position = crownHome + UDim2.fromScale(0, if flipping then 0 else -0.40)
				local settle = tween(crown, if flipping then 0.16 else 0.45, {
					ImageTransparency = 0,
					Position = crownHome + UDim2.fromOffset(0, -2),
				}, if flipping then Enum.EasingStyle.Quad else Enum.EasingStyle.Bounce)
				settle.Completed:Once(function(state)
					if
						state == Enum.PlaybackState.Completed
						and current()
						and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true
					then
						local bob = TweenService:Create(
							crown,
							TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
							{
								Position = crownHome + UDim2.fromOffset(0, 2),
							}
						)
						crownBob = bob
						bob:Play()
					end
				end)
			elseif crown.Visible then
				local fade = tween(crown, 0.14, { ImageTransparency = 1 })
				fade.Completed:Once(function(state)
					if state == Enum.PlaybackState.Completed and current() then
						crown.Visible = false
					end
				end)
			end

			if grade then
				grade:Destroy()
			end
			local mark = Art.Image(mount, "grade" .. Config.BuildGrade(average))
			mark.AnchorPoint = Vector2.new(1, 0.5)
			rect(mark, 1.18, 0.85, 0.45, 0.45)
			mark.ZIndex = 7
			grade = mark
			if not reduced then
				local markScale = addScale(mark)
				if flipping then
					markScale.Scale = 0.84
					tween(markScale, 0.20, { Scale = 1 }, Enum.EasingStyle.Back)
					valueScale.Scale = 0.92
					tween(valueScale, 0.20, { Scale = 1 }, Enum.EasingStyle.Back)
				else
					mark.Visible = false
					task.delay(0.6, function()
						if not current() then
							return
						end
						mark.Visible = true
						if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true then
							return
						end
						markScale.Scale = 2
						mark.Rotation = -12
						local landing = mark.Position
						mark.Position = landing - UDim2.fromScale(0.10, 0)
						tween(markScale, 0.30, { Scale = 1 }, Enum.EasingStyle.Back)
						tween(mark, 0.30, { Rotation = 0, Position = landing }, Enum.EasingStyle.Back)
						local flash = Theme.MakeFrame(mount, "GradeFlash", COLORS.white, 99)
						flash.AnchorPoint = Vector2.new(0.5, 0.5)
						flash.Position = UDim2.fromScale(0.955, 0.85)
						flash.Size = UDim2.fromScale(0.34, 0.34)
						flash.BackgroundTransparency = 0.45
						flash.ZIndex = 6
						local fade = tween(flash, 0.17, { BackgroundTransparency = 1 })
						fade.Completed:Once(function()
							flash:Destroy()
						end)
					end)
				end
			end
			countTo(
				value,
				if flipping then tonumber(value.Text) or 0 else 0,
				average,
				if flipping then 0.30 else 0.9,
				"%.1f",
				current
			)
		end,
	}
end

local SHADE = 0.86 -- transparency of the shade behind the fight and the result

function BattleView.new(parent: Instance, callbacks: Callbacks)
	local root = Instance.new("Frame")
	root.Name = "Battle"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = false
	root.ClipsDescendants = true
	root.Parent = parent

	-- The match screens stay clear of the notch and top bar, so the shade behind them needs
	-- its own ScreenGui to fill the whole screen.
	local screen = parent :: ScreenGui
	local shadeGui = Instance.new("ScreenGui")
	shadeGui.Name = screen.Name .. "Shade"
	shadeGui.ResetOnSpawn = false
	shadeGui.DisplayOrder = screen.DisplayOrder - 1
	shadeGui.ScreenInsets = Enum.ScreenInsets.None
	shadeGui.Enabled = false
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = S.navy
	shade.BackgroundTransparency = SHADE
	shade.BorderSizePixel = 0
	shade.Parent = shadeGui
	local function updateShade()
		shadeGui.Enabled = screen.Enabled and root.Visible
	end
	screen:GetPropertyChangedSignal("Enabled"):Connect(updateShade)
	root:GetPropertyChangedSignal("Visible"):Connect(updateShade)
	shadeGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local faceOff = Theme.MakeFrame(root, "FaceOff", nil, 0)
	faceOff.Size = UDim2.fromScale(1, 1)

	local board = Instance.new("Frame")
	board.Name = "Board"
	board.BackgroundTransparency = 1
	board.AnchorPoint = Vector2.new(0.5, 0.5)
	board.Position = UDim2.fromScale(0.5, 0.52)
	board.Size = UDim2.fromScale(0.98, 0.93)
	board.Parent = root
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = BOARD_ASPECT
	aspect.Parent = board

	local fighters: { Fighter } = {}
	local columns: { Column } = {}
	local revealed: { Clash } = {}
	local totals = { 0, 0 }
	local clashText: TextLabel? = nil
	local showdownTitle: TextLabel? = nil
	local layoutFaceOff: (() -> ())? = nil
	local myUserId = Players.LocalPlayer.UserId
	local rematchButton: TextButton? = nil
	local rematch: RematchState? = nil
	local updateRematchStatus: ((RematchState) -> ())? = nil
	local headMotion: RBXScriptConnection? = nil
	local fightStarted = false
	faceOff:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if layoutFaceOff then
			layoutFaceOff()
		end
	end)

	local function stopHeadMotion()
		if headMotion then
			headMotion:Disconnect()
			headMotion = nil
		end
	end

	local function clearBoard()
		stopHeadMotion()
		fightStarted = false
		rematchButton, updateRematchStatus = nil, nil
		layoutFaceOff = nil
		faceOff:ClearAllChildren()
		shade.BackgroundTransparency = SHADE
		for _, child in board:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function reset()
		clearBoard()
		columns, fighters, revealed = {}, {}, {}
		clashText, showdownTitle = nil, nil
		rematch = nil
	end

	local function makeColumn(fighter: Fighter, left: boolean): Column
		local group = Theme.MakeFrame(faceOff, if left then "LeftColumn" else "RightColumn", nil, 0)
		-- The compositor clips its bounds, so allocate room for the strokes and a clash recoil.
		local padding = COLUMN_EFFECT_PADDING
		local fade = Instance.new("CanvasGroup")
		fade.Name = "ColumnEffects"
		fade.BackgroundTransparency = 1
		fade.Position = UDim2.fromOffset(-padding, -padding)
		fade.Size = UDim2.new(1, 2 * padding, 1, 2 * padding)
		fade.Parent = group
		local content = Theme.MakeFrame(fade, "Content", nil, 0)
		content.Position = UDim2.fromOffset(padding, padding)
		content.Size = UDim2.new(1, -2 * padding, 1, -2 * padding)

		local colors = sideColors(fighter.userId)
		local portraitPanel = Theme.MakeFrame(content, "PortraitPanel", COLORS.white, 8)
		rect(portraitPanel, 0, 0.01, 1, PORTRAIT_HEIGHT)
		Theme.AddGradient(portraitPanel, COLORS.ink, colors.bottom)
		local outer = Theme.AddStroke(portraitPanel, 4, COLORS.ink)
		outer.BorderStrokePosition = Enum.BorderStrokePosition.Outer
		local rim = Theme.AddStroke(portraitPanel, 2, colors.top)
		rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		portraitPanel.ClipsDescendants = true
		local head = avatar(portraitPanel, fighter.userId, fighter.name, fighter.portrait, true)
		head.Size = UDim2.fromScale(0.94, 0.94)
		head.AnchorPoint = Vector2.new(0.5, 0.5)
		head.Position = UDim2.fromScale(HEAD_REST.X, HEAD_REST.Y)
		local name = titleLabel(content, "Name", 42)
		name.ZIndex = 5
		rect(name, 0.02, 0.01 + PORTRAIT_HEIGHT * 0.85, 0.96, PORTRAIT_HEIGHT * 0.18)
		name.Text = if fighter.userId <= 0 and not fighter.portrait then "BOT" else fighter.name
		if fighter.boss then
			name.TextColor3 = COLORS.berry -- the tower boss's name is red
		end

		local rows = {}
		for index, category in Categories do
			local card = fighter.cards[category.id]
			-- Rows sit close together: the gap is ~12 % of a row's height, as in the still.
			local row = statRow(content, category.id, category, card, not left)
			rect(row.frame, 0, 0.01 + PORTRAIT_HEIGHT * 1.06 + (index - 1) * ROW_PITCH, 1, ROW_PITCH / 1.12)
			table.insert(rows, row)
		end

		local avgBox = Theme.MakeFrame(content, "Average", COLORS.white, 8)
		Theme.AddStroke(avgBox, 2, COLORS.ink)
		rect(avgBox, 0, 0.01 + PORTRAIT_HEIGHT * 2.21, 1, PORTRAIT_HEIGHT * 0.32)
		Theme.AddGradient(avgBox, COLORS.ink, colors.bottom)
		local avgCaption = titleLabel(avgBox, "Caption", 24)
		rect(avgCaption, 0, 0.04, 1, 0.32)
		avgCaption.Text = "AVG SCORE"
		local avg = titleLabel(avgBox, "Value", 48)
		rect(avg, 0, 0.34, 1, 0.62)
		avg.Text = "0.0"

		local home = UDim2.fromScale(if left then 0.5 - COLUMN_WIDTH else 0.5, 0.13)
		return { group = group, fade = fade, rows = rows, avg = avg, home = home, head = head, left = left }
	end

	local function startFight(isCurrent: () -> boolean, animate: boolean)
		fightStarted = true
		stopHeadMotion()
		layoutFaceOff = nil
		shade.BackgroundTransparency = SHADE
		if showdownTitle then
			showdownTitle.Parent = board
			rect(showdownTitle, 0.3, 0, 0.4, 0.1)
		end
		if clashText then
			clashText.Parent = board
			rect(clashText, 0.36, 0.10, 0.28, 0.11)
			clashText.Text = "FIGHT!"
			pop(addScale(clashText), 1)
		end
		local boardSize = board.AbsoluteSize
		local boardOrigin = board.AbsolutePosition
		local canSlide = animate and boardSize.X > 0 and boardSize.Y > 0
		for _, column in columns do
			local group = column.group
			local position = group.AbsolutePosition - boardOrigin
			local size = group.AbsoluteSize
			group.Parent = board
			local goal = UDim2.fromScale(COLUMN_WIDTH, COLUMN_HEIGHT)
			if canSlide then
				rect(
					group,
					position.X / boardSize.X,
					position.Y / boardSize.Y,
					size.X / boardSize.X,
					size.Y / boardSize.Y
				)
				tween(
					group,
					OPENING_SNAP,
					{ Position = column.home, Size = goal },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
			else
				group.Position = column.home
				group.Size = goal
			end
		end
		faceOff:ClearAllChildren()
		if canSlide then
			task.delay(OPENING_SNAP, function()
				if isCurrent() then
					ArenaAudio.Play("clash")
					impactBurst(board, 0.24, 0.46)
				end
			end)
		end
	end

	local function showIntro(lineup: { Fighter }, fightAt: number, isCurrent: () -> boolean, paused: boolean?)
		clearBoard()
		fighters = lineup
		revealed = {}
		totals = { 0, 0 }
		shade.BackgroundTransparency = 1

		local titleShadow = titleLabel(faceOff, "TitleShadow", 54, COLORS.ink)
		titleShadow.Text = "SHOWDOWN"
		titleShadow.ZIndex = 5
		local title = titleLabel(faceOff, "Title", 54)
		title.Text = "SHOWDOWN"
		title.ZIndex = 6
		showdownTitle = title
		local badge, divider, badgeScale = VersusBadge.create(faceOff)
		local clash = titleLabel(faceOff, "Countdown", 66, COLORS.white)
		clash.ZIndex = 6
		clashText = clash
		local firstIsLeft = lineup[2].userId ~= myUserId
		columns = { makeColumn(lineup[1], firstIsLeft), makeColumn(lineup[2], not firstIsLeft) }

		local function layout()
			local width, height = faceOff.AbsoluteSize.X, faceOff.AbsoluteSize.Y
			if width <= 0 or height <= 0 then
				return
			end
			local scale = math.min(width / FACE_OFF_REFERENCE.X, height / FACE_OFF_REFERENCE.Y)
			local edge = FACE_OFF_PORTRAIT_EDGE * scale
			local top = (height - FACE_OFF_REFERENCE.Y * scale) / 2
			local centerX = width / 2
			local halfGap = edge * FACE_OFF_GAP_RATIO / 2
			local columnHeight = edge / PORTRAIT_HEIGHT
			for _, column in columns do
				local x = if column.left then centerX - halfGap - edge else centerX + halfGap
				column.group.Size = UDim2.fromOffset(edge, columnHeight)
				column.group.Position = UDim2.fromOffset(x, top + 77 * scale - 0.01 * columnHeight)
			end

			title.Size = UDim2.fromOffset(450 * scale, 56 * scale)
			title.Position = UDim2.fromOffset(centerX - title.Size.X.Offset / 2, top + 2 * scale)
			titleShadow.Size = title.Size
			titleShadow.Position = title.Position + UDim2.fromOffset(0, 4 * scale)
			clash.Size = UDim2.fromOffset(126 * scale, 69 * scale)
			clash.Position = UDim2.fromOffset(centerX - clash.Size.X.Offset / 2, top + 61 * scale)

			badge.Position = UDim2.fromOffset(centerX, top + 395 * scale)
			badge.Size = UDim2.fromOffset(282 * scale, 188 * scale)
			badgeScale.Scale = badge.Size.X.Offset / VersusBadge.Reference.X
			divider.Position = badge.Position
			local angle = math.rad(VersusBadge.Slant)
			local slashWidth = 75 * scale
			local slashLength = (547 * scale - slashWidth * math.sin(angle)) / math.cos(angle)
			divider.Size = UDim2.fromOffset(slashWidth, slashLength)
		end
		layoutFaceOff = layout
		layout()
		local startedAt = os.clock()
		headMotion = RunService.RenderStepped:Connect(function()
			if not isCurrent() or not root.Visible then
				stopHeadMotion()
				return
			end
			local elapsed = os.clock() - startedAt
			local reduced = Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true
			for _, column in columns do
				local offset = if reduced then Vector2.zero else headOffset(elapsed + (if column.left then 0 else 0.24))
				local x = HEAD_REST.X + offset.X * (if column.left then 1 else -1)
				column.head.Position = UDim2.fromScale(x, HEAD_REST.Y + offset.Y)
			end
		end)
		task.spawn(function()
			while isCurrent() and clash.Parent do
				if paused then
					clash.Text = "PAUSED"
					task.wait(0.1)
					continue
				end
				local seconds = math.ceil(fightAt - workspace:GetServerTimeNow())
				if seconds <= 0 then
					startFight(isCurrent, Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true)
					break
				end
				clash.Text = tostring(seconds)
				task.wait(0.05)
			end
		end)
	end

	-- Move only the defeated row to the board so the column cannot clip its exit.
	local function flingRow(column: Column, row: Row, rowCenter: number)
		local flight = Instance.new("CanvasGroup")
		flight.Name = "DefeatedRow"
		flight.BackgroundTransparency = 1
		flight.Size = UDim2.fromScale(1, 1)
		flight.ZIndex = 7
		flight.Parent = board

		local rowWidth = row.frame.Size.X.Scale * COLUMN_WIDTH
		local x = column.home.X.Scale + row.frame.Position.X.Scale * COLUMN_WIDTH + rowWidth / 2
		local height = row.frame.Size.Y.Scale * COLUMN_HEIGHT
		row.frame.AnchorPoint = Vector2.new(0.5, 0.5)
		rect(row.frame, x, rowCenter, rowWidth, height)
		row.frame.Parent = flight
		local outward = if column.left then -1 else 1
		tween(row.frame, 0.22, {
			Position = UDim2.fromScale(x + outward * 0.23, rowCenter - 0.23),
			Rotation = outward * 34,
		}, Enum.EasingStyle.Quart)
		local fade = tween(flight, 0.22, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		fade.Completed:Once(function()
			flight:Destroy()
		end)
	end

	local function showClash(index: number, clash: Clash, isCurrent: () -> boolean)
		if revealed[index] then
			return
		end
		revealed[index] = clash
		if not fightStarted then
			-- A delayed intro can arrive with the first clash already queued.
			startFight(isCurrent, false)
		end
		if clashText then
			clashText.Text = ""
		end

		local reduced = Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true
		local resting: { UDim2 } = {}
		local contact: { UDim2 } = {}
		local before = table.clone(totals)
		for side, column in columns do
			local row = column.rows[index]
			resting[side] = row.portrait.Position
			-- The portrait moves inside its slot (one portrait wide): a nudge toward the middle.
			contact[side] = resting[side] + UDim2.fromScale(if column.left then 0.15 else -0.15, 0)
			totals[side] += clash.entries[side].value
		end

		local function resolveImpact()
			if not isCurrent() then
				return
			end
			local column = columns[1]
			local frame = column.rows[index].frame
			local rowCenter = column.home.Y.Scale + COLUMN_HEIGHT * (frame.Position.Y.Scale + frame.Size.Y.Scale / 2)
			if not clash.winner or not ArenaAudio.Play("punch") then
				ArenaAudio.Play("clash")
			end
			if not reduced then
				impactBurst(board, rowCenter, 0.29)
			end

			for side, fighterColumn in columns do
				local row = fighterColumn.rows[index]
				local lost = clash.winner ~= nil and clash.winner ~= side
				local outcome: "win" | "lose" | "tie" = if lost then "lose" elseif clash.winner then "win" else "tie"
				revealStat(row, clash.entries[side].value, outcome, true, isCurrent)
				countTo(
					fighterColumn.avg,
					before[side] / #Categories,
					totals[side] / #Categories,
					0.45,
					"%.1f",
					isCurrent
				)

				if not reduced then
					row.portrait.Position = contact[side]
					if lost then
						flingRow(fighterColumn, row, rowCenter)
					else
						tween(row.portrait, 0.14, { Position = resting[side] }, Enum.EasingStyle.Back)
					end
				end
			end
			for side, fighterColumn in columns do
				fighterColumn.avg.TextColor3 = if totals[side] > totals[3 - side] then COLORS.lemon else COLORS.white
			end
		end

		if reduced then
			resolveImpact()
			return
		end
		for side, column in columns do
			local outward = if column.left then -1 else 1
			tween(column.rows[index].portrait, CLASH_WINDUP, {
				Position = resting[side] + UDim2.fromScale(outward * 0.6, 0),
			}, Enum.EasingStyle.Quad)
		end
		task.delay(CLASH_WINDUP, function()
			if not isCurrent() then
				return
			end
			for side, column in columns do
				tween(
					column.rows[index].portrait,
					CLASH_SNAP,
					{ Position = contact[side] },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
			end
			task.delay(CLASH_SNAP, resolveImpact)
		end)
	end

	local function setRematch(state: RematchState)
		rematch = state
		local item = rematchButton
		if not item then
			return
		end
		if state.opponentLeft or table.find(state.voted, myUserId) then
			lockRematch(item, state.opponentLeft)
		end
		if updateRematchStatus then
			updateRematchStatus(state)
		end
	end

	local function buildWinnerScreen(result: Result, isCurrent: () -> boolean, tower: TowerResult?, tutorial: boolean?)
		clearBoard()
		local winner = result.winner
		local shownSide = if tower or tutorial then 1 else winner or (if fighters[2].userId == myUserId then 2 else 1)
		local detailLayout = Theme.MakeFrame(board, "ResultDetail", nil, 0)
		detailLayout.Size = UDim2.fromScale(1, 1)
		local detail = Instance.new("CanvasGroup")
		detail.BackgroundTransparency = 1
		detail.Size = UDim2.fromScale(1, 1)
		detail.Parent = detailLayout

		local radarPanel = Theme.MakeFrame(detailLayout, "RadarPanel", Color3.fromHex("0E0F16"), 24)
		if tower then
			rect(radarPanel, 0.66, 0.18, 0.32, 0.49)
		else
			rect(radarPanel, 0.65, 0.2, 0.34, 0.6)
		end
		local updateRadar = WinnerRadar.new(radarPanel)
		local center = winnerAvatar(detailLayout, tower ~= nil, isCurrent)
		local header: Frame? = nil
		local function renderSide(flipping: boolean)
			if header then
				header:Destroy()
			end
			detail:ClearAllChildren()
			detail.GroupTransparency = 0.6
			tween(detail, 0.22, { GroupTransparency = 0 })
			local fighter = fighters[shownSide]

			local headingText = if not winner then "DRAW" elseif shownSide == winner then "WINNER" else "RUNNER-UP"
			if tutorial and winner ~= 1 then
				headingText = "ALMOST!"
			end
			local nameText = fighter.name
			if tower then
				-- The player's side: DEFEATED / FLOOR N CLEARED! / TOWER COMPLETE! over their
				-- name. Flipped to the boss: BOSS over the boss's name.
				headingText = if shownSide == 2
					then "BOSS"
					elseif tower.complete and tower.saved then "TOWER COMPLETE!"
					elseif tower.won then ("FLOOR %d CLEARED!"):format(tower.floor)
					else "DEFEATED"
			end
			header = resultHeading(board, headingText, nameText, 0, flipping)

			-- Left: the shown build
			local values: { [string]: number } = {}
			for index, category in Categories do
				local clash = revealed[index]
				local entry = clash.entries[shownSide]
				values[category.id] = entry.value
				-- Same row as the showdown (no panel); slides in from the right and fades in,
				-- 0.08 s apart, and its number pops when it lands.
				local slide = Instance.new("CanvasGroup")
				slide.Name = category.id
				slide.BackgroundTransparency = 1
				-- Keep the portrait rim and the popped value inside the fade group's bounds.
				local padding = COLUMN_EFFECT_PADDING
				local pitch = if not tower and board.AbsoluteSize.Y < 420 then 0.115 else 0.11
				local restingPosition = UDim2.new(0.06, -padding, 0.46 + (index - 3) * pitch, -padding)
				slide.Position = restingPosition
				slide.Size = UDim2.new(0.275, 2 * padding, 0.11 / 1.12, 2 * padding)
				slide.Parent = detail
				local row = statRow(slide, "Row", category, entry.card, false, not tower)
				row.frame.Position = UDim2.fromOffset(padding, padding)
				row.frame.Size = UDim2.new(1, -2 * padding, 1, -2 * padding)
				local outcome: "win" | "lose" | "tie" = if clash.winner == nil
					then "tie"
					elseif clash.winner == shownSide then "win"
					else "lose"
				if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true then
					revealStat(row, entry.value, outcome, false, isCurrent)
				else
					slide.Position = restingPosition + UDim2.fromOffset(30, 0)
					slide.GroupTransparency = 1
					task.delay(0.08 * index, function()
						if not slide.Parent or not isCurrent() then
							return
						end
						tween(slide, 0.25, { GroupTransparency = 0 })
						local land = tween(slide, 0.25, { Position = restingPosition })
						land.Completed:Once(function()
							if slide.Parent and isCurrent() then
								revealStat(row, entry.value, outcome, false, isCurrent)
							end
						end)
					end)
				end
			end

			local average = result.totals[shownSide] / #Categories
			center.Show(fighter, winner == shownSide, average, flipping, winner == nil)

			updateRadar(values)
			if tower and shownSide == 1 then
				-- Cash reward under the radar, in the radar panel's style; the amount counts up.
				local rewards = Theme.MakeFrame(detail, "TowerRewards", Color3.fromHex("0E0F16"), 18)
				rewards.BackgroundTransparency = 0.1
				rect(rewards, 0.66, 0.69, 0.32, 0.16)
				Theme.AddStroke(rewards, 2, Color3.fromHex("2A2D3E"))
				local caption = resultText(rewards, "Cash", 34, 3)
				caption.TextColor3 = COLORS.lemon
				rect(caption, 0.03, 0.06, 0.94, 0.46)
				if tower.won and tower.saved then
					countTo(caption, 0, tower.reward, 0.8, "+$%.0f CASH", isCurrent)
				else
					caption.Text = if tower.won then "REWARD PENDING" else "NO CASH EARNED"
				end
				local nextFloor = resultText(rewards, "NextReward", 20, 2)
				rect(nextFloor, 0.03, 0.54, 0.94, 0.38)
				nextFloor.Text = if tower.complete
					then "100 FLOORS"
					elseif tower.won then "NEXT FLOOR: $" .. tostring(tower.nextReward)
					else "FREE RETRY"
			end
		end
		renderSide(false)
		-- FLIP shows the other side (in the tower: the boss, with the crown if it won).
		local flip, flipLabel = button(board, "Flip", "amber", "FLIP")
		flip.AutoButtonColor = true
		flip.Selectable = true
		rect(flipLabel, 0.05, 0.15, 0.90, 0.70)
		center.SetFlip(flip)
		flip.Activated:Connect(function()
			if isCurrent() then
				shownSide = 3 - shownSide
				renderSide(true)
			end
		end)

		local actionLabel = if tutorial
			then (if winner == 1 then "CONTINUE" else "TRY AGAIN")
			elseif not tower then "REMATCH"
			elseif not tower.saved then "RETRY SAVE"
			elseif not tower.won then "RETRY"
			else "NEXT FLOOR"
		local again, againLabel = button(board, "Rematch", "amber", actionLabel)
		local leave = button(board, "Leave", "red", "LEAVE")
		leave.Visible = not tutorial
		if tower then
			again.Visible = not (tower.complete and tower.saved)
		elseif not tutorial then
			rect(againLabel, 0.05, 0.37, 0.9, 0.49)
			local status = Theme.MakeFrame(again, "Status", nil, 0)
			rect(status, 0.05, 0.08, 0.9, 0.29)
			local layout = Instance.new("UIListLayout")
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			layout.VerticalAlignment = Enum.VerticalAlignment.Center
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 4)
			layout.Parent = status

			local votes = resultText(status, "Votes", 24, 2)
			local seconds = resultText(status, "Seconds", 24, 2)
			seconds.LayoutOrder = 1
			for _, part in { votes, seconds } do
				part.TextScaled = false
				part.AutomaticSize = Enum.AutomaticSize.X
				part.Size = UDim2.fromScale(0, 1)
			end
			local pulse = addScale(seconds)
			local lastSeconds = -1
			local function sizeStatus()
				local fontSize = math.clamp(math.round(status.AbsoluteSize.Y * 0.85), 11, 24)
				votes.TextSize, seconds.TextSize = fontSize, fontSize
			end
			status:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeStatus)
			sizeStatus()

			updateRematchStatus = function(state: RematchState)
				seconds.Visible = not state.opponentLeft
				if state.opponentLeft then
					votes.Text = "Opponent left"
					votes.TextColor3 = COLORS.white
					return
				end
				local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
				local urgent = left <= 5
				votes.Text = `{#state.voted}/{state.needed} •`
				seconds.Text = `{left}s`
				votes.TextColor3 = if urgent then URGENT_STATUS else COLORS.white
				seconds.TextColor3 = votes.TextColor3
				if
					urgent
					and left ~= lastSeconds
					and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true
				then
					TweenService
						:Create(pulse, TweenInfo.new(0.09, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0, true), {
							Scale = 1.12,
						})
						:Play()
				end
				lastSeconds = left
			end
			rematchButton = again
			if rematch then
				setRematch(rematch)
			end
			task.spawn(function()
				while isCurrent() and rematchButton == again do
					if rematch and updateRematchStatus then
						updateRematchStatus(rematch)
					end
					task.wait(0.25)
				end
			end)
		end

		again.Activated:Connect(function()
			if again.Interactable then
				if tutorial then
					if callbacks.onTutorialNext then
						callbacks.onTutorialNext()
					end
					return
				end
				if not tower then
					lockRematch(again, false)
				end
				callbacks.onRematch()
			end
		end)
		leave.Activated:Connect(callbacks.onLeave)
		-- Tower Complete has LEAVE only, centred.
		local alone = not again.Visible
		mountResultButton(again, 0.345, 0)
		mountResultButton(leave, if alone then 0.5 else 0.655, if alone then 0 else 0.06)

		local function fitDetail()
			local size = board.AbsoluteSize
			-- Use the landscape margins without stretching the cards or the radar.
			if not tower then
				local margin = math.max(0, (root.AbsoluteSize.X - size.X) / 2 - 8)
				local spread = if size.Y < 420 then math.min(size.X * 0.10, margin) else 0
				detail.Position = UDim2.fromOffset(-spread, 0)
				radarPanel.Position = UDim2.new(0.65, spread, 0.2, 0)
			end
			local lowerEdge = if tower then 0.85 else 0.80
			local available = math.max(0, resultFooterTop(size) - 6)
			detailLayout.Size = UDim2.new(1, 0, 0, math.min(size.Y, available / lowerEdge))
		end
		local resize = board:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitDetail)
		local viewportResize = root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitDetail)
		detail.Destroying:Once(function()
			viewportResize:Disconnect()
			resize:Disconnect()
		end)
		fitDetail()

		if winner and fighters[winner].userId == myUserId then
			ArenaAudio.Play("win")
			if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true then
				confetti(board)
			end
		end
	end

	local function showResult(state: ResultState, isCurrent: () -> boolean)
		stopHeadMotion()
		rematch = state.rematch
		local winner = state.result.winner
		for side, column in columns do
			column.avg.Text = string.format("%.1f", state.result.totals[side] / #Categories)
			local bot = column.head:FindFirstChild("BotPortrait")
			if bot and bot:IsA("ImageLabel") then
				BotAvatar.Apply(bot, if winner == nil then "neutral" elseif side == winner then "victory" else "sad")
			end
		end
		if clashText then
			clashText.Text = if winner then "" else "DRAW"
		end
		if winner then
			local loser = columns[3 - winner]
			local direction = if loser.left then -1 else 1
			tween(loser.group, 0.9, {
				Position = loser.home + UDim2.fromScale(0, 0.9),
				Rotation = 25 * direction,
			}, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			tween(loser.fade, 0.9, { GroupTransparency = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			local champion = columns[winner]
			tween(
				champion.group,
				0.7,
				{ Position = UDim2.fromScale(0.42, champion.home.Y.Scale) },
				Enum.EasingStyle.Back
			)
		end
		task.delay(Config.BattleEliminationSeconds, function()
			if isCurrent() then
				buildWinnerScreen(state.result, isCurrent, state.tower, state.tutorial ~= nil)
			end
		end)
	end

	-- The opponent quit mid-match: this player wins by forfeit.
	local function showForfeit(state: ForfeitState, isCurrent: () -> boolean)
		clearBoard()
		ArenaAudio.Play("win")
		local me = Players.LocalPlayer

		resultHeading(board, "WINNER", "YOU WIN!", 0.02, false)

		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		rect(holder, 0.37, 0.27, 0.26, 0.4)
		holder.Parent = board
		local face = avatar(holder, me.UserId, me.DisplayName)
		face.AnchorPoint = Vector2.new(0.5, 0)
		face.Position = UDim2.fromScale(0.5, 0.08)
		face.Size = UDim2.fromScale(0.92, 0.92)
		face.SizeConstraint = Enum.SizeConstraint.RelativeYY
		local crown = Art.Image(holder, "crown")
		crown.AnchorPoint = Vector2.new(0.5, 0.5)
		crown.Size = UDim2.fromScale(0.4, 0.4)
		crown.SizeConstraint = Enum.SizeConstraint.RelativeYY
		crown.Rotation = -10
		crown.ZIndex = 5
		crown.Position = UDim2.fromScale(0.5, -0.6)
		tween(crown, 0.7, { Position = UDim2.fromScale(0.5, 0.02) }, Enum.EasingStyle.Bounce)

		for _, x in { 0.12, 0.88 } do
			local trophy = Art.Image(board, "trophy")
			trophy.AnchorPoint = Vector2.new(0.5, 0.5)
			trophy.Position = UDim2.fromScale(x, 0.47)
			trophy.Size = UDim2.fromScale(0.2, 0.2)
			trophy.Rotation = if x < 0.5 then -8 else 8
			local scale = addScale(trophy)
			scale.Scale = 0
			task.delay(0.4, function()
				tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
			end)
		end

		local reason = titleLabel(board, "Reason", 26, COLORS.white)
		rect(reason, 0.1, 0.7, 0.8, 0.08)
		reason.Text = `{state.opponentName} quit the match`
		local countdown = label(board, "Countdown", Theme.DisplayFont, COLORS.ink, 18)
		local leave = button(board, "Leave", "red", "LEAVE")
		mountResultButton(leave, 0.5, 0)
		leave.Activated:Connect(callbacks.onLeave)
		local function fitNotice()
			local height = board.AbsoluteSize.Y
			local bottom = math.min(height * 0.84, resultFooterTop(board.AbsoluteSize) - 6)
			countdown.Position = UDim2.new(0.3, 0, 0, bottom - height * 0.06)
			countdown.Size = UDim2.fromScale(0.4, 0.06)
			reason.Position = UDim2.new(0.1, 0, 0, bottom - height * 0.14)
		end
		local resize = board:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitNotice)
		countdown.Destroying:Once(function()
			resize:Disconnect()
		end)
		fitNotice()

		task.spawn(function()
			while isCurrent() do
				local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
				countdown.Text = `Back to the Lobby in {left}s`
				task.wait(0.25)
			end
		end)
		if me:GetAttribute("ReduceArenaEffects") ~= true then
			confetti(board)
		end
	end

	return {
		root = root,
		Reset = reset,
		ShowForfeit = showForfeit,
		ShowIntro = showIntro,
		ShowClash = showClash,
		ShowResult = showResult,
		UpdateRematch = setRematch,
	}
end

return BattleView
