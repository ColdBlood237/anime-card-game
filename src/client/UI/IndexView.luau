--!strict
-- The Index popup: the player's card collection (opened by the right-rail Index tile).
--
-- Layout follows the reference (index_vid.mp4): a blue INDEX header with the collected
-- total, a detail panel on the left (tier frame, portrait, name, set reward and progress)
-- and tier tabs over a 5-column portrait grid on the right. Cards are collected by
-- winning them in auctions; the server owns the counts and pays each completed set once.
-- The Index never shows stats.
--
-- Motion, measured on the clip:
--   open       1.0 → 1.5 s: pops from ~60 % to full in ~0.2 s with a slight overshoot.
--   close      instant (the X tilts, then the popup is gone on the next frame).
--   X / tabs   hover grows ~8 % and tilts ~-4° in ~0.1 s (tabs don't tilt); squash 0.92.
--   tiles      hover only adds a yellow outline; click selects and pops the detail panel
--              (0.95 → 1, ~0.12 s).
--   frames     the A and S frames ping-pong six rendered frames at ~12 fps.
--   hint       the line under the bar cycles every ~2.5 s.
-- Reduced effects (ReduceArenaEffects) turns the frames and all hover/pop motion off.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local CardView = require(script.Parent.CardView)
local IndexArt = require(script.Parent.IndexArt)
local PopupKit = require(script.Parent.PopupKit)
local PublicCards = require(script.Parent.PublicCards)
local ShopArt = require(script.Parent.ShopArt)
local Style = require(script.Parent.Style)
local UniverseView = require(script.Parent.UniverseView)

local reduced = PopupKit.reduced
local tween = PopupKit.tween
local corner = PopupKit.corner
local stroke = PopupKit.stroke
local gradient = PopupKit.gradient
local frame = PopupKit.frame
local text = PopupKit.text
local chunky = PopupKit.chunky
type Chunky = PopupKit.Chunky

local C = Style.Colors
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 214, 60)
local LIME = Color3.fromRGB(140, 255, 120)
local MUTED = Color3.fromRGB(178, 188, 210)
local LOCKED_TINT = Color3.fromRGB(112, 112, 112)
local BODY_BLUE = Color3.fromRGB(34, 40, 54)
local PANEL_BLUE = Color3.fromRGB(42, 50, 68)
local TAB_OFF = { Color3.fromRGB(44, 54, 88), Color3.fromRGB(23, 29, 52) }
local TAB_ON = { Color3.fromRGB(255, 232, 102), C.yellowDark }
local TILE_BG = Color3.fromRGB(26, 22, 36)

local WIDTH = 900 -- design width; the height follows the screen
local HEADER = 84
local PAD = 14
local INNER_W = WIDTH - 6 - PAD * 2
local DETAIL_W = 244
local COLUMN_GAP = 14
local RIGHT_W = INNER_W - DETAIL_W - COLUMN_GAP
local TAB_H = 74 -- 44 px tall at the smallest phone scale
local TAB_GAP = 8
local GRID_GAP = 8
local GRID_PAD = 18 -- scroll bar + right padding
local NAME_H = 34
local CARD_ASPECT = 0.714 -- width / height of a playing card
local DETAIL_ART = 224 -- width of the detail text column
-- The frame cell is square but the frame itself is portrait-shaped; its opening is
-- centred. Zoom the cell slightly so the frame fills the panel (its glow can bleed
-- into the 14 px column gap). Text sits over the bottom of the card, as in the reference.
local FRAME_BOX = 336
local ART_W = FRAME_BOX * 0.345
local ART_H = FRAME_BOX * 0.49
local ART_X = (FRAME_BOX - ART_W) / 2
local ART_Y = (FRAME_BOX - ART_H) / 2
local DETAIL_CONTENT_H = 420
local HOVER = { scale = 1.08, tilt = -4, seconds = 0.1 }
local TAB_HOVER = { scale = 1.08, tilt = 0, seconds = 0.1 }
local FLIP_SECONDS = 1 / 12
local HINT_SECONDS = 2.5

type CardItem = PublicCards.Card
type Tile = {
	item: CardItem,
	holder: Frame,
	button: TextButton,
	outline: UIStroke,
	scale: UIScale,
	portrait: Frame,
	badge: Frame,
	badgeLabel: TextLabel,
	check: ImageLabel,
	checkScale: UIScale,
	glow: Frame,
	lock: ImageLabel,
	count: number,
	locked: boolean?,
	sparkle: TextLabel?,
	motion: Tween?,
}
type TabDef = { id: string, name: string, color: Color3 }
type Tab = { def: TabDef, button: Chunky, count: TextLabel }

