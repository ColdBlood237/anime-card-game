--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Art = require(script.Parent.Art)
local CardView = require(script.Parent.CardView)
local OfferSlot = require(script.Parent.OfferSlot)
local Kit = require(script.Parent.PopupKit)
local ProfileArt = require(script.Parent.ProfileArt)
local PublicCards = require(script.Parent.PublicCards)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local C = Style.Colors
local rgb = Color3.fromRGB
local WHITE, GOLD, MUTED = C.white, rgb(255, 215, 91), rgb(176, 191, 217)
local NAVY, PANEL, INSET = C.navy, rgb(36, 44, 60), rgb(37, 53, 78)
local DARK_BUTTON = { rgb(74, 91, 122), rgb(31, 42, 67) }
local HOVER = { scale = 1.08, tilt = -4, seconds = 0.1 }
local SUMMARY_HOVER = { scale = 1.03, tilt = 0, seconds = 0.1 }
local WIDTH = 1000
local LEFT = 260
local PAD = 12

type Page = "PROFILE" | "BEST 3" | "COLLECTION"
type FighterCard = { id: string, category: string, value: number }
type Build = { avg: number, at: number, cards: { FighterCard } }
type State = { [string]: any }
type Portrait = { host: Frame, art: Frame?, id: string? }
type CardSlot = { portrait: Portrait, name: TextLabel, value: TextLabel }
type BuildRow = { avg: TextLabel, fields: Frame, empty: TextLabel, cards: { CardSlot } }
type Stat = { name: string, icon: string, color: Color3 }
type Callbacks = { onClose: () -> () }
export type View = { Open: (State) -> (), Update: (State) -> (), Close: () -> (), IsOpen: () -> boolean }

local BIG_STATS: { Stat } = {
	{ name = "WINS", icon = "trophy", color = rgb(76, 182, 87) },
	{ name = "WIN RATE", icon = "target", color = rgb(62, 147, 247) },
	{ name = "BEST STREAK", icon = "flame", color = rgb(246, 139, 43) },
}
local SMALL_STATS: { Stat } = {
	{ name = "MATCHES", icon = "controller", color = rgb(159, 104, 239) },
	{ name = "STREAK", icon = "bolt", color = GOLD },
	{ name = "RATING", icon = "star", color = rgb(252, 157, 76) },
	{ name = "FLOOR", icon = "castle", color = rgb(242, 105, 117) },
	{ name = "QUESTS", icon = "scroll", color = rgb(72, 218, 198) },
	{ name = "TITLES", icon = "tag", color = rgb(241, 130, 195) },
}
local RANK_COLORS = { GOLD, rgb(188, 208, 227), rgb(216, 145, 94) }

local function pane(parent: Instance, name: string, pos: UDim2, size: UDim2, color: Color3?, outline: Color3?): Frame
	local f = Kit.frame(parent, name, pos, size)
	f.BackgroundColor3 = color or PANEL
	if not color then
		f.BackgroundTransparency = 1
	else
		Kit.corner(f, 9)
		Kit.stroke(f, 3, outline)
	end
	return f
end

local function label(
	parent: Instance,
	name: string,
	pos: UDim2,
	size: UDim2,
	maxSize: number,
	color: Color3?,
	left: boolean?
): TextLabel
	local item = Kit.text(parent, name, maxSize, color or WHITE)
	item.Position, item.Size = pos, size
	item.TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	return item
end

local function icon(parent: Instance, name: string, pos: UDim2, size: UDim2): ImageLabel
	local item = if name == "trophy"
		then Art.Image(parent, name)
		elseif name == "flame" then OfferSlot.Image(parent, name)
		else ProfileArt.Image(parent, name)
	item.Position, item.Size = pos, size
	item.ZIndex = 2
	return item
end

local function bar(parent: Instance, pos: UDim2, size: UDim2): (Frame, TextLabel)
	local track = pane(parent, "Progress", pos, size, rgb(12, 21, 39))
	track.ClipsDescendants = true
	local fill = Kit.frame(track, "Fill", UDim2.new(), UDim2.fromScale(0, 1))
	fill.BackgroundColor3 = GOLD
	local caption = label(track, "Value", UDim2.new(), UDim2.fromScale(1, 1), 22)
	return fill, caption
