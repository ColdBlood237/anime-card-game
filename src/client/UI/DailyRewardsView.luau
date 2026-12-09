--!strict
-- The Daily Rewards popup (opened from the top-bar Daily Rewards pill and the left FREE
-- tile). Two tabs, both backed by the existing server actions:
--   DAILY    — the streak track: one card per day with its cash reward (LobbyCatalog
--              .DailyReward). Today / claimed / locked cards look different. Resets at
--              midnight UTC; missing a day restarts the streak (server rules).
--   PLAYTIME — the session gift (100 cash after Settings.giftSeconds in the server).
-- CLAIM sends the same "Daily" / "Gift" request as before; the server decides, and the
-- claim stamp only plays once the server's state says the reward was claimed.
--
-- Layout follows the reference popup: a wide translucent body with a thick navy outline,
-- an orange-to-red header with raised tiles, one scrolling row of day cards (four full
-- cards and a peek at the next), a big lime CLAIM button and the tabs under the popup.
-- It is built at a fixed design size and scaled to fit (UIScale), so desktop and small
-- landscape phones get the same proportions.
--
-- Motion, measured on the reference clip (60 fps):
--   button hover   11.30 → 11.38 s: grows ~8 % and tilts ~4° in ~0.08 s, no overshoot;
--                  release 11.85 → 11.93 s, same speed.
--   tab hover      12.40 → 12.47 s: grows ~6 %, no tilt, ~0.07 s.
--   track scroll    8.35 →  9.62 s: follows the drag and stops dead (no elastic bounce).
--   The clip starts with the popup already open and never closes it, switches tabs,
--   presses a button or claims, so the open pop (0.22 s Back), close shrink (0.14 s),
--   press squash and claim stamp are our own. The reference's special reward sits on a
--   ray burst; today's card gets one, turning slowly.
-- Reduced effects (the player's ReduceArenaEffects setting) turns the motion off.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local MenuTile = require(script.Parent.MenuTile)
local OfferSlot = require(script.Parent.OfferSlot)
local Style = require(script.Parent.Style)

local C = Style.Colors
local me = Players.LocalPlayer

local DESIGN = Vector2.new(860, 400) -- popup size before scaling
local HEADER = 82
local CARD = Vector2.new(162, 176)
local CARD_GAP = 24
local CARD_TOP = 26 -- room above each card for its DAY label, which overlaps the edge
local DAYS_SHOWN = 7
local TAB = Vector2.new(196, 58)
local TAB_GAP = 20
local TABS_BELOW = 12
local TOTAL_HEIGHT = DESIGN.Y + TABS_BELOW + TAB.Y

local LIME = { Color3.fromRGB(200, 255, 80), Color3.fromRGB(86, 190, 20) }
local TAB_ON = { Color3.fromRGB(150, 245, 110), Color3.fromRGB(50, 180, 60) }
local TAB_OFF = { Color3.fromRGB(46, 130, 60), Color3.fromRGB(20, 84, 36) }
local CAPTION = Color3.fromRGB(170, 255, 60)

export type Tab = "daily" | "playtime"
export type Callbacks = {
	onClaim: (action: string) -> (), -- "Daily" or "Gift"
	onTab: (tab: Tab) -> (),
	onClose: () -> (),
}
export type View = {
	root: Frame,
	Open: (tab: Tab, state: { [string]: any }) -> (),
	Close: () -> (),
	Update: (state: { [string]: any }) -> (),
	IsOpen: () -> boolean,
}

local DailyRewardsView = {}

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
	s.Color = color or C.navy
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

local function timeLeft(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d:%02d", seconds // 3600, (seconds // 60) % 60, seconds % 60)
end

local function outlined(label: TextLabel, thickness: number)
	local s = label:FindFirstChildOfClass("UIStroke")
	if s then
		s.Thickness = thickness
	end
end

type Chunky = {
	hitbox: TextButton,
	visual: Frame,
	label: TextLabel,
	fill: UIGradient,
	outline: UIStroke,
	SetEnabled: (boolean) -> (),
	SetColors: ({ Color3 }) -> (),
	Rest: () -> (),
}

-- A chunky button. The hitbox never moves; its inner visual grows (and tilts) on hover
-- and squashes on press, so touch targets stay put while the art moves.
local function chunky(
	parent: Instance,
	name: string,
	text: string,
	colors: { Color3 },
	maxText: number,
	hover: { scale: number, tilt: number, seconds: number },
	onActivate: () -> ()
): Chunky
	local hitbox = Instance.new("TextButton")
	hitbox.Name = name
	hitbox.Text = ""
	hitbox.AutoButtonColor = false
	hitbox.BackgroundTransparency = 1
	hitbox.Parent = parent
	local visual = Instance.new("Frame")
	visual.Name = "Visual"
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.Position = UDim2.fromScale(0.5, 0.5)
	visual.Size = UDim2.fromScale(1, 1)
	visual.BackgroundColor3 = C.white
	visual.BorderSizePixel = 0
	corner(visual, 8)
	local outline = stroke(visual, 4)
	local fill = gradient(visual, colors[1], colors[2])
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.BackgroundColor3 = C.white
	gloss.BackgroundTransparency = 0.75
	gloss.BorderSizePixel = 0
	gloss.Position = UDim2.fromOffset(5, 4)
	gloss.Size = UDim2.new(1, -10, 0.38, 0)
	corner(gloss, 5)
	gloss.Parent = visual
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	visual.Parent = hitbox
	local label = Style.Text(visual, "Label", maxText, C.white)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.52)
	label.Size = UDim2.new(1, -14, 1, -12)
	label.Text = text
	label.ZIndex = 2

	local enabled = true
	local hovering = false
	local base = colors
	local rotate: Tween? = nil
	local grow: Tween? = nil
	local function to(s: number, r: number, seconds: number, style: Enum.EasingStyle?)
		if rotate then
			rotate:Cancel()
		end
		if grow then
			grow:Cancel()
		end
		if reduced() then
			visual.Rotation = 0
			scale.Scale = 1
			return
		end
		rotate = tween(visual, seconds, { Rotation = r }, style)
		grow = tween(scale, seconds, { Scale = s }, style)
	end
	local function rest()
		hovering = false
		if rotate then
			rotate:Cancel()
		end
		if grow then
			grow:Cancel()
		end
		visual.Rotation = 0
		scale.Scale = 1
	end
	hitbox.MouseEnter:Connect(function()
		hovering = true
		if enabled then
			to(hover.scale, hover.tilt, hover.seconds)
		end
	end)
	hitbox.MouseLeave:Connect(function()
		hovering = false
		to(1, 0, hover.seconds)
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
	item.hitbox = hitbox
	item.visual = visual
	item.label = label
	item.fill = fill
	item.outline = outline
	item.Rest = rest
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
			to(1, 0, 0.08) -- a disabled button sits flat even under the pointer
		end
	end
	return item
end

type Card = {
	frame: Frame,
	arts: { ImageLabel },
	artHolder: Frame,
	artScale: UIScale,
	glow: ImageLabel,
	dayLabel: TextLabel,
	caption: TextLabel,
	stamp: TextLabel,
	outline: UIStroke,
	shade: Frame,
	day: number,
}

-- Cash art grows with the reward: one stack for days 1-3, two for 4-6, the chest on 7.
local function artFor(day: number): { string }
	local inWeek = (day - 1) % DAYS_SHOWN + 1
	if inWeek == DAYS_SHOWN then
		return { "starter" }
	elseif inWeek >= 4 then
		return { "cash", "cash" }
	end
	return { "cash" }
end

function DailyRewardsView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "DailyRewards"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.ZIndex = 20
	root.Parent = parent

	-- Centred holder: the open/close pop scales around the screen centre.
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = root
	local pop = Instance.new("UIScale")
	pop.Parent = holder

	-- Translucent dark body, thick navy outline; the lobby shows through.
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5) -- fitToScreen shifts it up for the tabs
	panel.Size = UDim2.fromOffset(DESIGN.X, DESIGN.Y)
	panel.BackgroundColor3 = Color3.fromRGB(22, 26, 44)
	panel.BackgroundTransparency = 0.28
	panel.BorderSizePixel = 0
	corner(panel, 10)
	stroke(panel, 6)
	panel.Parent = holder
	local fit = Instance.new("UIScale")
	fit.Parent = panel

	-- Header: orange-to-red with a grid of raised tiles, big outlined title, close button.
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, HEADER)
	header.BackgroundColor3 = C.white
	header.BorderSizePixel = 0
	corner(header, 10)
	stroke(header, 6)
	gradient(header, Color3.fromRGB(255, 168, 36), Color3.fromRGB(236, 58, 38), 0)
	header.Parent = panel
	local tiles = Instance.new("Frame")
	tiles.Name = "Tiles"
	tiles.BackgroundTransparency = 1
	tiles.ClipsDescendants = true
	tiles.Position = UDim2.fromOffset(6, 6)
	tiles.Size = UDim2.new(1, -12, 1, -12)
	tiles.Parent = header
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(20, 20)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.Parent = tiles
	for _ = 1, 33 * 3 do
		local tile = Instance.new("Frame")
		tile.BackgroundColor3 = C.white
		tile.BackgroundTransparency = 0.88
		tile.BorderSizePixel = 0
		corner(tile, 4)
		local edge = stroke(tile, 1, Color3.fromRGB(140, 30, 10))
		edge.Transparency = 0.7
		tile.Parent = tiles
	end
	local title = Style.Text(header, "Title", 62, C.white)
	title.Position = UDim2.fromOffset(24, 8)
	title.Size = UDim2.new(1, -130, 1, -16)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "DAILY REWARDS"
	title.ZIndex = 2
	outlined(title, 5)
	local close = chunky(
		header,
		"Close",
		"X",
		{ Color3.fromRGB(255, 96, 110), C.redDark },
		44,
		{ scale = 1.08, tilt = 4, seconds = 0.08 },
		callbacks.onClose
	)
	close.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	close.hitbox.Position = UDim2.new(1, -12, 0.5, 0)
	close.hitbox.Size = UDim2.fromOffset(66, 62)
	close.hitbox.ZIndex = 2

	-- Daily tab: one horizontally scrolling row of day cards with a visible scroll bar.
	local track = Instance.new("ScrollingFrame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(18, HEADER + 10)
	track.Size = UDim2.new(1, -36, 0, CARD_TOP + CARD.Y + 22)
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.ScrollingDirection = Enum.ScrollingDirection.X
	track.HorizontalScrollBarInset = Enum.ScrollBarInset.Always
	track.ScrollBarThickness = 8
	track.ScrollBarImageColor3 = Color3.fromRGB(210, 214, 230)
	track.ScrollBarImageTransparency = 0.1
	track.CanvasSize = UDim2.fromOffset(DAYS_SHOWN * (CARD.X + CARD_GAP) - CARD_GAP + 8, 0)
	track.ElasticBehavior = Enum.ElasticBehavior.Never -- the reference stops dead
	track.Parent = panel

	local cards: { Card } = {}
	for i = 1, DAYS_SHOWN do
		local frame = Instance.new("Frame")
		frame.Name = "Day" .. i
		frame.Position = UDim2.fromOffset(4 + (i - 1) * (CARD.X + CARD_GAP), CARD_TOP)
		frame.Size = UDim2.fromOffset(CARD.X, CARD.Y)
		frame.BackgroundColor3 = Color3.fromRGB(14, 18, 34)
		frame.BackgroundTransparency = 0.35
		frame.BorderSizePixel = 0
		corner(frame, 8)
		local outline = stroke(frame, 4)
		frame.Parent = track
		local glow = OfferSlot.Image(frame, "glow")
		glow.Name = "Glow"
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.48)
		glow.Size = UDim2.fromOffset(190, 190)
		glow.ImageColor3 = Color3.fromRGB(255, 250, 210)
		glow.ImageTransparency = 0.1
		glow.Visible = false
		local artHolder = Instance.new("Frame")
		artHolder.Name = "Art"
		artHolder.BackgroundTransparency = 1
		artHolder.AnchorPoint = Vector2.new(0.5, 0.5)
		artHolder.Position = UDim2.fromScale(0.5, 0.47)
		artHolder.Size = UDim2.fromOffset(138, 138)
		artHolder.ZIndex = 2
		artHolder.Parent = frame
		local artScale = Instance.new("UIScale")
		artScale.Parent = artHolder
		local dayLabel = Style.Text(frame, "Day", 40, C.white)
		dayLabel.AnchorPoint = Vector2.new(0.5, 0.5)
		dayLabel.Position = UDim2.fromScale(0.5, 0)
		dayLabel.Size = UDim2.new(1, 8, 0, 44)
		dayLabel.ZIndex = 4
		outlined(dayLabel, 4)
		local caption = Style.Text(frame, "Caption", 40, CAPTION)
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.new(0.5, 0, 1, -2)
		caption.Size = UDim2.new(1, 4, 0, 42)
		caption.ZIndex = 4
		outlined(caption, 4)
		local shade = Instance.new("Frame") -- dims claimed cards
		shade.Name = "Shade"
		shade.BackgroundColor3 = Color3.fromRGB(8, 10, 22)
		shade.BackgroundTransparency = 1
		shade.BorderSizePixel = 0
		shade.Size = UDim2.fromScale(1, 1)
		shade.ZIndex = 3
		corner(shade, 8)
		shade.Parent = frame
		local stamp = Style.Text(frame, "Stamp", 34, C.green)
		stamp.AnchorPoint = Vector2.new(0.5, 0.5)
		stamp.Position = UDim2.fromScale(0.5, 0.46)
		stamp.Size = UDim2.new(1, -8, 0, 40)
		stamp.Rotation = -12
		stamp.Text = "CLAIMED"
		stamp.ZIndex = 5
		stamp.Visible = false
		outlined(stamp, 4)
		cards[i] = {
			frame = frame,
			arts = {},
			artHolder = artHolder,
			artScale = artScale,
			glow = glow,
			dayLabel = dayLabel,
			caption = caption,
			stamp = stamp,
			outline = outline,
			shade = shade,
			day = 0,
		}
	end

	-- Playtime tab: one big gift card in the same space.
	local playtime = Instance.new("Frame")
	playtime.Name = "Playtime"
	playtime.BackgroundTransparency = 1
	playtime.Position = track.Position
	playtime.Size = track.Size
	playtime.Visible = false
	playtime.Parent = panel
	local giftCard = Instance.new("Frame")
	giftCard.Name = "Gift"
	giftCard.AnchorPoint = Vector2.new(0.5, 0)
	giftCard.Position = UDim2.new(0.5, 0, 0, CARD_TOP)
	giftCard.Size = UDim2.fromOffset(420, CARD.Y)
	giftCard.BackgroundColor3 = Color3.fromRGB(14, 18, 34)
	giftCard.BackgroundTransparency = 0.35
	giftCard.BorderSizePixel = 0
	corner(giftCard, 8)
	local giftOutline = stroke(giftCard, 4)
	giftCard.Parent = playtime
	local giftGlow = OfferSlot.Image(giftCard, "glow")
	giftGlow.AnchorPoint = Vector2.new(0.5, 0.5)
	giftGlow.Position = UDim2.new(0, 92, 0.5, 0)
	giftGlow.Size = UDim2.fromOffset(200, 200)
	giftGlow.ImageColor3 = C.yellow
	giftGlow.Visible = false
	local giftArt = MenuTile.Icon(giftCard, "gift")
	giftArt.AnchorPoint = Vector2.new(0.5, 0.5)
	giftArt.Position = UDim2.new(0, 92, 0.5, 0)
	giftArt.Size = UDim2.fromOffset(150, 150)
	giftArt.ZIndex = 2
	local giftDay = Style.Text(giftCard, "Day", 40, C.white)
	giftDay.AnchorPoint = Vector2.new(0.5, 0.5)
	giftDay.Position = UDim2.fromScale(0.5, 0)
	giftDay.Size = UDim2.new(1, 0, 0, 44)
	giftDay.Text = "PLAYTIME GIFT"
	giftDay.ZIndex = 4
	outlined(giftDay, 4)
	local giftAmount = Style.Text(giftCard, "Amount", 56, CAPTION)
	giftAmount.Position = UDim2.fromOffset(186, 44)
	giftAmount.Size = UDim2.new(1, -200, 0, 60)
	giftAmount.TextXAlignment = Enum.TextXAlignment.Left
	giftAmount.Text = "$100"
	giftAmount.ZIndex = 4
	outlined(giftAmount, 4)
	local giftNote = Style.Text(giftCard, "Note", 24, C.white, Style.LabelFont)
	giftNote.Position = UDim2.fromOffset(186, 108)
	giftNote.Size = UDim2.new(1, -200, 0, 28)
	giftNote.TextXAlignment = Enum.TextXAlignment.Left
	giftNote.Text = "Once per session"
	giftNote.ZIndex = 4

	local tab: Tab = "daily"
	local pending: Tab? = nil -- a claim sent, waiting for the server's answer
	local lastState: { [string]: any } = {}
	local open = false
	local render: () -> ()

	-- CLAIM: the biggest action. Skip Day, Claim All and Group have no flow in our game,
	-- so CLAIM is centred alone; its label carries the countdown when nothing is ready.
	local claim: Chunky
	claim = chunky(panel, "Claim", "CLAIM", LIME, 52, { scale = 1.08, tilt = 4, seconds = 0.08 }, function()
		local sent = tab
		pending = sent
		claim.SetEnabled(false)
		claim.label.Text = "..."
		callbacks.onClaim(if sent == "daily" then "Daily" else "Gift")
		task.delay(3, function() -- no answer: let the player try again
			if pending == sent then
				pending = nil
				if open then
					render()
				end
			end
		end)
	end)
	claim.hitbox.AnchorPoint = Vector2.new(0.5, 1)
	claim.hitbox.Position = UDim2.new(0.5, 0, 1, -14)
	claim.hitbox.Size = UDim2.fromOffset(340, 74)

	-- Tabs under the popup (only the views the game supports).
	local tabs: { [Tab]: Chunky } = {}
	local tabBar = Instance.new("Frame")
	tabBar.Name = "Tabs"
	tabBar.BackgroundTransparency = 1
	tabBar.AnchorPoint = Vector2.new(0.5, 0)
	tabBar.Position = UDim2.new(0.5, 0, 1, TABS_BELOW)
	tabBar.Size = UDim2.fromOffset(2 * TAB.X + TAB_GAP, TAB.Y)
	tabBar.Parent = panel
	for i, entry in { { "daily", "DAILY", "flame" }, { "playtime", "PLAYTIME", "gift" } } do
		local id = entry[1] :: Tab
		local item = chunky(tabBar, id, entry[2], TAB_OFF, 30, { scale = 1.06, tilt = 0, seconds = 0.07 }, function()
			callbacks.onTab(id)
		end)
		item.hitbox.Position = UDim2.fromOffset((i - 1) * (TAB.X + TAB_GAP), 0)
		item.hitbox.Size = UDim2.fromOffset(TAB.X, TAB.Y)
		item.label.AnchorPoint = Vector2.new(0, 0.5)
		item.label.Position = UDim2.new(0, 52, 0.52, 0)
		item.label.Size = UDim2.new(1, -60, 1, -16)
		local icon = if entry[3] == "gift"
			then MenuTile.Icon(item.visual, "gift")
			else OfferSlot.Image(item.visual, "flame")
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 6, 0.5, 0)
		icon.Size = UDim2.fromOffset(44, 44)
		icon.ZIndex = 2
		tabs[id] = item
	end

	local countdownThread: thread? = nil
	local closing: Tween? = nil
	local opening: Tween? = nil
	local spins: { Tween } = {} -- ambient ray-burst turns, cancelled on tab switch / close
	local flourish: { Tween } = {} -- the one-off claim stamp

	local function stopAll(list: { Tween })
		for _, t in list do
			t:Cancel()
		end
		table.clear(list)
	end

	local function spin(image: ImageLabel)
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
		table.insert(spins, t)
	end

	-- Which day is next, and whether today's reward is already taken (server profile).
	local function dailyInfo(p: { [string]: any }): (number, boolean)
		local today = math.floor(os.time() / 86400)
		local claimedToday = p.lastDaily == today
		local current = if claimedToday then p.dailyStreak elseif p.lastDaily == today - 1 then p.dailyStreak + 1 else 1
		return current, claimedToday
	end

	local function setCard(card: Card, day: number, cardState: string)
		if card.day ~= day then
			card.day = day
			for _, art in card.arts do
				art:Destroy()
			end
			table.clear(card.arts)
			local keys = artFor(day)
			for n, key in keys do
				local art = OfferSlot.Image(card.artHolder, key)
				art.AnchorPoint = Vector2.new(0.5, 0.5)
				art.ZIndex = 2 + n
				if #keys == 1 then
					local size = if key == "starter" then 1.08 else 1
					art.Position = UDim2.fromScale(0.5, 0.5)
					art.Size = UDim2.fromScale(size, size)
				else -- two stacks, the front one lower and to the right
					art.Position = if n == 1 then UDim2.fromScale(0.36, 0.38) else UDim2.fromScale(0.62, 0.6)
					art.Size = UDim2.fromScale(0.86, 0.86)
				end
				table.insert(card.arts, art)
			end
			card.dayLabel.Text = "DAY " .. day
			card.caption.Text = "$" .. Catalog.DailyReward(day)
		end
		local isToday = cardState == "today"
		local locked = cardState == "locked"
		card.outline.Color = if isToday then C.yellow else C.navy
		card.outline.Thickness = if isToday then 6 else 4
		card.frame.BackgroundColor3 = if isToday then Color3.fromRGB(214, 110, 20) else Color3.fromRGB(14, 18, 34)
		card.frame.BackgroundTransparency = if isToday then 0.2 else 0.35
		card.glow.Visible = isToday
		card.dayLabel.TextColor3 = if isToday then C.yellow else C.white
		card.shade.BackgroundTransparency = if cardState == "claimed" then 0.4 else 1
		card.stamp.Visible = cardState == "claimed"
		for _, art in card.arts do
			art.ImageColor3 = if locked then Color3.fromRGB(120, 124, 150) else C.white
			art.ImageTransparency = if locked then 0.3 else 0
		end
		card.caption.TextColor3 = if locked then Color3.fromRGB(150, 160, 150) else CAPTION
	end

	function render()
		local p = lastState.profile
		for id, item in tabs do
			local active = id == tab
			item.SetColors(if active then TAB_ON else TAB_OFF)
			item.outline.Color = if active then C.yellow else C.navy
		end
		track.Visible = tab == "daily"
		playtime.Visible = tab == "playtime"
		stopAll(spins)
		if not p then
			claim.SetEnabled(false)
			claim.label.Text = "..."
			return
		end
		if tab == "daily" then
			local current, claimedToday = dailyInfo(p)
			local base = math.floor((current - 1) / DAYS_SHOWN) * DAYS_SHOWN + 1
			for i, card in cards do
				local day = base + i - 1
				local cardState = if day < current or (day == current and claimedToday)
					then "claimed"
					elseif day == current then "today"
					else "locked"
				setCard(card, day, cardState)
				if cardState == "today" and open then
					spin(card.glow)
				end
			end
			claim.SetEnabled(not claimedToday and pending ~= "daily")
			claim.SetColors(LIME)
			if pending ~= "daily" then
				claim.label.Text = if claimedToday then "NEXT IN " .. timeLeft(86400 - os.time() % 86400) else "CLAIM"
			end
		else
			local waiting = os.time() < (lastState.giftAt or math.huge)
			local ready = not lastState.gift and not waiting and pending ~= "playtime"
			claim.SetEnabled(ready)
			if pending ~= "playtime" then
				claim.label.Text = if lastState.gift
					then "CLAIMED"
					elseif waiting then "READY IN " .. timeLeft((lastState.giftAt or 0) - os.time())
					else "CLAIM"
			end
			giftNote.Text = if lastState.gift
				then "Claimed this session"
				elseif waiting then "Keep playing to unlock it"
				else "Ready to claim!"
			giftOutline.Color = if ready then C.yellow else C.navy
			giftOutline.Thickness = if ready then 6 else 4
			giftGlow.Visible = ready
			if ready and open then
				spin(giftGlow)
			end
		end
	end

	-- Live countdowns inside the CLAIM label (next UTC reset, playtime gift).
	local function tick()
		local p = lastState.profile
		if not p or pending then
			return
		end
		if tab == "daily" then
			local _, claimedToday = dailyInfo(p)
			if claimedToday then
				claim.label.Text = "NEXT IN " .. timeLeft(86400 - os.time() % 86400)
			end
		elseif not lastState.gift then
			local left = (lastState.giftAt or 0) - os.time()
			if left > 0 then
				claim.label.Text = "READY IN " .. timeLeft(left)
			elseif not claim.hitbox.Interactable then
				render() -- just became ready
			end
		end
	end

	local function fitToScreen()
		local size = root.AbsoluteSize
		if size.X < 1 then
			return
		end
		-- Wide screens: about 72 % of the width, like the reference. Phones: nearly all of it.
		local widthShare = if size.X > 1000 then 0.72 else 0.95
		fit.Scale = math.min(size.X * widthShare / DESIGN.X, size.Y * 0.94 / TOTAL_HEIGHT)
		-- Centre the popup + tabs stack: shift the popup up by half the tab row (scaled).
		panel.Position = UDim2.new(0.5, 0, 0.5, -math.floor((TABS_BELOW + TAB.Y) * fit.Scale / 2))
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToScreen)

	local function restStamp(card: Card)
		card.artScale.Scale = 1
		card.stamp.TextTransparency = 0
		card.stamp.Size = UDim2.new(1, -8, 0, 40)
		local s = card.stamp:FindFirstChildOfClass("UIStroke")
		if s then
			s.Transparency = 0
		end
	end

	-- The claim stamp: only when the server's state flips today's reward to claimed.
	local function stampToday()
		if reduced() or tab ~= "daily" or not lastState.profile then
			return
		end
		for _, card in cards do
			if card.stamp.Visible and card.day == lastState.profile.dailyStreak then
				stopAll(flourish)
				card.artScale.Scale = 1.22
				card.stamp.TextTransparency = 1
				card.stamp.Size = UDim2.new(1, 40, 0, 60)
				local s = card.stamp:FindFirstChildOfClass("UIStroke")
				if s then
					s.Transparency = 1
					table.insert(flourish, tween(s, 0.16, { Transparency = 0 }))
				end
				table.insert(flourish, tween(card.artScale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back))
				table.insert(flourish, tween(card.stamp, 0.16, { TextTransparency = 0 }))
				table.insert(
					flourish,
					tween(card.stamp, 0.24, { Size = UDim2.new(1, -8, 0, 40) }, Enum.EasingStyle.Back)
				)
				return
			end
		end
	end

	-- Cancel every running effect and put the art back at rest.
	local function settle()
		stopAll(spins)
		stopAll(flourish)
		for _, card in cards do
			restStamp(card)
		end
		claim.Rest()
		close.Rest()
		for _, item in tabs do
			item.Rest()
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
		if closing then
			closing:Cancel()
			closing = nil
		end
		root.Visible = true
		fitToScreen()
		render()
		if (entering or switching) and tab == "daily" and state.profile then
			-- Bring today's card into view, with the previous day peeking on the left.
			local current = dailyInfo(state.profile)
			local index = (current - 1) % DAYS_SHOWN
			track.CanvasPosition = Vector2.new(math.max(0, (index - 1) * (CARD.X + CARD_GAP)), 0)
		end
		if entering then
			if opening then
				opening:Cancel()
			end
			if reduced() then
				pop.Scale = 1
			else
				pop.Scale = 0.8
				opening = tween(pop, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
			end
			if countdownThread then
				task.cancel(countdownThread)
			end
			countdownThread = task.spawn(function()
				while open do
					tick()
					task.wait(1)
				end
			end)
		end
	end
	function view.Update(state: { [string]: any })
		local before = lastState.profile
		local wasClaimed = false
		if before then
			wasClaimed = select(2, dailyInfo(before))
		end
		lastState = state
		pending = nil -- the server answered
		if open then
			render()
			if state.profile and select(2, dailyInfo(state.profile)) and not wasClaimed then
				stampToday()
			end
		end
	end
	function view.Close()
		if not open then
			return
		end
		open = false
		settle()
		if countdownThread then
			task.cancel(countdownThread)
			countdownThread = nil
		end
		if opening then
			opening:Cancel()
			opening = nil
		end
		if reduced() then
			root.Visible = false
			return
		end
		local shrink = tween(pop, 0.14, { Scale = 0.85 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		closing = shrink
		shrink.Completed:Connect(function(playback: Enum.PlaybackState)
			if playback == Enum.PlaybackState.Completed and not open then
				root.Visible = false
			end
		end)
	end
	function view.IsOpen()
		return open
	end
	return view
end

return DailyRewardsView
