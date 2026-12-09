--!strict
-- The rewards popup opened by the left FREE tile and the top-bar Daily Rewards pill.
-- Three tabs, each with its own header and page:
--   DAILY    — the 7-day streak track (LobbyCatalog.DailyPrize: cash, and a chair skin on
--              the chair day), a countdown to the next UTC day and CLAIM.
--   GROUP    — LIKE + JOIN = $250: the server pays group members once (Config.GroupId;
--              "Coming soon" while it is 0). Roblox can't tell a game who liked it, so
--              LIKE is a hint only.
--   PLAYTIME — six tiers unlocked by today's (UTC) playtime (Settings.playtimeTiers),
--              each claimed separately.
-- Robux buttons (Skip Day, Claim All, Skip All) only show with Config.RewardProductsEnabled.
-- Every reward is decided by the server; claim feedback plays once its update confirms.
--
-- Motion, measured on the reference clip (free_vid.mp4):
--   open          6.2 s: full size within ~0.1 s → 0.85 → 1 (Back) + fade in, 0.1 s.
--   tab switch    9.1–9.3 s and 13.7–14.2 s: the page vanishes, the popup re-pops small
--                 → full and fades 50 % → opaque over ~0.2 s; the tab row stays put.
--   close         4.9 s: gone on the next frame → hidden at once.
--   buttons       17.0 s, 24.4 s: hover grows ~8 % and tilts ~-4° in ~0.08 s, stays
--                 tilted while hovered; press squash 0.92 → back.
--   tabs          hover grows ~6 %, no tilt.
--   tier cards    19.5–22.0 s: the hovered card grows ~6 % and lifts; the rest stay put.
--   ray bursts    slow spin, ~9 s a turn.
-- Reduced effects (ReduceArenaEffects) turns all of it off.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Config = require(ReplicatedStorage.Shared.Config)
local Tools = require(ReplicatedStorage.Shared.MatchTools)
local MenuTile = require(script.Parent.MenuTile)
local OfferSlot = require(script.Parent.OfferSlot)
local RewardArt = require(script.Parent.RewardArt)
local Style = require(script.Parent.Style)

local C = Style.Colors
local NAVY = C.navy
local WHITE = Color3.new(1, 1, 1)
local LIME = Color3.fromRGB(170, 255, 60)
local me = Players.LocalPlayer

local DESIGN = Vector2.new(860, 440) -- popup before scaling (header + body)
local HEADER = 84
local BODY_H = DESIGN.Y - HEADER
local TAB = Vector2.new(210, 60)
local TAB_GAP = 18
local TABS_BELOW = 12
local TOTAL_H = DESIGN.Y + TABS_BELOW + TAB.Y
local DAYS = 7

export type Tab = "daily" | "group" | "playtime"
export type Callbacks = {
	onClaim: (action: string, argument: any?) -> (), -- "Daily" / "Group" / "Playtime", tier
	onTab: (tab: Tab) -> (),
	onClose: () -> (),
	onBuy: (product: string) -> (), -- "SkipDay" / "ClaimAll" / "SkipPlaytime"
	onJoinGroup: () -> (),
	onNotice: (text: string) -> (),
}
export type View = {
	root: Frame,
	Open: (tab: Tab, state: { [string]: any }) -> (),
	Close: () -> (),
	Update: (state: { [string]: any }) -> (),
	IsOpen: () -> boolean,
	Tab: () -> Tab,
	PulseJoin: () -> (),
}

local DailyRewardsView = {}

-- Shared reading of the player's reward state -----------------------------------------

-- Seconds played today (UTC), ticking on from the last server snapshot.
local function playedToday(state: { [string]: any }): number
	local p = state.profile
	if not p then
		return 0
	end
	local now = os.time()
	local today = Catalog.UtcDay(now)
	local since = math.max(0, now - (state.receivedAt or now))
	if p.playtimeDay == today then
		return (p.playtimeToday or 0) + since
	end
	return math.min(since, now - today * 86400) -- a new day began since the snapshot
end

local function tierClaimed(state: { [string]: any }, index: number): boolean
	local p = state.profile
	return p ~= nil
		and p.playtimeDay == Catalog.UtcDay()
		and type(p.playtimeClaims) == "table"
		and p.playtimeClaims[tostring(index)] == true
end

-- What can be claimed right now: daily (bool), group (bool), playtime tiers (count).
function DailyRewardsView.Claimable(state: { [string]: any }): (boolean, boolean, number)
	local p = state.profile
	if not p then
		return false, false, 0
	end
	local daily = p.lastDaily ~= Catalog.UtcDay()
	local group = Config.GroupId > 0 and not p.groupClaimed
	local played, ready = playedToday(state), 0
	for i, tier in Catalog.Settings.playtimeTiers do
		if played >= tier.minutes * 60 and not tierClaimed(state, i) then
			ready += 1
		end
	end
	return daily, group, ready
end

local function productsShown(): boolean
	return Config.RewardProductsEnabled
end

-- Small helpers ----------------------------------------------------------------------

local function reduced(): boolean
	return me:GetAttribute("ReduceArenaEffects") == true
end