end

local function setPortrait(slot: Portrait, id: string?, data: any)
	if slot.id == id then
		return
	end
	if slot.art then
		slot.art:Destroy()
		slot.art = nil
	end
	local card = if id and data then data.byId[id] else nil
	slot.id = if card then id else nil
	if card then
		local art = CardView.CreatePortrait(card)
		art.Size = UDim2.fromScale(1, 1)
		art.Parent = slot.host
		slot.art = art
	end
end

local ProfileView = {}

function ProfileView.new(parent: Instance, callbacks: Callbacks): View
	local root = pane(parent, "PlayerProfile", UDim2.new(), UDim2.fromScale(1, 1))
	root.ZIndex = 20
	root.Visible = false
	local holder = pane(root, "Holder", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDTH, 584))
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	local fit = Instance.new("UIScale")
	fit.Parent = holder
	local popup = pane(holder, "Popup", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.InputSink = Enum.InputSink.All
	local pop = Instance.new("UIScale")
	pop.Parent = popup
	local body = pane(popup, "Body", UDim2.new(), UDim2.fromScale(1, 1), rgb(31, 39, 51))
	body.BackgroundTransparency = 0.18
	Kit.stroke(body, 5)
	Kit.tiles(body, 36 * 19, 0.96)

	local header = pane(popup, "Header", UDim2.new(), UDim2.new(1, 0, 0, 76))
	local headerFill = pane(header, "Fill", UDim2.new(), UDim2.fromScale(1, 1), WHITE)
	Kit.gradient(headerFill, rgb(70, 153, 255), rgb(24, 75, 211))
	Kit.tiles(headerFill, 110)
	local heading = label(header, "PageTitle", UDim2.fromOffset(18, 4), UDim2.new(1, -220, 1, -8), 49, WHITE, true)
	local showPage: (Page) -> ()
	local back = Kit.chunky(header, "Back", "‹", DARK_BUTTON, 50, HOVER, function()
		showPage("PROFILE")
	end)
	back.hitbox.AnchorPoint = Vector2.new(0, 0.5)
	back.hitbox.Position = UDim2.new(0, 11, 0.5, 0)
	back.hitbox.ZIndex = 2
	local close = Kit.chunky(header, "Close", "X", Kit.RED, 41, HOVER, callbacks.onClose)
	close.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	close.hitbox.Position = UDim2.new(1, -11, 0.5, 0)
	close.hitbox.ZIndex = 2
	local left = pane(body, "Player", UDim2.fromOffset(PAD, PAD), UDim2.new(0, LEFT, 1, -2 * PAD), INSET)
	left.ClipsDescendants = true
	local blue = pane(left, "AvatarBackdrop", UDim2.new(), UDim2.fromScale(1, 0.48))
	blue.BackgroundColor3, blue.BackgroundTransparency = WHITE, 0
	blue.ClipsDescendants = true
	Kit.gradient(blue, rgb(74, 159, 255), rgb(31, 80, 175))
	local burst = OfferSlot.Image(blue, "glow")
	burst.Position, burst.Size = UDim2.fromScale(0.5, 0.53), UDim2.fromOffset(380, 380)
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	burst.ImageColor3, burst.ImageTransparency = rgb(184, 216, 255), 0.55
	local avatarPlate =
		pane(left, "Avatar", UDim2.fromScale(0.5, 0.255), UDim2.fromOffset(192, 192), rgb(14, 35, 67), GOLD)
	avatarPlate.AnchorPoint = Vector2.new(0.5, 0.5)
	avatarPlate.ZIndex = 2
	local silhouette = icon(avatarPlate, "silhouette", UDim2.fromScale(0.15, 0.12), UDim2.fromScale(0.7, 0.76))
	local avatar = Instance.new("ImageLabel")
	avatar.Name = "Bust"
	avatar.BackgroundTransparency = 1
	avatar.Position, avatar.Size = UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.92, 0.92)
	avatar.ScaleType = Enum.ScaleType.Fit
	avatar.ZIndex = 3
	avatar.Parent = avatarPlate
	avatar:GetPropertyChangedSignal("IsLoaded"):Connect(function()
		silhouette.Visible = not avatar.IsLoaded
	end)
	local display = label(left, "DisplayName", UDim2.fromScale(0.04, 0.5), UDim2.fromScale(0.92, 0.1), 38)
	display.Text = player.DisplayName
	local username = label(left, "Username", UDim2.fromScale(0.05, 0.6), UDim2.fromScale(0.9, 0.065), 21, MUTED)
	username.Text = "@" .. player.Name
	local titlePlate =
		pane(left, "TitlePlate", UDim2.fromScale(0.07, 0.68), UDim2.fromScale(0.86, 0.08), rgb(15, 24, 43))
	local title = label(titlePlate, "EquippedTitle", UDim2.fromScale(0.03, 0), UDim2.fromScale(0.94, 1), 29)
	local nextTitle = label(left, "NextTitle", UDim2.fromScale(0.06, 0.775), UDim2.fromScale(0.88, 0.065), 18)
	local titleFill, titleProgress = bar(left, UDim2.fromScale(0.09, 0.846), UDim2.fromScale(0.82, 0.066))
	local since = label(left, "PlayingSince", UDim2.fromScale(0.045, 0.927), UDim2.fromScale(0.91, 0.052), 16, MUTED)

	local right = pane(body, "Pages", UDim2.fromOffset(LEFT + PAD * 2, PAD), UDim2.new(1, -LEFT - PAD * 3, 1, -PAD * 2))
	local pages: { [Page]: Frame } = {}
	for _, name: Page in { "PROFILE", "BEST 3", "COLLECTION" } do
		pages[name] = pane(right, name, UDim2.new(), UDim2.fromScale(1, 1))
	end
	local main = pages.PROFILE
	local statArea = pane(main, "Stats", UDim2.new(), UDim2.fromScale(1, 0.65))
	local bigValues: { TextLabel } = {}
	local smallValues: { TextLabel } = {}
	for i, stat in BIG_STATS do
		local tile = pane(statArea, stat.name, UDim2.new((i - 1) / 3, 4, 0, 0), UDim2.new(1 / 3, -8, 0.47, 0), WHITE)
		Kit.gradient(tile, stat.color, stat.color:Lerp(NAVY, 0.54))
		icon(tile, stat.icon, UDim2.fromScale(0.37, 0.04), UDim2.fromScale(0.26, 0.39))
		table.insert(bigValues, label(tile, "Value", UDim2.fromScale(0.05, 0.39), UDim2.fromScale(0.9, 0.37), 49))
		local titleText = label(tile, "Label", UDim2.fromScale(0.04, 0.75), UDim2.fromScale(0.92, 0.22), 21)
		titleText.Text = stat.name
	end
	for i, stat in SMALL_STATS do
		local tile = pane(
			statArea,
			stat.name,
			UDim2.new((i - 1) % 3 / 3, 4, 0.50 + ((i - 1) // 3) * 0.25, 0),
			UDim2.new(1 / 3, -8, 0.22, 0),
			PANEL
		)
		local accent = Kit.frame(tile, "Accent", UDim2.new(), UDim2.new(0, 7, 1, 0))
		accent.BackgroundColor3 = stat.color
		Kit.corner(accent, 3)
		icon(tile, stat.icon, UDim2.fromScale(0.07, 0.12), UDim2.fromScale(0.22, 0.76))
		local statLabel =
			label(tile, "Label", UDim2.fromScale(0.31, 0.06), UDim2.fromScale(0.65, 0.38), 17, WHITE, true)
		statLabel.Text = stat.name
		table.insert(
			smallValues,
			label(tile, "Value", UDim2.fromScale(0.31, 0.46), UDim2.fromScale(0.65, 0.48), 25, GOLD, true)
		)
	end

	local summaryArea = pane(main, "Summaries", UDim2.fromScale(0, 0.67), UDim2.fromScale(1, 0.33))
	local function summary(destination: Page, index: number, iconName: string): (Kit.Chunky, TextLabel)
		local button = Kit.chunky(summaryArea, destination, "", DARK_BUTTON, 24, SUMMARY_HOVER, function()
			showPage(destination)
		end)
		button.hitbox.Position = UDim2.new(index / 2, 4, 0, 0)
		button.hitbox.Size = UDim2.new(0.5, -8, 1, 0)
		button.outline.Color = GOLD:Lerp(NAVY, 0.15)
		button.hitbox.MouseEnter:Connect(function()
			button.outline.Color = rgb(255, 242, 154)
		end)
		button.hitbox.MouseLeave:Connect(function()
			button.outline.Color = GOLD:Lerp(NAVY, 0.15)
		end)
		icon(button.visual, iconName, UDim2.fromScale(0.03, 0.06), UDim2.fromScale(0.13, 0.26))
		local name =
			label(button.visual, "Page", UDim2.fromScale(0.17, 0.06), UDim2.fromScale(0.48, 0.26), 23, WHITE, true)
		name.Text = destination .. " ›"
		return button,
			label(button.visual, "Summary", UDim2.fromScale(0.65, 0.06), UDim2.fromScale(0.32, 0.26), 22, GOLD)
	end
	local bestSummary, bestAverage = summary("BEST 3", 0, "medal1")
	local collectionSummary, collectionTotal = summary("COLLECTION", 1, "cards")
	local fan = pane(bestSummary.visual, "Fan", UDim2.fromScale(0.045, 0.34), UDim2.fromScale(0.91, 0.61))
	local fanSlots: { Portrait } = {}
	for i = 1, #Categories do
		local slot = pane(
			fan,
			"Portrait",
			UDim2.fromScale(0.12 + (i - 1) * 0.16, 0.02 + math.abs(3 - i) * 0.035),
			UDim2.fromScale(0.25, 0.9),
			rgb(20, 33, 54),
			MUTED
		)
		slot.Rotation = (i - 3) * 8
		slot.ClipsDescendants = true
		table.insert(fanSlots, { host = slot })
	end
	local emptyFan =
		label(bestSummary.visual, "NoBuilds", UDim2.fromScale(0.05, 0.35), UDim2.fromScale(0.90, 0.52), 25, MUTED)
	emptyFan.Text = "PLAY A MATCH!"
	local miniCounts: { [string]: TextLabel } = {}
	for i, rarity in Catalog.CardRarities do
		local mini = pane(
			collectionSummary.visual,
			rarity.id,
			UDim2.new((i - 1) / 4, 4, 0.35, 0),
			UDim2.new(0.25, -8, 0.58, 0),
			rgb(15, 24, 42)
		)
		miniCounts[rarity.id] = label(mini, "Count", UDim2.fromScale(0.02, 0.07), UDim2.fromScale(0.96, 0.54), 22)
		local tierName = label(
			mini,
			"Rarity",
			UDim2.fromScale(0.02, 0.64),
			UDim2.fromScale(0.96, 0.33),
			14,
			CardView.GetRarityColor(rarity.id)
		)
		tierName.Text = rarity.name
	end

	local builds: { BuildRow } = {}
	for rank, rankColor in RANK_COLORS do
		local row = pane(
			pages["BEST 3"],
			"Rank" .. rank,
			UDim2.new(0, 4, (rank - 1) / 3, 0),
			UDim2.new(1, -8, 1 / 3, -8),
			PANEL,
			rankColor
		)
		icon(row, "medal" .. rank, UDim2.fromScale(0.015, 0.14), UDim2.fromScale(0.09, 0.66))
		local avg = label(row, "Average", UDim2.fromScale(0.112, 0.18), UDim2.fromScale(0.11, 0.40), 38, GOLD)
		local avgHeading = label(row, "AverageLabel", UDim2.fromScale(0.112, 0.62), UDim2.fromScale(0.11, 0.20), 19)
		avgHeading.Text = "AVG"
		local fields = pane(row, "Build", UDim2.fromScale(0.235, 0.05), UDim2.fromScale(0.755, 0.9))
		local empty = label(row, "Empty", UDim2.fromScale(0.245, 0.1), UDim2.fromScale(0.71, 0.8), 24, MUTED)
		empty.Text = "Win more matches to fill your Best 3!"
		local cards: { CardSlot } = {}
		for i, category in Categories do
			local cell = pane(fields, category.id, UDim2.new((i - 1) / 5, 3, 0, 0), UDim2.new(0.2, -6, 1, 0))
			local portrait = pane(cell, "Portrait", UDim2.new(), UDim2.fromScale(1, 0.72), rgb(20, 34, 55))
			portrait.ClipsDescendants = true
			local strip = Kit.frame(cell, "ScoreStrip", UDim2.new(), UDim2.fromScale(1, 0.23))
			strip.BackgroundColor3, strip.BackgroundTransparency = NAVY, 0.12
			strip.ZIndex = 2
			local value = label(strip, "Revealed", UDim2.new(), UDim2.fromScale(1, 1), 17)
			local name = label(cell, "Name", UDim2.fromScale(0.02, 0.73), UDim2.fromScale(0.96, 0.27), 17)
			name.TextWrapped = true
			table.insert(cards, { portrait = { host = portrait }, name = name, value = value })
		end
		table.insert(builds, { avg = avg, fields = fields, empty = empty, cards = cards })
	end

	local progress: { [string]: { fill: Frame, percent: TextLabel, count: TextLabel } } = {}
	local function collectionRow(id: string, name: string, index: number, color: Color3)
		local row = pane(
			pages.COLLECTION,
			id,
			UDim2.new(0, 4, index / 5, 0),
			UDim2.new(1, -8, 0.2, -8),
			PANEL,
			if index == 0 then GOLD else NAVY
		)
		local headingX = if index == 0 then 0.12 else 0.045
		if index == 0 then
			icon(row, "cards", UDim2.fromScale(0.025, 0.11), UDim2.fromScale(0.08, 0.78))
		end
		label(row, "Rarity", UDim2.fromScale(headingX, 0.1), UDim2.fromScale(0.29 - headingX, 0.8), 28, color, true).Text =
			name
		local fill, percent = bar(row, UDim2.fromScale(0.31, 0.23), UDim2.fromScale(0.47, 0.54))
		fill.BackgroundColor3 = color
		local count = label(row, "Count", UDim2.fromScale(0.80, 0.10), UDim2.fromScale(0.185, 0.8), 28, GOLD)
		progress[id] = { fill = fill, percent = percent, count = count }
	end
	collectionRow("ALL", "TOTAL", 0, GOLD)
	for i, rarity in Catalog.CardRarities do
		collectionRow(rarity.id, rarity.name, i, CardView.GetRarityColor(rarity.id))
	end

	local state: State = {}
	local open = false
	local page: Page = "PROFILE"
	local openVersion = 0
	local thumbnailRequested = false
	local motion: { Tween } = {}
	local openMotion: Tween? = nil
	local countMotion: Tween? = nil
	local countDriver = Instance.new("NumberValue")
	countDriver.Value = 1
	countDriver.Parent = root
	local allButtons = { close, back, bestSummary, collectionSummary }
	local headerTouch = 58

	local function fitToScreen()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local compact = size.X < 1000 or UserInputService.TouchEnabled
		local scale = math.min(size.X * (if compact then 0.95 else 0.75) / WIDTH, 1.55)
		local height = math.min(size.Y * 0.92 / scale, 620)
		local minTouch = math.ceil(44 / scale)
		headerTouch = math.max(58, minTouch)
		local headerHeight = headerTouch + 14
		local bodyHeight = height - headerHeight - PAD * 2 - 8
		fit.Scale, holder.Size = scale, UDim2.fromOffset(WIDTH, height)
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		body.Position, body.Size = UDim2.fromOffset(0, headerHeight + 6), UDim2.new(1, 0, 1, -headerHeight - 6)
		for _, button in { back, close } do
			button.hitbox.Size = UDim2.fromOffset(headerTouch, headerTouch)
		end
		heading.Position = UDim2.fromOffset(if page == "PROFILE" then 18 else 20 + headerTouch, 4)
		heading.Size = UDim2.new(1, -(2 * headerTouch + 40), 1, -8)
		local portraitSize = math.min(LEFT * 0.79, math.max(1, bodyHeight) * 0.44)
		avatarPlate.Size = UDim2.fromOffset(portraitSize, portraitSize)
		local summaryHeight = math.max(minTouch, bodyHeight * 0.33)
		statArea.Size = UDim2.new(1, 0, 1, -summaryHeight - 8)
		summaryArea.Position, summaryArea.Size = UDim2.new(0, 0, 1, -summaryHeight), UDim2.new(1, 0, 0, summaryHeight)
	end

	function showPage(destination: Page)
		page = destination
		for name, content in pages do
			content.Visible = name == destination
		end
		heading.Text = destination
		back.hitbox.Visible = destination ~= "PROFILE"
		fitToScreen()
	end

	local function renderBig()
		local data = state.profile
		if not data then
			for _, value in bigValues do
				value.Text = "—"
			end
			return
		end
		local factor = countDriver.Value
		bigValues[1].Text = tostring(math.round(data.wins * factor))
		bigValues[2].Text = if data.winRate then string.format("%d%%", math.round(data.winRate * factor)) else "—"
		bigValues[3].Text = tostring(math.round(data.bestStreak * factor))
	end

	local currentTitle: Catalog.Title? = nil
	local titleGradient: UIGradient? = nil
	local function render()
		local data = state.profile
		local equipped = Catalog.GetTitle(if data then data.title else "rookie")
		if equipped ~= currentTitle then
			currentTitle = equipped
			if titleGradient then
				titleGradient:Destroy()
				titleGradient = nil
			end
			title.Text = if equipped then equipped.name else "Rookie"
			title.TextColor3 = if equipped and equipped.color then equipped.color else WHITE
			local colors = if equipped then equipped.gradient else nil
			if colors then
				titleGradient = Kit.gradient(title, colors[1], colors[#colors])
				if #colors == 3 then
					titleGradient.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, colors[1]),
						ColorSequenceKeypoint.new(0.5, colors[2]),
						ColorSequenceKeypoint.new(1, colors[3]),
					})
				end
			end
		end
		local wins = if data then data.wins else 0
		local owned = 0
		local nextWins: number? = nil
		local nextName = ""
		for _, entry in Catalog.Titles do
			if data and Catalog.OwnsTitle(data, entry) then
				owned += 1
			end
			if not nextWins and entry.wins and entry.wins > wins then
				nextWins, nextName = entry.wins, entry.name
			end
		end
		nextTitle.Text = if not data then "…" elseif nextWins then "NEXT: " .. string.upper(nextName) else "MAX TITLE!"
		nextTitle.TextColor3 = if data and not nextWins then GOLD else WHITE
		titleFill.Size = UDim2.fromScale(if data then (if nextWins then wins / nextWins else 1) else 0, 1)
		titleProgress.Text = if not data
			then "—"
			elseif nextWins then string.format("%d/%d WINS", wins, nextWins)
			else string.format("%d WINS", wins)
		since.Text = if data
				and data.firstSeen
				and data.firstSeen > 0
			then "PLAYING SINCE " .. string.upper(os.date("!%b %Y", data.firstSeen) :: string)
			else "PLAYING SINCE —"
		renderBig()
		local values = if data
			then {
				tostring(data.matches),
				tostring(data.streak),
				data.buildGrade or "—",
				tostring(data.floor),
				tostring(data.questsClaimed or 0),
				string.format("%d/%d", owned, #Catalog.Titles),
			}
			else {}
		for i, stat in smallValues do
			stat.Text = values[i] or "—"
		end
		local catalog = PublicCards.Read()
		local counts = PublicCards.Counts(if data and data.cards then data.cards else {})
		for id, row in progress do
			local count = counts[id]
			local fraction = if count.total > 0 then count.collected / count.total else 0
			local caption = if catalog and data then string.format("%d/%d", count.collected, count.total) else "…"
			row.fill.Size = UDim2.fromScale(fraction, 1)
			row.percent.Text = if catalog and data then string.format("%d%%", math.round(fraction * 100)) else "—"
			row.count.Text = caption
			if id == "ALL" then
				collectionTotal.Text = caption
			else
				miniCounts[id].Text = caption
			end
		end

		local bestBuilds: { Build } = if data and data.bestBuilds then data.bestBuilds else {}
		local best = bestBuilds[1]
		emptyFan.Visible, fan.Visible = best == nil, best ~= nil
		bestAverage.Text = if best then string.format("AVG %.1f", best.avg) else ""
		for i, slot in fanSlots do
			setPortrait(slot, if best then best.cards[i].id else nil, catalog)
		end
		for rank, row in builds do
			local build = bestBuilds[rank]
			row.empty.Visible, row.fields.Visible = build == nil, build ~= nil
			row.avg.Text = if build then string.format("%.1f", build.avg) else "—"
			for i, slot in row.cards do
				local card = if build then build.cards[i] else nil
				local publicCard = if card and catalog then catalog.byId[card.id] else nil
				setPortrait(slot.portrait, if card then card.id else nil, catalog)
				slot.name.Text = if publicCard then publicCard.name else ""
				slot.value.Text = if card then string.format("%s %d", Categories[i].short, card.value) else ""
			end
		end
	end

	local function stopMotion()
		if openMotion then
			openMotion:Cancel()
			openMotion = nil
		end
		if countMotion then
			countMotion:Cancel()
			countMotion = nil
		end
		for _, animation in motion do
			animation:Cancel()
		end
		table.clear(motion)
		for _, button in allButtons do
			button.Rest()
		end
		pop.Scale, countDriver.Value, burst.Rotation = 1, 1, 0
	end

	local view = {} :: View
	function view.Open(update: State)
		state = update
		if open then
			render()
			return
		end
		open = true
		openVersion += 1
		local version = openVersion
		root.Visible = true
		showPage("PROFILE")
		stopMotion()
		if not Kit.reduced() then
			pop.Scale, countDriver.Value = 0.6, 0
			openMotion = Kit.tween(pop, 0.23, { Scale = 1 }, Enum.EasingStyle.Back)
			countMotion = Kit.tween(countDriver, 0.4, { Value = 1 })
			Kit.spin(burst, motion)
		end
		render()
		if not PublicCards.Read() then
			task.spawn(function()
				local deadline = os.clock() + 15
				while open and version == openVersion and os.clock() < deadline do
					if PublicCards.Read() then
						render()
						break
					end
					task.wait(0.15)
				end
			end)
		end
		if not thumbnailRequested then
			thumbnailRequested = true
			task.spawn(function()
				for _ = 1, 3 do
					local ok, url, ready = pcall(
						Players.GetUserThumbnailAsync,
						Players,
						player.UserId,
						Enum.ThumbnailType.AvatarBust,
						Enum.ThumbnailSize.Size420x420
					)
					if ok and ready and url ~= "" then
						avatar.Image = url
						return
					end
					task.wait(1)
				end
				thumbnailRequested = false
			end)
		end
	end
	function view.Update(update: State)
		state = update
		if open then
			render()
		end
	end
	function view.Close()
		if open then
			open = false
			root.Visible = false
			stopMotion()
		end
	end
	function view.IsOpen(): boolean
		return open
	end

	countDriver.Changed:Connect(renderBig)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToScreen)
	player:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(function()
		if open then
			if Kit.reduced() then
				stopMotion()
			elseif #motion == 0 then
				Kit.spin(burst, motion)
			end
			render()
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if open and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
			if page == "PROFILE" then
				callbacks.onClose()
			else
				showPage("PROFILE")
			end
		end
	end)

	return view
end

return ProfileView
