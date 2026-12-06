--!strict
-- Builds the UI of one card. Every screen that shows a card (auction, placement,
-- battle) uses this, so the card's look is changed here and nowhere else.
--
-- Stats are optional: during the auction the server sends no stats (see game.md),
-- and the card shows "Stats hidden" instead.

local Categories = require(game:GetService("ReplicatedStorage").Shared.Categories)

export type Stats = { strength: number, speed: number, durability: number, ability: number, iq: number }
export type ImageRect = { x: number, y: number, size: number }
export type CardInfo = {
	id: string,
	name: string,
	anime: string,
	image: string,
	imageRect: ImageRect?,
	tier: string,
	stats: Stats?,
}

local CARD_ASPECT = 0.714 -- width / height of a playing card
local PLACEHOLDER_IMAGE = "PLACEHOLDER"

local COLORS = {
	card = Color3.fromRGB(30, 24, 40),
	art = Color3.fromRGB(48, 40, 62),
	text = Color3.fromRGB(242, 238, 230),
	muted = Color3.fromRGB(165, 155, 175),
	badgeText = Color3.fromRGB(20, 16, 26),
}
local TIER_COLORS: { [string]: Color3 } = {
	S = Color3.fromRGB(232, 190, 90),
	A = Color3.fromRGB(176, 110, 230),
	B = Color3.fromRGB(80, 150, 235),
	C = Color3.fromRGB(150, 150, 160),
}

local CardView = {}

function CardView.GetTierColor(tier: string): Color3
	return TIER_COLORS[tier] or TIER_COLORS.C
end

local function addCorner(parent: Instance, scale: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(scale, 0)
	corner.Parent = parent
end

local function makeLabel(parent: Instance, name: string, font: Enum.Font, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextColor3 = color
	label.TextScaled = true
	label.Text = ""
	label.Parent = parent
	return label
end

-- "Monkey D. Luffy" -> "ML", "Gon Freecss (Adult)" -> "GF", "DIO" -> "D"
local function getInitials(name: string): string
	local words = string.split((string.gsub(name, "%b()", "")), " ")
	local letters = {}
	for _, word in words do
		if word ~= "" then
			table.insert(letters, string.upper(string.sub(word, 1, 1)))
		end
	end
	if #letters <= 1 then
		return letters[1] or "?"
	end
	return letters[1] .. letters[#letters]
end

-- Used by the auction's square portrait and the full card.
function CardView.CreatePortrait(card: CardInfo): Frame
	local art = Instance.new("Frame")
	art.Name = "Art"
	art.BackgroundColor3 = COLORS.art
	art.ClipsDescendants = true
	addCorner(art, 0.06)

	local initials = makeLabel(art, "Initials", Enum.Font.GothamBlack, CardView.GetTierColor(card.tier))
	initials.AnchorPoint = Vector2.new(0.5, 0.5)
	initials.Position = UDim2.fromScale(0.5, 0.5)
	initials.Size = UDim2.fromScale(0.7, 0.45)
	initials.TextTransparency = 0.25
	initials.Text = getInitials(card.name)

	if card.image ~= "" and card.image ~= PLACEHOLDER_IMAGE then
		local image = Instance.new("ImageLabel")
		image.Name = "Image"
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.ScaleType = Enum.ScaleType.Crop
		image.Image = card.image
		local imageRect = card.imageRect
		if imageRect then
			image.ImageRectOffset = Vector2.new(imageRect.x, imageRect.y)
			image.ImageRectSize = Vector2.new(imageRect.size, imageRect.size)
		end
		addCorner(image, 0.06)
		image.Parent = art
	end
	return art
end

local function buildArt(card: CardInfo, tierColor: Color3, parent: Instance)
	local art = CardView.CreatePortrait(card)
	art.Position = UDim2.fromScale(0.06, 0.045)
	art.Size = UDim2.fromScale(0.88, 0.52)
	art.Parent = parent

	local badge = Instance.new("Frame")
	badge.Name = "TierBadge"
	badge.Position = UDim2.fromScale(0.04, 0.04)
	badge.Size = UDim2.fromScale(0.24, 0.24)
	badge.BackgroundColor3 = tierColor
	badge.Parent = art
	addCorner(badge, 0.3)
	local badgeText = makeLabel(badge, "Tier", Enum.Font.GothamBlack, COLORS.badgeText)
	badgeText.Size = UDim2.fromScale(1, 1)
	badgeText.Text = card.tier
end

local function buildStats(stats: Stats?, parent: Instance)
	local area = Instance.new("Frame")
	area.Name = "Stats"
	area.BackgroundTransparency = 1
	area.Position = UDim2.fromScale(0.06, 0.8)
	area.Size = UDim2.fromScale(0.88, 0.16)
	area.Parent = parent

	if not stats then
		local hidden = makeLabel(area, "Hidden", Enum.Font.Gotham, COLORS.muted)
		hidden.Size = UDim2.fromScale(1, 0.6)
		hidden.Position = UDim2.fromScale(0, 0.2)
		hidden.Text = "Stats hidden"
		return
	end

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromScale(0.31, 0.45)
	grid.CellPadding = UDim2.fromScale(0.035, 0.1)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = area
	for index, stat in Categories do
		local value = (stats :: any)[stat.id] :: number
		local label = makeLabel(area, stat.short, Enum.Font.GothamBold, COLORS.text)
		label.LayoutOrder = index
		label.Text = `{stat.short} {value}`
	end
end

-- Returns a card Frame that fills its parent's width or height, keeping card proportions.
function CardView.Create(card: CardInfo): Frame
	local tierColor = CardView.GetTierColor(card.tier)

	local frame = Instance.new("Frame")
	frame.Name = card.id
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = COLORS.card
	addCorner(frame, 0.06)

	local stroke = Instance.new("UIStroke")
	stroke.Color = tierColor
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = CARD_ASPECT
	ratio.Parent = frame

	buildArt(card, tierColor, frame)

	local name = makeLabel(frame, "Name", Enum.Font.GothamBold, COLORS.text)
	name.Position = UDim2.fromScale(0.06, 0.6)
	name.Size = UDim2.fromScale(0.88, 0.1)
	name.Text = card.name

	local anime = makeLabel(frame, "Anime", Enum.Font.Gotham, COLORS.muted)
	anime.Position = UDim2.fromScale(0.06, 0.7)
	anime.Size = UDim2.fromScale(0.88, 0.07)
	anime.Text = card.anime

	buildStats(card.stats, frame)

	return frame
end

return CardView