local function tween(
	item: Instance,
	seconds: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local t = TweenService:Create(
		item,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or NAVY
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function gradient(parent: Instance, a: Color3, b: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(a, b)
	g.Rotation = rotation or 90
	g.Parent = parent
	return g
end

local function frame(parent: Instance, name: string, position: UDim2, size: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = WHITE
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function text(parent: Instance, name: string, maxSize: number, color: Color3, outline: number?): TextLabel
	local label = Style.Text(parent, name, maxSize, color)
	label.ZIndex = 3
	local s = label:FindFirstChildOfClass("UIStroke")
	if s and outline then
		s.Thickness = outline
	end
	return label
end

local function clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h, m, s = seconds // 3600, (seconds // 60) % 60, seconds % 60
	return if h > 0 then string.format("%d:%02d:%02d", h, m, s) else string.format("%d:%02d", m, s)
end

local function hms(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d:%02d", seconds // 3600, (seconds // 60) % 60, seconds % 60)
end

local function untilMidnight(): number
	return 86400 - os.time() % 86400
end

local function money(n: number): string
	if n >= 1000 then
		return "$" .. (string.format("%.1fK", n / 1000):gsub("%.0K", "K"))
	end
	return "$" .. n
end

local function spin(image: GuiObject, list: { Tween })
	if reduced() then
		image.Rotation = 0
		return
	end
	image.Rotation = 0
	local t = TweenService:Create(
		image,
		TweenInfo.new(9, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
		{ Rotation = 360 }
	)
	t:Play()
	table.insert(list, t)
end

type Chunky = {
	hitbox: TextButton,
	visual: Frame,
	label: TextLabel,
	SetEnabled: (boolean) -> (),
	SetColors: ({ Color3 }) -> (),
	SetText: (string) -> (),
	outline: UIStroke,
	Rest: () -> (),
}

-- A chunky button: the hitbox never moves; its art grows (and tilts) on hover, stays
-- tilted while hovered, and squashes on press.
local function chunky(
	parent: Instance,
	name: string,
	label: string,
	colors: { Color3 },
	maxText: number,
	hover: { scale: number, tilt: number },
	onActivate: () -> ()
): Chunky
	local hitbox = Instance.new("TextButton")
	hitbox.Name = name
	hitbox.Text = ""
	hitbox.AutoButtonColor = false
	hitbox.BackgroundTransparency = 1
	hitbox.Parent = parent
	local visual = frame(hitbox, "Visual", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	corner(visual, 8)
	local outline = stroke(visual, 4)
	local fill = gradient(visual, colors[1], colors[2])
	local gloss = frame(visual, "Gloss", UDim2.fromOffset(5, 4), UDim2.new(1, -10, 0.38, 0))
	gloss.BackgroundTransparency = 0.75
	corner(gloss, 5)
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	local caption = text(visual, "Label", maxText, WHITE)
	caption.AnchorPoint = Vector2.new(0.5, 0.5)
	caption.Position = UDim2.fromScale(0.5, 0.52)
	caption.Size = UDim2.new(1, -14, 1, -12)
	caption.Text = label

	local enabled, hovering, base = true, false, colors
	local rotate: Tween?, grow: Tween?
	local function to(s: number, r: number, seconds: number)
		if rotate then
			rotate:Cancel()
		end
		if grow then
			grow:Cancel()
		end
		if reduced() then
			visual.Rotation, scale.Scale = 0, 1
			return
		end
		rotate = tween(visual, seconds, { Rotation = r })
		grow = tween(scale, seconds, { Scale = s })
	end
	hitbox.MouseEnter:Connect(function()
		hovering = true
		if enabled then
			to(hover.scale, hover.tilt, 0.08)
		end
	end)
	hitbox.MouseLeave:Connect(function()
		hovering = false
		to(1, 0, 0.08)
	end)
	hitbox.Activated:Connect(function(input: InputObject)
		if not enabled then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			hovering = false
		end
		if not reduced() then
			if grow then
				grow:Cancel()
			end
			scale.Scale = 0.92
			grow = tween(scale, 0.14, { Scale = if hovering then hover.scale else 1 })
			if not hovering then
				to(1, 0, 0.1)
			end
		end
		onActivate()
	end)
	local item = {} :: Chunky
	item.hitbox, item.visual, item.label, item.outline = hitbox, visual, caption, outline
	function item.Rest()
		hovering = false
		if rotate then
			rotate:Cancel()
		end
		if grow then
			grow:Cancel()
		end
		visual.Rotation, scale.Scale = 0, 1
	end
	function item.SetColors(newColors: { Color3 })
		base = newColors
		if enabled then
			fill.Color = ColorSequence.new(newColors[1], newColors[2])
		end
	end
	function item.SetEnabled(on: boolean)
		enabled = on
		hitbox.Interactable = on
		fill.Color = if on then ColorSequence.new(base[1], base[2]) else ColorSequence.new(C.grey, C.greyDark)
		if not on then
			to(1, 0, 0.08)
		end
	end
	function item.SetText(value: string)
		caption.Text = value
	end
	return item
end

local GREEN = { Color3.fromRGB(150, 250, 90), Color3.fromRGB(60, 180, 40) }
local BLUE = { Color3.fromRGB(80, 160, 255), Color3.fromRGB(30, 95, 230) }
local YELLOW = { Color3.fromRGB(255, 232, 90), Color3.fromRGB(242, 170, 20) }
local RED = { Color3.fromRGB(255, 90, 100), C.redDark }
local TAB_ON = { Color3.fromRGB(150, 245, 110), Color3.fromRGB(50, 180, 60) }
local TAB_OFF = { Color3.fromRGB(46, 130, 60), Color3.fromRGB(20, 84, 36) }
local BUTTON_HOVER = { scale = 1.08, tilt = -4 }

-- A Robux price badge on a button's top-right corner.
local function priceBadge(button: Chunky, robux: number)
	local badge = frame(button.hitbox, "Price", UDim2.new(1, -8, 0, -14), UDim2.fromOffset(70, 30))
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.BackgroundColor3 = Color3.fromRGB(30, 190, 90)
	badge.ZIndex = 4
	corner(badge, 15)
	stroke(badge, 3)
	local t = text(badge, "Robux", 22, WHITE)
	t.Size = UDim2.fromScale(1, 1)
	t.Text = "R$" .. robux
	t.ZIndex = 5
end

-- Header colours and copy per tab.
local HEADERS: { [Tab]: { colors: { Color3 }, title: string, icon: string } } = {
	daily = {
		colors = { Color3.fromRGB(255, 170, 40), Color3.fromRGB(236, 60, 40) },
		title = "DAILY REWARDS",
		icon = "calendar",
	},
	group = {
		colors = { Color3.fromRGB(255, 222, 96), Color3.fromRGB(240, 170, 30) },
		title = "GROUP REWARD",
		icon = "group",
	},
	playtime = {
		colors = { Color3.fromRGB(80, 170, 255), Color3.fromRGB(30, 90, 230) },
		title = "PLAYTIME REWARDS",
		icon = "clock",
	},
}

type DayCard = {
	frame: Frame,
	label: TextLabel,
	caption: TextLabel,
	holder: Frame,
	burst: ImageLabel,
	stamp: TextLabel,
	outline: UIStroke,
	day: number,
}
type TierCard = {
	hitbox: TextButton,
	visual: Frame,
	fill: UIGradient,
	outline: UIStroke,
	art: Frame,
	lock: ImageLabel,
	bar: Frame,
	barFill: Frame,
	barText: TextLabel,
	claim: Chunky,
	shade: Frame,
	bob: UIScale,
	node: Frame,
	nodeMark: TextLabel,
}

function DailyRewardsView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "DailyRewards"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.ZIndex = 20
	root.Parent = parent

	-- Holder: popup + tabs, scaled to fit the screen.
	local holder = frame(root, "Holder", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(DESIGN.X, TOTAL_H))
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	local fit = Instance.new("UIScale")
	fit.Parent = holder

	-- The popup pops and fades as one piece (CanvasGroup), the tab row stays put.
	local popup = Instance.new("CanvasGroup")
	popup.Name = "Panel"
	popup.Size = UDim2.fromOffset(DESIGN.X, DESIGN.Y)
	popup.BackgroundTransparency = 1
	popup.Parent = holder
	local pop = Instance.new("UIScale")
	pop.Parent = popup

	-- Header
	local header = frame(popup, "Header", UDim2.fromOffset(3, 3), UDim2.new(1, -6, 0, HEADER))
	corner(header, 10)
	stroke(header, 5)
	local headerFill = gradient(header, HEADERS.daily.colors[1], HEADERS.daily.colors[2], 0)
	local tiles = frame(header, "Tiles", UDim2.fromOffset(6, 6), UDim2.new(1, -12, 1, -12))
	tiles.BackgroundTransparency = 1
	tiles.ClipsDescendants = true
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(20, 20)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.Parent = tiles
	for _ = 1, 33 * 3 do
		local tile = frame(tiles, "Tile", UDim2.new(), UDim2.new())
		tile.BackgroundTransparency = 0.88
		corner(tile, 4)
	end
	local headerIcon = Instance.new("Frame")
	headerIcon.Name = "Icon"
	headerIcon.BackgroundTransparency = 1
	headerIcon.Position = UDim2.fromOffset(12, 9)
	headerIcon.Size = UDim2.fromOffset(66, 66)
	headerIcon.ZIndex = 2
	headerIcon.Parent = header
	local title = text(header, "Title", 50, WHITE, 5)
	title.Position = UDim2.fromOffset(84, 4)
	title.Size = UDim2.new(0.62, -84, 0, 52)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local subtitle = text(header, "Subtitle", 22, WHITE, 2)
	subtitle.Position = UDim2.fromOffset(86, 54)
	subtitle.Size = UDim2.new(0.6, -86, 0, 24)
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	local close = chunky(header, "Close", "X", RED, 42, BUTTON_HOVER, callbacks.onClose)
	close.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	close.hitbox.Position = UDim2.new(1, -12, 0.5, 0)
	close.hitbox.Size = UDim2.fromOffset(64, 60)
	close.hitbox.ZIndex = 3
	-- DAILY extras: a tilted "turn on alerts" label and the bell (notification opt-in).
	local alertLabel = text(header, "Alerts", 26, WHITE, 3)
	alertLabel.AnchorPoint = Vector2.new(1, 0.5)
	alertLabel.Position = UDim2.new(1, -150, 0.42, 0)
	alertLabel.Size = UDim2.fromOffset(210, 34)
	alertLabel.Rotation = -8
	alertLabel.Text = "TURN ON ALERTS!"
	alertLabel.Visible = false
	local bell = chunky(header, "Bell", "", YELLOW, 10, BUTTON_HOVER, function()
		task.spawn(function()
			local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
			local ok, can = pcall(ExperienceNotificationService.CanPromptOptInAsync, ExperienceNotificationService)
			if ok and can then
				pcall(ExperienceNotificationService.PromptOptIn, ExperienceNotificationService)
			else
				callbacks.onNotice("Alerts are unavailable right now.")
			end
		end)
	end)
	bell.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	bell.hitbox.Position = UDim2.new(1, -86, 0.5, 0)
	bell.hitbox.Size = UDim2.fromOffset(58, 58)
	bell.hitbox.ZIndex = 3
	bell.hitbox.Visible = false
	local bellArt = RewardArt.Image(bell.visual, "bell")
	bellArt.AnchorPoint = Vector2.new(0.5, 0.5)
	bellArt.Position = UDim2.fromScale(0.5, 0.5)
	bellArt.Size = UDim2.fromScale(0.86, 0.86)
	bellArt.ZIndex = 3
	local canAlert = false
	task.spawn(function()
		local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
		local ok, can = pcall(ExperienceNotificationService.CanPromptOptInAsync, ExperienceNotificationService)
		canAlert = ok and can == true
		pcall(function()
			ExperienceNotificationService.OptInPromptClosed:Connect(function()
				local again, still =
					pcall(ExperienceNotificationService.CanPromptOptInAsync, ExperienceNotificationService)
				canAlert = again and still == true
				alertLabel.Visible = canAlert and alertLabel.Visible
				bell.hitbox.Visible = canAlert and bell.hitbox.Visible
			end)
		end)
	end)

	-- Body
	local body = frame(popup, "Body", UDim2.fromOffset(3, HEADER), UDim2.new(1, -6, 0, BODY_H - 3))
	corner(body, 10)
	stroke(body, 5)
	local bodyFill = gradient(body, WHITE, WHITE)
	body.ZIndex = 0

	local spins: { Tween } = {}
	local effects: { Tween } = {}
	local function stopAll(list: { Tween })
		for _, t in list do
			t:Cancel()
		end
		table.clear(list)
	end

	local lastState: { [string]: any } = {}
	local tab: Tab = "playtime"
	local open = false

	-- =============================================================== DAILY page
	local daily = frame(body, "Daily", UDim2.new(), UDim2.fromScale(1, 1))
	daily.BackgroundTransparency = 1
	local track = Instance.new("ScrollingFrame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(16, 8)
	track.Size = UDim2.new(1, -32, 0, 250)
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.ScrollingDirection = Enum.ScrollingDirection.X
	track.HorizontalScrollBarInset = Enum.ScrollBarInset.Always
	track.ScrollBarThickness = 8
	track.ScrollBarImageColor3 = Color3.fromRGB(210, 216, 235)
	track.ElasticBehavior = Enum.ElasticBehavior.Never -- stops dead, as in the reference
	track.CanvasSize = UDim2.fromOffset(DAYS * 168 - 18 + 8, 0)
	track.Parent = daily
	local dayCards: { DayCard } = {}
	for i = 1, DAYS do
		local card = frame(track, "Day" .. i, UDim2.fromOffset(4 + (i - 1) * 168, 30), UDim2.fromOffset(150, 196))
		card.BackgroundColor3 = Color3.fromRGB(14, 18, 34)
		card.BackgroundTransparency = 0.35
		corner(card, 8)
		local outline = stroke(card, 4)
		local burst = OfferSlot.Image(card, "glow")
		burst.AnchorPoint = Vector2.new(0.5, 0.5)
		burst.Position = UDim2.fromScale(0.5, 0.47)
		burst.Size = UDim2.fromOffset(190, 190)
		burst.ImageColor3 = Color3.fromRGB(90, 240, 220) -- teal ray burst for the chair day
		burst.Visible = false
		local artHolder = frame(card, "Art", UDim2.fromScale(0.5, 0.47), UDim2.fromOffset(122, 122))
		artHolder.AnchorPoint = Vector2.new(0.5, 0.5)
		artHolder.BackgroundTransparency = 1
		artHolder.ZIndex = 2
		local label = text(card, "DayLabel", 40, WHITE, 4)
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0)
		label.Size = UDim2.new(1, 8, 0, 44)
		label.ZIndex = 4
		local caption = text(card, "Caption", 36, LIME, 4)
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.new(0.5, 0, 1, -2)
		caption.Size = UDim2.new(1, 0, 0, 40)
		caption.ZIndex = 4
		local stamp = text(card, "Stamp", 32, C.green, 4)
		stamp.AnchorPoint = Vector2.new(0.5, 0.5)
		stamp.Position = UDim2.fromScale(0.5, 0.45)
		stamp.Size = UDim2.new(1, 0, 0, 40)
		stamp.Rotation = -12
		stamp.Text = "CLAIMED"
		stamp.ZIndex = 5
		stamp.Visible = false
		dayCards[i] = {
			frame = card,
			label = label,
			caption = caption,
			holder = artHolder,
			burst = burst,
			stamp = stamp,
			outline = outline,
			day = 0,
		}
	end
	local dailyRow = frame(daily, "Row", UDim2.new(0.5, 0, 0, 274), UDim2.fromOffset(780, 64))
	dailyRow.AnchorPoint = Vector2.new(0.5, 0)
	dailyRow.BackgroundTransparency = 1
	local countdown = frame(dailyRow, "Countdown", UDim2.fromScale(0.5, 0), UDim2.fromOffset(280, 64))
	countdown.AnchorPoint = Vector2.new(0.5, 0)
	countdown.BackgroundColor3 = Color3.fromRGB(120, 126, 146)
	corner(countdown, 10)
	stroke(countdown, 4)
	gradient(countdown, Color3.fromRGB(170, 176, 196), Color3.fromRGB(100, 106, 126))
	local countdownText = text(countdown, "Time", 40, WHITE, 3)
	countdownText.Size = UDim2.new(1, -12, 1, -10)
	countdownText.Position = UDim2.fromOffset(6, 5)
	local dailyClaim = chunky(dailyRow, "Claim", "CLAIM", GREEN, 44, BUTTON_HOVER, function()
		callbacks.onClaim("Daily")
	end)
	dailyClaim.hitbox.AnchorPoint = Vector2.new(0.5, 0)
	dailyClaim.hitbox.Position = UDim2.fromScale(0.5, 0)
	dailyClaim.hitbox.Size = UDim2.fromOffset(280, 64)
	local skipDay = chunky(dailyRow, "SkipDay", "SKIP DAY", BLUE, 30, BUTTON_HOVER, function()
		callbacks.onBuy("SkipDay")
	end)
	skipDay.hitbox.Position = UDim2.fromOffset(0, 4)
	skipDay.hitbox.Size = UDim2.fromOffset(220, 56)
	priceBadge(skipDay, Tools.RewardPrices.SkipDay)
	local claimAll = chunky(dailyRow, "ClaimAll", "CLAIM ALL!", YELLOW, 30, BUTTON_HOVER, function()
		callbacks.onBuy("ClaimAll")
	end)
	claimAll.hitbox.AnchorPoint = Vector2.new(1, 0)
	claimAll.hitbox.Position = UDim2.new(1, 0, 0, 4)
	claimAll.hitbox.Size = UDim2.fromOffset(220, 56)
	priceBadge(claimAll, Tools.RewardPrices.ClaimAll)

	-- =============================================================== GROUP page
	local group = frame(body, "Group", UDim2.new(), UDim2.fromScale(1, 1))
	group.BackgroundTransparency = 1
	group.ClipsDescendants = true
	local groupBurst = OfferSlot.Image(group, "glow")
	groupBurst.AnchorPoint = Vector2.new(0.5, 0.5)
	groupBurst.Position = UDim2.fromOffset(660, 150)
	groupBurst.Size = UDim2.fromOffset(420, 420)
	groupBurst.ImageColor3 = WHITE
	groupBurst.ImageTransparency = 0.25
	local groupLine = text(group, "Line", 40, WHITE, 4)
	groupLine.Position = UDim2.fromOffset(20, 12)
	groupLine.Size = UDim2.new(1, -40, 0, 46)
	groupLine.Text = "Like the game + join our group!"
	groupLine.ZIndex = 3
	local function groupCard(name: string, x: number, art: string, caption: string, onActivate: () -> ()): Chunky
		local card = chunky(
			group,
			name,
			"",
			{ Color3.fromRGB(34, 60, 140), Color3.fromRGB(18, 36, 96) },
			10,
			{ scale = 1.06, tilt = 0 },
			onActivate
		)
		card.hitbox.Position = UDim2.fromOffset(x, 70)
		card.hitbox.Size = UDim2.fromOffset(176, 180)
		local image = RewardArt.Image(card.visual, art)
		image.AnchorPoint = Vector2.new(0.5, 0)
		image.Position = UDim2.new(0.5, 0, 0, 8)
		image.Size = UDim2.fromOffset(124, 124)
		image.ZIndex = 3
		local label = text(card.visual, "Caption", 32, WHITE, 3)
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -6)
		label.Size = UDim2.new(1, -12, 0, 38)
		label.Text = caption
		return card
	end
	local likeCard = groupCard("Like", 40, "like", "👍 LIKE", function()
		callbacks.onNotice("Tap 👍 on the game's Roblox page!")
	end)
	local joinCard = groupCard("Join", 280, "join", "JOIN", function()
		if Config.GroupId <= 0 then
			callbacks.onNotice("Our group is coming soon!")
		else
			callbacks.onJoinGroup()
		end
	end)
	local joinPulse = Instance.new("UIScale")
	joinPulse.Parent = joinCard.hitbox
	for _, sign in { { "+", 228 }, { "=", 468 } } do
		local symbol = text(group, "Sign", 60, WHITE, 4)
		symbol.Position = UDim2.fromOffset(sign[2] :: number, 130)
		symbol.Size = UDim2.fromOffset(48, 60)
		symbol.Text = sign[1] :: string
	end
	local reward = RewardArt.Image(group, "chestcash")
	reward.AnchorPoint = Vector2.new(0.5, 0.5)
	reward.Position = UDim2.fromOffset(660, 150)
	reward.Size = UDim2.fromOffset(250, 250)
	reward.ZIndex = 2
	local rewardText = text(group, "Reward", 54, LIME, 4)
	rewardText.AnchorPoint = Vector2.new(0.5, 0)
	rewardText.Position = UDim2.fromOffset(660, 236)
	rewardText.Size = UDim2.fromOffset(220, 56)
	rewardText.Text = money(Catalog.Settings.groupCash)
	local groupClaim = chunky(group, "Claim", "CLAIM!", GREEN, 44, BUTTON_HOVER, function()
		callbacks.onClaim("Group")
	end)
	groupClaim.hitbox.AnchorPoint = Vector2.new(0.5, 0)
	groupClaim.hitbox.Position = UDim2.new(0.5, 0, 0, 278)
	groupClaim.hitbox.Size = UDim2.fromOffset(300, 62)

	-- =============================================================== PLAYTIME page
	local playtime = frame(body, "Playtime", UDim2.new(), UDim2.fromScale(1, 1))
	playtime.BackgroundTransparency = 1
	local tiers = Catalog.Settings.playtimeTiers
	local CARD_W, CARD_GAP, CARDS_X = 128, 11, 18
	local progress = frame(
		playtime,
		"Progress",
		UDim2.fromOffset(CARDS_X, 20),
		UDim2.fromOffset(#tiers * (CARD_W + CARD_GAP) - CARD_GAP, 14)
	)
	progress.BackgroundColor3 = Color3.fromRGB(16, 22, 44)
	corner(progress, 7)
	stroke(progress, 3)
	local progressFill = frame(progress, "Fill", UDim2.new(), UDim2.fromScale(0, 1))
	progressFill.BackgroundColor3 = Color3.fromRGB(90, 220, 70)
	corner(progressFill, 7)
	local tierCards: { TierCard } = {}
	local TIER_COLORS = {
		{ Color3.fromRGB(46, 120, 240), Color3.fromRGB(20, 64, 176) },
		{ Color3.fromRGB(46, 120, 240), Color3.fromRGB(20, 64, 176) },
		{ Color3.fromRGB(46, 120, 240), Color3.fromRGB(20, 64, 176) },
		{ Color3.fromRGB(46, 120, 240), Color3.fromRGB(20, 64, 176) },
		{ Color3.fromRGB(156, 76, 236), Color3.fromRGB(92, 34, 170) },
		{ Color3.fromRGB(232, 136, 44), Color3.fromRGB(146, 70, 22) },
	}
	local TIER_ART = { "cash", "cash2", "cash2", "goldchest", "goldchest", "chair" }
	local hoverLift: { [number]: Tween } = {}
	for i, tier in tiers do
		local x = CARDS_X + (i - 1) * (CARD_W + CARD_GAP)
		local node = frame(playtime, "Node" .. i, UDim2.fromOffset(x + CARD_W / 2, 27), UDim2.fromOffset(28, 28))
		node.AnchorPoint = Vector2.new(0.5, 0.5)
		node.BackgroundColor3 = Color3.fromRGB(40, 48, 80)
		node.ZIndex = 2
		corner(node, 6)
		stroke(node, 3)
		local nodeMark = text(node, "Mark", 22, WHITE, 2)
		nodeMark.Size = UDim2.fromScale(1, 1)
		nodeMark.ZIndex = 3

		local hitbox = Instance.new("TextButton")
		hitbox.Name = "Tier" .. i
		hitbox.Text = ""
		hitbox.AutoButtonColor = false
		hitbox.BackgroundTransparency = 1
		hitbox.Position = UDim2.fromOffset(x, 52)
		hitbox.Size = UDim2.fromOffset(CARD_W, 236)
		hitbox.Parent = playtime
		local visual = frame(hitbox, "Visual", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
		visual.AnchorPoint = Vector2.new(0.5, 0.5)
		corner(visual, 8)
		local outline = stroke(visual, 4)
		local fill = gradient(visual, TIER_COLORS[i][1], TIER_COLORS[i][2])
		local lift = Instance.new("UIScale")
		lift.Parent = visual
		local art = frame(visual, "Art", UDim2.fromOffset(10, 10), UDim2.fromOffset(CARD_W - 20, CARD_W - 20))
		art.BackgroundColor3 = Color3.fromRGB(10, 18, 50)
		art.BackgroundTransparency = 0.45
		corner(art, 6)
		stroke(art, 3)
		local bob = Instance.new("UIScale")
		bob.Parent = art
		local image = if TIER_ART[i] == "chair" then MenuTile.Icon(art, "chair") else RewardArt.Image(art, TIER_ART[i])
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Size = UDim2.fromScale(0.9, 0.9)
		image.ZIndex = 2
		local lock = RewardArt.Image(art, "padlock")
		lock.AnchorPoint = Vector2.new(1, 1)
		lock.Position = UDim2.new(1, 6, 1, 6)
		lock.Size = UDim2.fromOffset(42, 42)
		lock.ZIndex = 3
		local amount = text(visual, "Amount", 36, LIME, 4)
		amount.Position = UDim2.fromOffset(4, CARD_W + 2)
		amount.Size = UDim2.new(1, -8, 0, 38)
		amount.Text = money(tier.cash)
		local need = text(visual, "Need", 20, WHITE, 2)
		need.Position = UDim2.fromOffset(4, CARD_W + 40)
		need.Size = UDim2.new(1, -8, 0, 22)
		need.Text = if tier.minutes >= 60
			then (tier.minutes // 60) .. (if tier.minutes >= 120 then " HOURS" else " HOUR")
			else tier.minutes .. " MIN"
		-- Timer bar: lock + time left, filling orange; a CLAIM button once ready.
		local bar = frame(visual, "Bar", UDim2.fromOffset(8, 192), UDim2.new(1, -16, 0, 36))
		bar.BackgroundColor3 = Color3.fromRGB(16, 20, 40)
		corner(bar, 6)
		stroke(bar, 3)
		bar.ClipsDescendants = true
		local barFill = frame(bar, "Fill", UDim2.new(), UDim2.fromScale(0, 1))
		barFill.BackgroundColor3 = Color3.fromRGB(255, 160, 30)
		local barText = text(bar, "Time", 24, WHITE, 2)
		barText.Size = UDim2.fromScale(1, 1)
		local claim = chunky(visual, "Claim", "CLAIM", GREEN, 26, BUTTON_HOVER, function()
			callbacks.onClaim("Playtime", i)
		end)
		claim.hitbox.Position = UDim2.fromOffset(8, 190)
		claim.hitbox.Size = UDim2.new(1, -16, 0, 40)
		claim.hitbox.Visible = false
		local shade = frame(visual, "Shade", UDim2.new(), UDim2.fromScale(1, 1))
		shade.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
		shade.BackgroundTransparency = 1
		shade.ZIndex = 6
		corner(shade, 8)
		if tier.bonus or tier.skin then
			local ribbon = frame(visual, "Ribbon", UDim2.new(1, 10, 0, -6), UDim2.fromOffset(96, 26))
			ribbon.AnchorPoint = Vector2.new(1, 0)
			ribbon.Rotation = 12
			ribbon.BackgroundColor3 = if tier.skin then Color3.fromRGB(255, 214, 60) else Color3.fromRGB(255, 110, 200)
			ribbon.ZIndex = 7
			stroke(ribbon, 3)
			local ribbonText = text(ribbon, "Text", 20, WHITE, 2)
			ribbonText.Size = UDim2.fromScale(1, 1)
			ribbonText.Text = if tier.skin then "+CHAIR!" else "+BONUS!"
			ribbonText.ZIndex = 8
		end
		-- Hover: the card under the pointer grows and lifts; the hitbox stays still.
		hitbox.MouseEnter:Connect(function()
			if reduced() then
				return
			end
			if hoverLift[i] then
				hoverLift[i]:Cancel()
			end
			tween(lift, 0.08, { Scale = 1.06 })
			hoverLift[i] = tween(visual, 0.08, { Position = UDim2.new(0.5, 0, 0.5, -6) })
		end)
		hitbox.MouseLeave:Connect(function()
			if hoverLift[i] then
				hoverLift[i]:Cancel()
			end
			tween(lift, 0.08, { Scale = 1 })
			hoverLift[i] = tween(visual, 0.08, { Position = UDim2.fromScale(0.5, 0.5) })
		end)
		tierCards[i] = {
			hitbox = hitbox,
			visual = visual,
			fill = fill,
			outline = outline,
			art = art,
			lock = lock,
			bar = bar,
			barFill = barFill,
			barText = barText,
			claim = claim,
			shade = shade,
			bob = bob,
			node = node,
			nodeMark = nodeMark,
		}
	end
	local playedRow = frame(playtime, "Played", UDim2.fromOffset(18, 300), UDim2.fromOffset(240, 40))
	playedRow.BackgroundTransparency = 1
	local stopwatch = RewardArt.Image(playedRow, "stopwatch")
	stopwatch.Size = UDim2.fromOffset(40, 40)
	local playedText = text(playedRow, "Text", 28, WHITE, 3)
	playedText.Position = UDim2.fromOffset(46, 2)
	playedText.Size = UDim2.new(1, -46, 1, -4)
	playedText.TextXAlignment = Enum.TextXAlignment.Left
	local skipAll = chunky(playtime, "SkipAll", "SKIP ALL", YELLOW, 30, BUTTON_HOVER, function()
		callbacks.onBuy("SkipPlaytime")
	end)
	skipAll.hitbox.AnchorPoint = Vector2.new(0.5, 0)
	skipAll.hitbox.Position = UDim2.new(0.5, 0, 0, 296)
	skipAll.hitbox.Size = UDim2.fromOffset(250, 50)
	priceBadge(skipAll, Tools.RewardPrices.SkipPlaytime)

	-- =============================================================== tabs
	local tabBar = frame(
		holder,
		"Tabs",
		UDim2.new(0.5, 0, 0, DESIGN.Y + TABS_BELOW),
		UDim2.fromOffset(3 * TAB.X + 2 * TAB_GAP, TAB.Y)
	)
	tabBar.AnchorPoint = Vector2.new(0.5, 0)
	tabBar.BackgroundTransparency = 1
	local tabs: { [Tab]: Chunky } = {}
	for i, entry in
		{ { "daily", "DAILY", "calendar" }, { "group", "GROUP", "group" }, { "playtime", "PLAYTIME", "clock" } }
	do
		local id = entry[1] :: Tab
		local item = chunky(tabBar, id, entry[2], TAB_OFF, 30, { scale = 1.06, tilt = 0 }, function()
			callbacks.onTab(id)
		end)
		item.hitbox.Position = UDim2.fromOffset((i - 1) * (TAB.X + TAB_GAP), 0)
		item.hitbox.Size = UDim2.fromOffset(TAB.X, TAB.Y)
		item.label.AnchorPoint = Vector2.new(0, 0.5)
		item.label.Position = UDim2.new(0, 56, 0.52, 0)
		item.label.Size = UDim2.new(1, -64, 1, -16)
		local icon = RewardArt.Image(item.visual, entry[3])
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 6, 0.5, 0)
		icon.Size = UDim2.fromOffset(46, 46)
		icon.ZIndex = 3
		tabs[id] = item
	end

	-- =============================================================== rendering
	local function dailyInfo(p: { [string]: any }): (number, boolean)
		local today = Catalog.UtcDay()
		local claimed = p.lastDaily == today
		local current = if claimed then p.dailyStreak elseif p.lastDaily == today - 1 then p.dailyStreak + 1 else 1
		return current, claimed
	end

	local function renderDaily(p: { [string]: any })
		local current, claimed = dailyInfo(p)
		local base = math.floor((current - 1) / DAYS) * DAYS + 1
		local skins = p.skins or {}
		for i, card in dayCards do
			local day = base + i - 1
			local cash, skin = Catalog.DailyPrize(day, skins)
			local isClaimed = day < current or (day == current and claimed)
			local isToday = day == current and not claimed
			if card.day ~= day then
				card.day = day
				card.holder:ClearAllChildren()
				local key = if skin
					then "chair"
					elseif (i - 1) % DAYS + 1 == DAYS then "goldchest"
					elseif i >= 3 then "cash2"
					else "cash"
				local image = if key == "chair"
					then MenuTile.Icon(card.holder, "chair")
					else RewardArt.Image(card.holder, key)
				image.Size = UDim2.fromScale(1, 1)
				image.ZIndex = 2
				card.label.Text = "DAY " .. day
			end
			local image = card.holder:FindFirstChildWhichIsA("ImageLabel")
			if image then
				image.ImageColor3 = if isClaimed then Color3.fromRGB(10, 12, 24) else WHITE
				image.ImageTransparency = if isClaimed then 0.15 else 0
			end
			card.caption.Text = if skin then "CHAIR!" else money(cash)
			card.caption.TextColor3 = if isClaimed then Color3.fromRGB(140, 150, 170) else LIME
			card.burst.Visible = skin ~= nil and not isClaimed
			card.frame.BackgroundColor3 = if isToday then Color3.fromRGB(214, 110, 20) else Color3.fromRGB(14, 18, 34)
			card.frame.BackgroundTransparency = if isToday then 0.15 else 0.35
			card.outline.Color = if isToday then C.yellow else NAVY
			card.outline.Thickness = if isToday then 6 else 4
			card.label.TextColor3 = if isToday then C.yellow else WHITE
			card.stamp.Visible = isClaimed
			if card.burst.Visible and open then
				spin(card.burst, spins)
			end
		end
		dailyClaim.hitbox.Visible = not claimed
		countdown.Visible = claimed
		local shown = productsShown()
		skipDay.hitbox.Visible = shown
		claimAll.hitbox.Visible = shown
	end

	local function renderGroup(p: { [string]: any })
		local soon = Config.GroupId <= 0
		groupClaim.SetEnabled(not soon and not p.groupClaimed)
		groupClaim.SetText(if soon then "COMING SOON" elseif p.groupClaimed then "CLAIMED ✓" else "CLAIM!")
		if open then
			spin(groupBurst, spins)
		end
	end

	local function renderPlaytime()
		local played = playedToday(lastState)
		for i, tier in tiers do
			local card = tierCards[i]
			local need = tier.minutes * 60
			local claimed = tierClaimed(lastState, i)
			local ready = played >= need and not claimed
			card.lock.Visible = not ready and not claimed
			card.bar.Visible = not ready
			card.claim.hitbox.Visible = ready
			card.shade.BackgroundTransparency = if claimed then 0.45 else 1
			card.outline.Color = if ready then C.yellow else NAVY
			card.outline.Thickness = if ready then 6 else 4
			card.fill.Color = if claimed
				then ColorSequence.new(Color3.fromRGB(90, 96, 112), Color3.fromRGB(56, 60, 74))
				else ColorSequence.new(TIER_COLORS[i][1], TIER_COLORS[i][2])
			card.barFill.Visible = not claimed
			card.barFill.Size = UDim2.fromScale(math.clamp(played / need, 0, 1), 1)
			card.barText.Text = if claimed then "✓ CLAIMED" else "🔒 " .. clock(need - played)
			card.node.BackgroundColor3 = if claimed
				then Color3.fromRGB(70, 200, 70)
				elseif ready then C.yellow
				else Color3.fromRGB(40, 48, 80)
			card.nodeMark.Text = if claimed then "✓" else ""
			-- Ready cards bob gently.
			local bobbing = card.bob:GetAttribute("Bobbing") == true
			if ready and not bobbing and not reduced() and open then
				card.bob:SetAttribute("Bobbing", true)
				local t = TweenService:Create(
					card.bob,
					TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Scale = 1.06 }
				)
				t:Play()
				table.insert(effects, t)
			elseif not ready and bobbing then
				card.bob:SetAttribute("Bobbing", false)
				card.bob.Scale = 1
			end
		end
		-- Progress bar: piecewise between the nodes above each card.
		local fraction = 0
		local span = #tiers * (CARD_W + CARD_GAP) - CARD_GAP
		local previous = 0
		for i, tier in tiers do
			local centre = (i - 1) * (CARD_W + CARD_GAP) + CARD_W / 2
			local need = tier.minutes * 60
			if played >= need then
				fraction = centre / span
			else
				local start = if i == 1 then 0 else ((i - 2) * (CARD_W + CARD_GAP) + CARD_W / 2) / span
				fraction = start + (centre / span - start) * math.clamp((played - previous) / (need - previous), 0, 1)
				break
			end
			previous = need
		end
		progressFill.Size = UDim2.fromScale(fraction, 1)
		playedText.Text = clock(played) .. " played"
		skipAll.hitbox.Visible = productsShown()
	end

	local function tick()
		if tab == "daily" then
			countdownText.Text = hms(untilMidnight())
		elseif tab == "playtime" then
			subtitle.Text = "Resets in " .. clock(untilMidnight())
			renderPlaytime()
		end
	end

	local function render()
		for id, item in tabs do
			local active = id == tab
			item.SetColors(if active then TAB_ON else TAB_OFF)
			item.outline.Color = if active then C.yellow else NAVY
		end
		local look = HEADERS[tab]
		headerFill.Color = ColorSequence.new(look.colors[1], look.colors[2])
		title.Text = look.title
		headerIcon:ClearAllChildren()
		local icon = RewardArt.Image(headerIcon, look.icon)
		icon.Size = UDim2.fromScale(1, 1)
		icon.ZIndex = 3
		subtitle.Text = if tab == "daily"
			then "Come back every day for bigger rewards"
			elseif tab == "group" then "Like + join = free cash!"
			else "Resets in " .. clock(untilMidnight())
		alertLabel.Visible = tab == "daily" and canAlert
		bell.hitbox.Visible = tab == "daily" and canAlert
		daily.Visible = tab == "daily"
		group.Visible = tab == "group"
		playtime.Visible = tab == "playtime"
		-- Body look: translucent dark (daily, playtime) or bright blue (group).
		if tab == "group" then
			body.BackgroundTransparency = 0
			bodyFill.Color = ColorSequence.new(Color3.fromRGB(90, 170, 255), Color3.fromRGB(34, 96, 224))
		else
			body.BackgroundTransparency = 0.25
			bodyFill.Color = ColorSequence.new(Color3.fromRGB(26, 34, 70), Color3.fromRGB(12, 18, 44))
		end
		stopAll(spins)
		local p = lastState.profile
		if not p then
			return
		end
		if tab == "daily" then
			renderDaily(p)
		elseif tab == "group" then
			renderGroup(p)
		else
			renderPlaytime()
		end
		tick()
	end

	local function fitToScreen()
		local size = root.AbsoluteSize
		if size.X < 1 then
			return
		end
		local share = if size.X > 1000 then 0.72 else 0.95
		fit.Scale = math.min(size.X * share / DESIGN.X, size.Y * 0.94 / TOTAL_H)
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToScreen)

	-- Pop: scale 0.85 → 1 (slight Back) and fade from `from` to opaque.
	local popMotion: { Tween } = {}
	local function popIn(seconds: number, from: number)
		stopAll(popMotion)
		if reduced() then
			pop.Scale, popup.GroupTransparency = 1, 0
			return
		end
		pop.Scale, popup.GroupTransparency = 0.85, from
		table.insert(popMotion, tween(pop, seconds, { Scale = 1 }, Enum.EasingStyle.Back))
		table.insert(popMotion, tween(popup, seconds, { GroupTransparency = 0 }))
	end

	local function settle()
		stopAll(spins)
		stopAll(effects)
		for _, card in tierCards do
			card.bob:SetAttribute("Bobbing", false)
			card.bob.Scale = 1
			card.claim.Rest()
		end
		for _, item in { close, bell, dailyClaim, skipDay, claimAll, groupClaim, skipAll, likeCard, joinCard } do
			item.Rest()
		end
		for _, item in tabs do
			item.Rest()
		end
	end

	-- Claim feedback, only after the server's update confirms it: "+$X" rises and fades,
	-- the stamp pops, and a few sparkles burst (sparkles skipped with reduced effects).
	local function celebrate(anchor: GuiObject, amount: string)
		if reduced() then
			return
		end
		local centre = anchor.AbsolutePosition + anchor.AbsoluteSize / 2 - holder.AbsolutePosition
		local scale = fit.Scale
		local at = UDim2.fromOffset(centre.X / scale, centre.Y / scale)
		local float = text(holder, "Float", 46, LIME, 4)
		float.AnchorPoint = Vector2.new(0.5, 0.5)
		float.Position = at
		float.Size = UDim2.fromOffset(200, 54)
		float.Text = amount
		float.ZIndex = 30
		local floatStroke = float:FindFirstChildOfClass("UIStroke")
		tween(float, 0.8, { Position = at - UDim2.fromOffset(0, 70), TextTransparency = 1 })
		if floatStroke then
			tween(floatStroke, 0.8, { Transparency = 1 })
		end
		task.delay(0.85, function()
			float:Destroy()
		end)
		for i = 1, 8 do
			local spark = frame(holder, "Spark", at, UDim2.fromOffset(12, 12))
			spark.AnchorPoint = Vector2.new(0.5, 0.5)
			spark.BackgroundColor3 = C.yellow
			spark.Rotation = 45
			spark.ZIndex = 29
			local angle = (i / 8) * math.pi * 2
			tween(spark, 0.5, {
				Position = at + UDim2.fromOffset(math.cos(angle) * 90, math.sin(angle) * 70),
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(4, 4),
			})
			task.delay(0.55, function()
				spark:Destroy()
			end)
		end
	end

	local view = {} :: View
	view.root = root

	function view.Open(newTab: Tab, state: { [string]: any })
		local entering = not open
		local switching = open and newTab ~= tab
		if switching then
			settle()
		end
		tab = newTab
		lastState = state
		open = true
		root.Visible = true
		fitToScreen()
		render()
		if entering then
			popIn(0.1, 1) -- open: full size within ~0.1 s
		elseif switching then
			popIn(0.2, 0.5) -- tab switch: re-pop and fade 50 % → opaque
		end
		if tab == "daily" and (entering or switching) and state.profile then
			local current = dailyInfo(state.profile)
			local index = (current - 1) % DAYS
			track.CanvasPosition = Vector2.new(math.max(0, (index - 1) * 168), 0)
		end
	end

	function view.Update(state: { [string]: any })
		local before = lastState.profile
		lastState = state
		if not open then
			return
		end
		render()
		local p = state.profile
		if not (before and p) then
			return
		end
		-- Confirmed claims since the last update.
		if before.lastDaily ~= p.lastDaily and p.lastDaily == Catalog.UtcDay() and tab == "daily" then
			for _, card in dayCards do
				if card.day == p.dailyStreak then
					local cash = Catalog.DailyPrize(p.dailyStreak, before.skins or {})
					celebrate(card.frame, if cash > 0 then "+" .. money(cash) else "NEW CHAIR!")
				end
			end
		end
		if not before.groupClaimed and p.groupClaimed and tab == "group" then
			celebrate(reward, "+" .. money(Catalog.Settings.groupCash))
		end
		if tab == "playtime" and type(p.playtimeClaims) == "table" then
			local old = if type(before.playtimeClaims) == "table" and before.playtimeDay == p.playtimeDay
				then before.playtimeClaims
				else {}
			for i in tiers do
				if p.playtimeClaims[tostring(i)] and not old[tostring(i)] then
					celebrate(tierCards[i].visual, "+" .. money((Catalog.PlaytimePrize(i, before.skins or {}))))
				end
			end
		end
	end

	function view.Close()
		if not open then
			return
		end
		open = false
		settle()
		stopAll(popMotion)
		root.Visible = false -- gone on the next frame, as in the reference
	end

	function view.IsOpen()
		return open
	end

	function view.Tab()
		return tab
	end

	-- The JOIN card pulses after a claim without membership.
	function view.PulseJoin()
		if reduced() or not open then
			return
		end
		joinPulse.Scale = 1
		local t = TweenService:Create(
			joinPulse,
			TweenInfo.new(0.18, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true),
			{ Scale = 1.12 }
		)
		t:Play()
	end

	-- Live countdowns.
	task.spawn(function()
		while true do
			task.wait(1)
			if open then
				tick()
			end
		end
	end)

	-- Escape / gamepad B closes the popup.
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if open and (input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape) then
			callbacks.onClose()
		end
	end)

	return view
end

return DailyRewardsView