export type Callbacks = { onClose: () -> () }
export type View = {
	root: Frame,
	Open: (state: { [string]: any }) -> (),
	Update: (state: { [string]: any }) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

local IndexView = {}

local TABS: { TabDef } = { { id = "ALL", name = "ALL", color = WHITE } }
for _, tier in Catalog.CardTiers do
	table.insert(TABS, { id = tier.id, name = tier.name, color = CardView.GetTierColor(tier.id) })
end

-- Highest tier first for the ALL tab (S → C).
local TIER_RANK: { [string]: number } = {}
for i, tier in Catalog.CardTiers do
	TIER_RANK[tier.id] = #Catalog.CardTiers - i + 1
end

local function withCommas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- The universe vote's badge art also covers our card series (One Piece has its own key).
local function seriesSlot(series: string): number?
	if series == "One Piece" then
		return UniverseView.TitleSlots.onepiece
	end
	return UniverseView.TitleSlots["anime:" .. series]
end

-- Uncollected portraits are darkened and desaturated; collected ones get their colour back.
local function tintPortrait(art: Frame, locked: boolean)
	for _, child in art:GetDescendants() do
		if child:IsA("ImageLabel") then
			child.ImageColor3 = if locked then LOCKED_TINT else WHITE
			child.ImageTransparency = if locked then 0.32 else 0
		elseif child:IsA("TextLabel") then
			child.TextTransparency = if locked then 0.6 else 0.25
		end
	end
end

local function copyCounts(source: { [string]: number }): { [string]: number }
	return table.clone(source)
end

function IndexView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "Index"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.ZIndex = 20
	root.Parent = parent

	-- Holder (fit to screen) with a separate open-pop multiplier, as in ShopView.
	local popup = frame(root, "Popup", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDTH, 560))
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.BackgroundTransparency = 1
	local fit = Instance.new("UIScale")
	fit.Parent = popup
	local pop = 1

	-- Body: translucent dark grey with the stud texture; the lobby shows through.
	local body = frame(popup, "Body", UDim2.fromOffset(3, HEADER - 6), UDim2.new(1, -6, 1, -(HEADER - 6) - 3))
	body.BackgroundColor3 = BODY_BLUE
	body.BackgroundTransparency = 0.22
	corner(body, 12)
	stroke(body, 6)
	PopupKit.tiles(body, 35 * 22, 0.94)

	-- Header: royal blue, big INDEX on the left, gold total and the red X on the right.
	local header = frame(popup, "Header", UDim2.fromOffset(3, 3), UDim2.new(1, -6, 0, HEADER))
	header.BackgroundTransparency = 1
	local headerFill = frame(header, "Fill", UDim2.new(), UDim2.fromScale(1, 1))
	corner(headerFill, 12)
	stroke(headerFill, 6)
	gradient(headerFill, Color3.fromRGB(70, 150, 255), Color3.fromRGB(24, 72, 210), 90)
	PopupKit.tiles(headerFill)
	local title = text(header, "Title", 54, WHITE, 5)
	title.Position = UDim2.fromOffset(24, 6)
	title.Size = UDim2.new(0.4, 0, 1, -12)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "INDEX"
	title.ZIndex = 4
	local total = text(header, "Total", 40, GOLD, 4)
	total.AnchorPoint = Vector2.new(1, 0.5)
	total.Position = UDim2.new(1, -94, 0.5, 0)
	total.Size = UDim2.fromOffset(220, 64)
	total.TextXAlignment = Enum.TextXAlignment.Right
	total.ZIndex = 4
	local close = chunky(header, "Close", "X", PopupKit.RED, 44, HOVER, callbacks.onClose)
	close.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	close.hitbox.Position = UDim2.new(1, -12, 0.5, 0)
	close.hitbox.Size = UDim2.fromOffset(74, 74)
	close.hitbox.ZIndex = 2
	local innerBorder = frame(close.visual, "Inner", UDim2.fromOffset(5, 5), UDim2.new(1, -10, 1, -10))
	innerBorder.BackgroundTransparency = 1
	corner(innerBorder, 5)
	stroke(innerBorder, 2, Color3.fromRGB(255, 200, 200))

	-- ============================================================ detail panel (left)
	local detail = frame(body, "Detail", UDim2.fromOffset(PAD, PAD), UDim2.fromOffset(DETAIL_W, 100))
	detail.BackgroundColor3 = PANEL_BLUE
	detail.BackgroundTransparency = 0.12
	detail.ClipsDescendants = true
	corner(detail, 10)
	stroke(detail, 4)
	-- Fit box: scales the content down on short screens without shrinking the panel.
	local fitBox = frame(detail, "Fit", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(DETAIL_W - 20, DETAIL_CONTENT_H))
	fitBox.AnchorPoint = Vector2.new(0.5, 0.5)
	fitBox.BackgroundTransparency = 1
	local detailFit = Instance.new("UIScale")
	detailFit.Parent = fitBox
	local content = frame(fitBox, "Content", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
	content.AnchorPoint = Vector2.new(0.5, 0.5)
	content.BackgroundTransparency = 1
	local popScale = Instance.new("UIScale")
	popScale.Parent = content

	-- The portrait covers the backing in the centre of the frame sprite.
	local square = frame(content, "PortraitFrame", UDim2.new(0.5, 0, 0, -31), UDim2.fromOffset(FRAME_BOX, FRAME_BOX))
	square.AnchorPoint = Vector2.new(0.5, 0)
	square.BackgroundTransparency = 1
	local detailPortrait = frame(square, "Portrait", UDim2.fromOffset(ART_X, ART_Y), UDim2.fromOffset(ART_W, ART_H))
	detailPortrait.BackgroundColor3 = Color3.fromRGB(20, 18, 28)
	detailPortrait.ClipsDescendants = true
	detailPortrait.ZIndex = 2
	corner(detailPortrait, 2)
	-- Darken the bottom of the card so the overlaid name stays readable.
	local fade = frame(detailPortrait, "Fade", UDim2.fromScale(0, 0.38), UDim2.fromScale(1, 0.62))
	fade.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
	fade.ZIndex = 3
	local fadeGradient = Instance.new("UIGradient")
	fadeGradient.Rotation = 90
	fadeGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	fadeGradient.Parent = fade
	local frameImage = IndexArt.Image(square, "frame_c")
	frameImage.Size = UDim2.fromScale(1, 1)

	-- The card name sits over the bottom of the portrait, series and tier under it.
	local detailName = text(square, "Name", 20, WHITE, 2)
	detailName.Position = UDim2.new(0.5, -DETAIL_ART / 2, 0, ART_Y + ART_H - 38)
	detailName.Size = UDim2.fromOffset(DETAIL_ART, 36)
	detailName.TextWrapped = true
	detailName.ZIndex = 4
	local detailSeries = text(square, "Series", 12, MUTED, 1)
	detailSeries.Position = UDim2.new(0.5, -DETAIL_ART / 2, 0, ART_Y + ART_H + 4)
	detailSeries.Size = UDim2.fromOffset(DETAIL_ART, 15)
	detailSeries.ZIndex = 4
	local detailTier = text(square, "Tier", 12, WHITE, 1)
	detailTier.Position = UDim2.new(0.5, -DETAIL_ART / 2, 0, ART_Y + ART_H + 19)
	detailTier.Size = UDim2.fromOffset(DETAIL_ART, 15)
	detailTier.ZIndex = 4

	local rewardTitle = text(content, "RewardTitle", 14, WHITE, 1)
	rewardTitle.Position = UDim2.fromOffset(0, 266)
	rewardTitle.Size = UDim2.fromOffset(DETAIL_ART, 16)
	rewardTitle.Text = "SET REWARD"
	local rewardRow = frame(content, "Reward", UDim2.new(0.5, -72, 0, 285), UDim2.fromOffset(144, 32))
	rewardRow.BackgroundTransparency = 1
	local rewardIcon = ShopArt.Image(rewardRow, "coin")
	rewardIcon.Position = UDim2.fromOffset(0, 2)
	rewardIcon.Size = UDim2.fromOffset(28, 28)
	rewardIcon.ZIndex = 2
	local detailReward = text(rewardRow, "Amount", 26, LIME, 3)
	detailReward.Position = UDim2.fromOffset(34, 0)
	detailReward.Size = UDim2.new(1, -34, 1, 0)
	detailReward.TextXAlignment = Enum.TextXAlignment.Left

	local bar = frame(content, "Progress", UDim2.fromOffset(0, 325), UDim2.fromOffset(DETAIL_ART, 34))
	bar.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
	bar.BackgroundTransparency = 0.15
	bar.ClipsDescendants = true
	corner(bar, 8)
	stroke(bar, 2)
	local barFill = frame(bar, "Fill", UDim2.new(), UDim2.fromScale(0, 1))
	barFill.BackgroundColor3 = C.yellow
	corner(barFill, 8)
	local barText = text(bar, "Text", 17, WHITE, 2)
	barText.Size = UDim2.fromScale(1, 1)
	barText.ZIndex = 3

	local hint = text(content, "Hint", 15, Color3.fromRGB(225, 230, 240), 1)
	hint.Position = UDim2.fromOffset(0, 365)
	hint.Size = UDim2.fromOffset(DETAIL_ART, 44)
	hint.TextWrapped = true

	-- ============================================================ tabs + grid (right)
	local right =
		frame(body, "Right", UDim2.fromOffset(PAD + DETAIL_W + COLUMN_GAP, PAD), UDim2.fromOffset(RIGHT_W, 100))
	right.BackgroundTransparency = 1
	local tabRow = frame(right, "Tabs", UDim2.new(), UDim2.fromOffset(RIGHT_W, TAB_H))
	tabRow.BackgroundTransparency = 1
	local tabWidth = math.floor((RIGHT_W - (#TABS - 1) * TAB_GAP) / #TABS)

	local showTab: (string, boolean) -> ()

	local tabs: { Tab } = {}
	for i, def in TABS do
		local button = chunky(tabRow, "Tab_" .. def.id, def.name, TAB_OFF, 20, TAB_HOVER, function()
			showTab(def.id, false)
		end)
		button.hitbox.Position = UDim2.fromOffset((i - 1) * (tabWidth + TAB_GAP), 0)
		button.hitbox.Size = UDim2.fromOffset(tabWidth, TAB_H)
		button.label.Position = UDim2.fromScale(0.5, 0.32)
		button.label.Size = UDim2.new(1, -8, 0.44, 0)
		button.label.TextColor3 = def.color
		local count = text(button.visual, "Count", 16, Color3.fromRGB(214, 220, 236), 2)
		count.AnchorPoint = Vector2.new(0.5, 0)
		count.Position = UDim2.fromScale(0.5, 0.55)
		count.Size = UDim2.new(1, -8, 0, 22)
		table.insert(tabs, { def = def, button = button, count = count })
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Grid"
	scroll.Position = UDim2.fromOffset(0, TAB_H + 10)
	scroll.Size = UDim2.new(1, 0, 1, -(TAB_H + 10))
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = Color3.fromRGB(220, 230, 240)
	scroll.ElasticBehavior = Enum.ElasticBehavior.Never -- no bounce at the ends
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 2
	scroll.Parent = right
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = scroll
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = scroll

	-- ============================================================ state
	local cards: { CardItem } = {}
	local tabCards: { [string]: { CardItem } } = {}
	local tiles: { [string]: Tile } = {}
	local lastState: { [string]: any } = {}
	local lastCounts: { [string]: number } = {}
	local built = false
	local open = false
	local selected: CardItem? = nil
	local selectedId: string? = nil
	local currentTab = "ALL"
	local hoveredId: string? = nil
	local hintIndex = 1
	local frameTier = ""
	local frameCells = { "frame_c" }
	local frameIndex = 1
	local currentColumns = 0
	local openVersion = 0
	local popMotion: Tween? = nil
	local popDriver: NumberValue? = nil
	local detailArt: Frame? = nil
	local detailMotion: Tween? = nil

	local function loadCards(): boolean
		if #cards > 0 then
			return true
		end
		local data = PublicCards.Read()
		if not data then
			return false
		end
		cards = table.clone(data.cards)
		-- ALL: highest tier first, then series and name. Tier tabs keep series + name.
		table.sort(cards, function(a, b)
			local rankA, rankB = TIER_RANK[a.tier] or 99, TIER_RANK[b.tier] or 99
			if rankA ~= rankB then
				return rankA < rankB
			end
			if a.series ~= b.series then
				return a.series < b.series
			end
			if a.name ~= b.name then
				return a.name < b.name
			end
			return a.id < b.id
		end)
		table.clear(tabCards)
		tabCards.ALL = table.clone(cards)
		for _, tier in Catalog.CardTiers do
			local list = {}
			for _, item in cards do
				if item.tier == tier.id then
					table.insert(list, item)
				end
			end
			tabCards[tier.id] = list
		end
		return true
	end

	local function countsFrom(state: { [string]: any }): { [string]: number }
		local profile = state.profile
		if not profile or type(profile.cards) ~= "table" then
			return {}
		end
		return profile.cards :: { [string]: number }
	end

	local function countOf(item: CardItem): number
		return countsFrom(lastState)[item.id] or 0
	end

	local selectCard: (CardItem, boolean) -> ()

	local function makeTile(item: CardItem): Tile
		local holder = frame(scroll, "Card_" .. item.id, UDim2.new(), UDim2.new())
		holder.BackgroundTransparency = 1
		holder.Visible = false

		-- Soft tier-coloured glow behind a complete card.
		local glow = frame(holder, "Glow", UDim2.fromOffset(-4, -4), UDim2.new(1, 8, 1, 8))
		glow.BackgroundColor3 = item.tierColor
		glow.BackgroundTransparency = 0.68
		glow.Visible = false
		corner(glow, 9)

		local button = Instance.new("TextButton")
		button.Name = item.id
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundColor3 = TILE_BG
		button.BorderSizePixel = 0
		button.ClipsDescendants = true
		button.Size = UDim2.fromScale(1, 1)
		button.ZIndex = 1
		corner(button, 6)
		button.Parent = holder
		local outline = stroke(button, 3, item.tierColor)

		local portrait = CardView.CreatePortrait({
			id = item.id,
			name = item.name,
			anime = item.series,
			image = item.image,
			imageRect = item.imageRect,
			tier = item.tier,
		})
		portrait.Size = UDim2.fromScale(1, 1)
		portrait.ZIndex = 1
		portrait.Parent = button

		-- Big orange padlock on uncollected cards.
		local lock = IndexArt.Image(button, "lock")
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.46)
		lock.Size = UDim2.fromOffset(96, 96)
		lock.Visible = false
		lock.ZIndex = 4

		-- Series emblem, from the universe vote's badge sheet when this series has one.
		local slot = seriesSlot(item.series)
		if slot then
			local plate = frame(button, "Emblem", UDim2.fromOffset(4, 4), UDim2.fromOffset(52, 30))
			plate.BackgroundColor3 = Color3.fromRGB(10, 12, 20)
			plate.BackgroundTransparency = 0.3
			plate.ZIndex = 3
			corner(plate, 5)
			local emblem = Instance.new("ImageLabel")
			emblem.Name = "Badge"
			emblem.BackgroundTransparency = 1
			emblem.Image = UniverseView.TitleSheet
			emblem.ImageRectOffset = Vector2.new(4 + (slot % 3) * 300, 4 + (slot // 3) * 176)
			emblem.ImageRectSize = UniverseView.TitleRectSize
			emblem.ScaleType = Enum.ScaleType.Fit
			emblem.AnchorPoint = Vector2.new(0.5, 0.5)
			emblem.Position = UDim2.fromScale(0.5, 0.5)
			emblem.Size = UDim2.fromScale(0.88, 0.84)
			emblem.ZIndex = 4
			emblem.Parent = plate
		end

		local badge = frame(button, "Progress", UDim2.new(1, -4, 0, 4), UDim2.fromOffset(40, 20))
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.BackgroundColor3 = Color3.fromRGB(10, 12, 20)
		badge.BackgroundTransparency = 0.15
		badge.Visible = false
		badge.ZIndex = 4
		corner(badge, 9)
		stroke(badge, 2)
		local badgeLabel = text(badge, "Count", 14, WHITE, 1)
		badgeLabel.Size = UDim2.fromScale(1, 1)
		badgeLabel.ZIndex = 5

		local strip = frame(button, "NameStrip", UDim2.new(0, 0, 1, -NAME_H), UDim2.new(1, 0, 0, NAME_H))
		strip.BackgroundColor3 = Color3.fromRGB(10, 12, 20)
		strip.BackgroundTransparency = 0.25
		strip.ZIndex = 3
		local name = text(strip, "Name", 16, WHITE, 2)
		name.Position = UDim2.fromOffset(3, 0)
		name.Size = UDim2.new(1, -6, 1, 0)
		name.TextWrapped = true
		name.Text = item.name
		name.ZIndex = 4

		local check = IndexArt.Image(button, "check")
		check.AnchorPoint = Vector2.new(1, 1)
		check.Position = UDim2.new(1, -5, 1, -(NAME_H + 4))
		check.Size = UDim2.fromOffset(26, 26)
		check.Visible = false
		check.ZIndex = 5
		local checkScale = Instance.new("UIScale")
		checkScale.Parent = check

		local scale = Instance.new("UIScale")
		scale.Parent = holder

		button.MouseEnter:Connect(function()
			hoveredId = item.id
			outline.Color = C.yellow
		end)
		button.MouseLeave:Connect(function()
			if hoveredId == item.id then
				hoveredId = nil
			end
			outline.Color = if selectedId == item.id then C.yellow else item.tierColor
		end)
		button.Activated:Connect(function()
			selectCard(item, true)
		end)

		return {
			item = item,
			holder = holder,
			button = button,
			outline = outline,
			scale = scale,
			portrait = portrait,
			badge = badge,
			badgeLabel = badgeLabel,
			check = check,
			checkScale = checkScale,
			glow = glow,
			lock = lock,
			count = -1,
		}
	end

	local function buildTiles()
		if built or #cards == 0 then
			return
		end
		built = true
		for _, item in cards do
			tiles[item.id] = makeTile(item)
		end
	end

	local function renderTile(item: CardItem)
		local tile = tiles[item.id]
		if not tile then
			return
		end
		local n = countOf(item)
		if tile.count == n and tile.locked ~= nil then
			return
		end
		local target = Catalog.CardTier(item.tier).target
		local locked = n == 0
		local complete = n >= target
		if tile.locked ~= locked then
			tintPortrait(tile.portrait, locked)
			tile.locked = locked
		end
		tile.count = n
		tile.badge.Visible = n > 0
		tile.badgeLabel.Text = string.format("%d/%d", n, target)
		tile.check.Visible = complete
		tile.glow.Visible = complete
		tile.lock.Visible = locked
	end

	local function setFrameTier(tier: string)
		local frames = IndexArt.TierFrames(tier)
		frameCells = frames
		frameIndex = 1
		IndexArt.SetCell(frameImage, frames[1])
	end

	local function updateHint()
		local item = selected
		if not item then
			return
		end
		local n = countOf(item)
		local target = Catalog.CardTier(item.tier).target
		local lines = {}
		if n >= target then
			lines = { "SET COMPLETE!" }
		else
			table.insert(lines, "FOUND IN " .. string.upper(item.series) .. " UNIVERSE!")
			if n > 0 then
				table.insert(lines, string.format("%d MORE TO GO!", target - n))
			end
			table.insert(lines, "WIN IT IN AN AUCTION TO COLLECT!")
		end
		hint.Text = lines[(hintIndex - 1) % #lines + 1]
	end

	local function updateProgress()
		local item = selected
		if not item then
			return
		end
		local n = countOf(item)
		local target = Catalog.CardTier(item.tier).target
		local complete = n >= target
		local fraction = if target > 0 then math.clamp(n / target, 0, 1) else 0
		barFill.Size = UDim2.fromScale(fraction, 1)
		barText.Text = if complete then "COMPLETE!" else string.format("%d/%d COLLECTED", n, target)
		barText.TextColor3 = if complete then C.green else WHITE
	end

	local function updateDetail(animate: boolean)
		local item = selected
		if not item then
			return
		end
		local tier = Catalog.CardTier(item.tier)
		detailName.Text = item.name
		detailSeries.Text = string.upper(item.series)
		detailTier.Text = string.upper(tier.name)
		detailTier.TextColor3 = item.tierColor
		if detailArt then
			detailArt:Destroy()
		end
		local portrait = CardView.CreatePortrait({
			id = item.id,
			name = item.name,
			anime = item.series,
			image = item.image,
			imageRect = item.imageRect,
			tier = item.tier,
		})
		detailArt = portrait
		portrait.Size = UDim2.fromScale(1, 1)
		portrait.Parent = detailPortrait
		if frameTier ~= item.tier then
			frameTier = item.tier
			setFrameTier(item.tier)
		end
		detailReward.Text = "$" .. withCommas(tier.cash)
		updateProgress()
		updateHint()
		if detailMotion then
			detailMotion:Cancel()
		end
		if animate and not reduced() then
			popScale.Scale = 0.95
			detailMotion = tween(popScale, 0.12, { Scale = 1 })
		else
			popScale.Scale = 1
		end
	end

	function selectCard(item: CardItem, animate: boolean)
		selected = item
		selectedId = item.id
		for _, tile in tiles do
			tile.outline.Color = if tile.item.id == item.id or tile.item.id == hoveredId
				then C.yellow
				else tile.item.tierColor
		end
		hintIndex = 1
		updateDetail(animate)
	end

	local function refreshCounts()
		local counts = PublicCards.Counts(countsFrom(lastState))
		total.Text = string.format("%d/%d", counts.ALL.collected, counts.ALL.total)
		for _, tab in tabs do
			local count = counts[tab.def.id]
			tab.count.Text = string.format("%d/%d", count.collected, count.total)
		end
	end

	local function refreshTiles()
		for _, item in cards do
			renderTile(item)
		end
	end

	local function stopTileMotion(tile: Tile)
		if tile.motion then
			tile.motion:Cancel()
			tile.motion = nil
		end
		if tile.sparkle then
			tile.sparkle:Destroy()
			tile.sparkle = nil
		end
		tile.scale.Scale = 1
		tile.checkScale.Scale = 1
	end

	local function popTile(tile: Tile, complete: boolean)
		if reduced() or not tile.holder.Visible then
			return
		end
		stopTileMotion(tile)
		local sparkle = text(tile.button, "CollectionSparkle", 33, if complete then LIME else GOLD, 0)
		sparkle.AnchorPoint = Vector2.new(0.5, 0.5)
		sparkle.Position = UDim2.fromScale(0.6, 0.45)
		sparkle.Size = UDim2.fromOffset(48, 48)
		sparkle.Text = "✦"
		sparkle.ZIndex = 6
		tile.sparkle = sparkle
		local scale = if complete then tile.checkScale else tile.scale
		scale.Scale = if complete then 1.35 else 1.07
		tile.motion = tween(scale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
		tween(sparkle, 0.34, { Position = UDim2.fromScale(0.68, 0.22), TextTransparency = 1 }).Completed:Once(function()
			if tile.sparkle == sparkle then
				tile.sparkle = nil
				sparkle:Destroy()
			end
		end)
	end

	local function applyState(state: { [string]: any }, celebrate: boolean)
		local hadProfile = lastState.profile ~= nil
		lastState = state
		if not open then
			return
		end
		local counts = countsFrom(state)
		local popped = {}
		if celebrate and hadProfile and not reduced() then
			for _, item in cards do
				local count, old = counts[item.id] or 0, lastCounts[item.id] or 0
				local target = Catalog.CardTier(item.tier).target
				if (old == 0 and count > 0) or (old < target and count >= target) then
					table.insert(popped, item)
				end
			end
		end
		lastCounts = copyCounts(counts)
		refreshTiles()
		for _, item in popped do
			local tile = tiles[item.id]
			if tile then
				popTile(tile, (counts[item.id] or 0) >= Catalog.CardTier(item.tier).target)
			end
		end
		refreshCounts()
		updateProgress()
		updateHint()
	end

	function showTab(tabId: string, animate: boolean)
		currentTab = tabId
		local list = tabCards[tabId] or {}
		for _, item in cards do
			local tile = tiles[item.id]
			if tile then
				tile.holder.Visible = false
			end
		end
		for i, item in list do
			local tile = tiles[item.id]
			if tile then
				tile.holder.LayoutOrder = i
				tile.holder.Visible = true
			end
		end
		for _, tab in tabs do
			local on = tab.def.id == tabId
			tab.button.SetColors(if on then TAB_ON else TAB_OFF)
			tab.button.label.TextColor3 = if on then C.navy else tab.def.color
			tab.count.TextColor3 = if on then C.navy else Color3.fromRGB(214, 220, 236)
			tab.count.TextTransparency = if on then 0.15 else 0.25
		end
		scroll.CanvasPosition = Vector2.zero
		local first = list[1]
		if first then
			selectCard(first, animate)
		end
	end

	local function fitToScreen()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local compact = UserInputService.TouchEnabled or size.X < 1000
		local share = if compact then 0.95 else 0.75
		local scale = math.min(size.X * share / WIDTH, 1.6)
		local height = math.min(size.Y * 0.94 / scale, 660)
		popup.Size = UDim2.fromOffset(WIDTH, height)
		fit.Scale = scale * pop
		local touchHeight = math.ceil(44 / scale)
		local tabHeight = math.max(TAB_H, touchHeight)
		local closeSize = math.max(74, touchHeight)
		local headerHeight = math.max(HEADER, closeSize + 10)
		local bodyTop = headerHeight - 6
		header.Size = UDim2.new(1, -6, 0, headerHeight)
		total.Position = UDim2.new(1, -closeSize - 20, 0.5, 0)
		close.hitbox.Size = UDim2.fromOffset(closeSize, closeSize)
		body.Position = UDim2.fromOffset(3, bodyTop)
		body.Size = UDim2.new(1, -6, 1, -bodyTop - 3)
		local panelHeight = math.max(120, height - headerHeight - PAD * 2)
		detail.Size = UDim2.fromOffset(DETAIL_W, panelHeight)
		right.Size = UDim2.fromOffset(RIGHT_W, panelHeight)
		detailFit.Scale = math.min((panelHeight - 16) / DETAIL_CONTENT_H, 1)
		tabRow.Size = UDim2.fromOffset(RIGHT_W, tabHeight)
		for _, tab in tabs do
			tab.button.hitbox.Size = UDim2.fromOffset(tabWidth, tabHeight)
		end
		scroll.Position = UDim2.fromOffset(0, tabHeight + 10)
		scroll.Size = UDim2.new(1, 0, 1, -(tabHeight + 10))
		-- 5 columns on desktop, 4 on phones and narrow windows.
		local columns = if compact then 4 else 5
		if columns ~= currentColumns then
			currentColumns = columns
			local area = RIGHT_W - GRID_PAD
			local cell = math.floor((area - (columns - 1) * GRID_GAP) / columns)
			gridLayout.FillDirectionMaxCells = columns
			gridLayout.CellSize = UDim2.fromOffset(cell, math.floor(cell / CARD_ASPECT))
		end
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToScreen)

	local function stopMotion()
		if popMotion then
			popMotion:Cancel()
			popMotion = nil
		end
		if popDriver then
			popDriver:Destroy()
			popDriver = nil
		end
		pop = 1
		if detailMotion then
			detailMotion:Cancel()
			detailMotion = nil
		end
		popScale.Scale = 1
		close.Rest()
		for _, tab in tabs do
			tab.button.Rest()
		end
		for _, tile in tiles do
			stopTileMotion(tile)
		end
		frameIndex = 1
		IndexArt.SetCell(frameImage, frameCells[1])
		fitToScreen()
	end

	local view = {} :: View
	view.root = root

	function view.Open(state: { [string]: any })
		if open then
			applyState(state, true) -- already open (e.g. a snapshot): keep tab and selection
			return
		end
		lastState = state
		lastCounts = copyCounts(countsFrom(state))
		open = true
		openVersion += 1
		local version = openVersion
		root.Visible = true
		if loadCards() then
			buildTiles()
		end
		refreshTiles()
		refreshCounts()
		showTab("ALL", false) -- always reopen on ALL, first card, at the top
		fitToScreen()
		if not reduced() then
			local driver = Instance.new("NumberValue")
			popDriver = driver
			driver.Value = 0.6
			driver.Changed:Connect(function(value)
				pop = value
				fitToScreen()
			end)
			pop = 0.6
			fitToScreen()
			popMotion = tween(driver, 0.22, { Value = 1 }, Enum.EasingStyle.Back)
			popMotion.Completed:Once(function()
				if popDriver == driver then
					popDriver = nil
					popMotion = nil
					driver:Destroy()
				end
			end)
		end
		if #cards == 0 then
			task.spawn(function()
				local folder = ReplicatedStorage:WaitForChild("PublicCardIndex", 30)
				if not folder then
					return
				end
				local deadline = os.clock() + 10
				while open and version == openVersion and os.clock() < deadline do
					if loadCards() then
						buildTiles()
						lastCounts = copyCounts(countsFrom(lastState))
						refreshTiles()
						refreshCounts()
						showTab(currentTab, false)
						return
					end
					task.wait(0.1)
				end
			end)
		end
	end

	function view.Update(state: { [string]: any })
		applyState(state, true)
	end

	function view.Close()
		if not open then
			return
		end
		open = false
		root.Visible = false -- instant
		stopMotion()
		for _, tile in tiles do
			tile.holder:Destroy()
		end
		table.clear(tiles)
		built = false
		selected, selectedId, hoveredId = nil, nil, nil
	end

	function view.IsOpen()
		return open
	end

	-- Flipbooks: run only on the detail panel, only while the popup is up.
	task.spawn(function()
		while true do
			if not open or #frameCells < 2 or reduced() then
				task.wait(0.25)
				continue
			end
			task.wait(FLIP_SECONDS)
			if open and not reduced() then
				frameIndex = frameIndex % #frameCells + 1
				IndexArt.SetCell(frameImage, frameCells[frameIndex])
			end
		end
	end)

	Players.LocalPlayer:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(function()
		if open and reduced() then
			stopMotion()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(HINT_SECONDS)
			if open and selected then
				hintIndex += 1
				updateHint()
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if open and (input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape) then
			callbacks.onClose()
		end
	end)

	task.defer(fitToScreen)
	return view
end

return IndexView
