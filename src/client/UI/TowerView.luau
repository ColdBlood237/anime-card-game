--!strict
-- Battle Tower screens: the gate (TowerGateView) and the build screen (tower.mp4 19–62 s).
--
-- Build screen layout, measured on tower_frames/overview_01–05:
--   top      "BATTLE TOWER" (small) over "FLOOR N" (big) and the round timer under it
--            (white with a red stroke, pulses each second, red in the last 5 s);
--   centre   the current card, a big RarityCard with its animated frame (an empty white card
--            before the first roll);
--   row      five slots in one row: Strength, Speed, Abilities, IQ, Durability. A dark rounded
--            square with "+" when empty, the attribute name + icon and "Please select" under it;
--            a filled slot shows the card's mini portrait and its name;
--   right    the boss: red "BOSS", the boss card, its 5 public stats and AVG in yellow;
--   status   "GET READY!", "ROLLING…", "YOU ROLLED <NAME>" (no LUCK line);
--   bottom   REVEAL ALL (lavender), REROLL (green, biggest), SEE BEST (yellow) with Robux badges,
--            and a ROLL ODDS pill at the top right (free: opens the ROLL CHANCES panel).
-- Paid tools (bought through the shared paid-action checkout, decided by the server):
--   REROLL R$5 (a new card from the unused pool, spins again), REVEAL ALL R$15 (rolled cards'
--   stats for the floor, shown next to the slots and under the card), SEE BEST R$9 (a gold
--   "BEST!" outline on the best free slot for the current card).
-- Motion: the duel build's roll spin, land pop and card-to-slot flight (BuildMotion). The spin
-- is cosmetic and always lands on the server's card. Reduced effects: cards just appear.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
-- Slots and boss stats read Strength, Speed, Abilities, IQ, Durability (the showdown order).
local Categories = require(ReplicatedStorage.Shared.ShowdownCategories)
local FreeRetries = require(ReplicatedStorage.Shared.FreeRetries)
local Rarity = require(ReplicatedStorage.Shared.Rarity)
local Tools = require(ReplicatedStorage.Shared.MatchTools)

local Art = require(script.Parent.Art)
local ArenaAudio = require(script.Parent.ArenaAudio)
local BuildMotion = require(script.Parent.BuildMotion)
local CardView = require(script.Parent.CardView)
local PopupKit = require(script.Parent.PopupKit)
local PublicCards = require(script.Parent.PublicCards)
local RarityCard = require(script.Parent.RarityCard)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)
local TowerGateView = require(script.Parent.TowerGateView)
local C = Style.Colors

export type Boss = { card: CardView.CardInfo, stats: { [string]: number }, average: number }
export type Build = {
	card: CardView.CardInfo?,
	slots: { [string]: CardView.CardInfo },
	round: number,
	revision: number,
	endsAt: number,
	canReroll: boolean?,
	revealed: boolean?,
	stats: { [string]: { [string]: number } }?, -- after REVEAL ALL: rolled cards only
	best: string?, -- after SEE BEST: the current card's best free slot
	odds: { [string]: number }?, -- rarity → chance of the next roll
}
type Callbacks = {
	enter: () -> (),
	leave: () -> (),
	skip: () -> (),
	reroll: (number) -> (),
	place: (number, string, string) -> (),
	revealAll: (number) -> (),
	seeBest: (number) -> (),
}
type Slot = {
	button: TextButton,
	box: Frame,
	plus: TextLabel,
	note: TextLabel,
	name: TextLabel,
	value: TextLabel,
	best: UIStroke,
	bestTag: TextLabel,
	flash: Frame,
	portrait: Frame?,
	cardId: string?,
}

local TowerView = {}

local GET_READY_SECONDS = 0.6 -- the empty white card before the floor's first roll
local SPIN_SECONDS = 1.0 -- cosmetic roll before the server's card lands
local TIMER_RED = Color3.fromHex("FF583A")
local TIMER_STROKE = Color3.fromHex("D92940")
local SLOT_FILL = Color3.fromHex("1A2140")
local NOTE_GREY = Color3.fromRGB(190, 198, 220)
local LAVENDER = { Color3.fromRGB(205, 180, 255), Color3.fromRGB(140, 100, 235) }
local HOVER = { scale = 1.06, tilt = -3, seconds = 0.1 }
local BEST_GOLD = Color3.fromHex("FFD21F")

local function rect(object: GuiObject, x: number, y: number, width: number, height: number)
	object.Position = UDim2.fromScale(x, y)
	object.Size = UDim2.fromScale(width, height)
end

local function label(parent: Instance, name: string, value: string, size: number, color: Color3): TextLabel
	local item = Style.Text(parent, name, size, color)
	item.Text = value
	return item
end

local function squareArt(parent: Instance, card: CardView.CardInfo): Frame
	local item = CardView.CreatePortrait(card)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = item
	item.Parent = parent
	return item
end

local function reduced(): boolean
	return Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true
end

function TowerView.new(parent: Instance, callbacks: Callbacks)
	local root = Theme.MakeFrame(parent, "Tower", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	local gate = TowerGateView.new(root, callbacks)
	local build = Theme.MakeFrame(root, "Build", nil, 0)
	build.Size = UDim2.fromScale(1, 1)
	build.Visible = false

	-- Header: BATTLE TOWER / FLOOR N / timer -------------------------------------------------
	local header = label(build, "Header", "BATTLE TOWER", 24, C.white)
	rect(header, 0.3, 0.025, 0.4, 0.045)
	local title = label(build, "Floor", "", 52, C.white)
	rect(title, 0.25, 0.065, 0.5, 0.075)
	local timer = label(build, "Timer", "", 60, C.white)
	rect(timer, 0.4, 0.14, 0.2, 0.08)
	local timerStroke = timer:FindFirstChildOfClass("UIStroke") :: UIStroke
	timerStroke.Color = TIMER_STROKE

	-- Centre card ------------------------------------------------------------------------------
	local stage = Theme.MakeFrame(build, "Card", nil, 0)
	stage.AnchorPoint = Vector2.new(0.5, 0.5)
	stage.Position = UDim2.fromScale(0.5, 0.40)
	stage.Size = UDim2.fromScale(0.26, 0.26)
	stage.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local stageScale = Instance.new("UIScale")
	stageScale.Parent = stage
	local mount = Theme.MakeFrame(stage, "Mount", nil, 0)
	mount.Size = UDim2.fromScale(1, 1)
	local blank = Instance.new("Frame") -- the empty white card before the first roll
	blank.Name = "Blank"
	blank.Size = UDim2.fromScale(1, 1)
	blank.BackgroundColor3 = C.white
	blank.Parent = stage
	PopupKit.corner(blank, 14)
	PopupKit.stroke(blank, 4)
	PopupKit.gradient(blank, C.white, Color3.fromRGB(196, 206, 228), 90)
	local streak = Theme.MakeFrame(stage, "Streak", C.white, 0)
	streak.Size = UDim2.fromScale(0.2, 1)
	streak.BackgroundTransparency = 1
	streak.ZIndex = 6
	local flash = Theme.MakeFrame(stage, "Flash", C.white, 14)
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundTransparency = 1
	flash.ZIndex = 7
	local art: RarityCard.View? = nil
	local artId: string? = nil

	local function setArt(card: CardView.CardInfo?, rolling: boolean)
		blank.Visible = card == nil
		if not card then
			if art then
				art.Destroy()
				art = nil
			end
			artId = nil
			return
		end
		if artId ~= card.id or not art then
			if art then
				art.SetCard(card)
			else
				art = RarityCard.new(mount, card)
			end
			artId = card.id
		end
		local view = art :: RarityCard.View
		view.root.Position = UDim2.fromScale(0, 0)
		if rolling then
			view.Stop()
		else
			view.Play()
		end
	end

	-- Five slots in one row --------------------------------------------------------------------
	local row = Theme.MakeFrame(build, "Slots", nil, 0)
	row.AnchorPoint = Vector2.new(0.5, 0)
	rect(row, 0.5, 0.585, 0.46, 0.17)
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.Padding = UDim.new(0.012, 0)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = row
	local flights = Theme.MakeFrame(build, "Flights", nil, 0)
	flights.Size = UDim2.fromScale(1, 1)
	flights.ZIndex = 20

	local latest: Build? = nil
	local landed = false -- the rolled card has landed: slots can be picked
	local slots: { [string]: Slot } = {}
	for i, category in Categories do
		local button = Instance.new("TextButton")
		button.Name = category.id
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundTransparency = 1
		button.Size = UDim2.fromScale(0.19, 1)
		button.LayoutOrder = i
		button.Parent = row
		local box = Instance.new("Frame")
		box.Name = "Box"
		box.AnchorPoint = Vector2.new(0.5, 0)
		box.Position = UDim2.fromScale(0.5, 0)
		box.Size = UDim2.fromScale(0.56, 0.56)
		box.SizeConstraint = Enum.SizeConstraint.RelativeYY
		box.BackgroundColor3 = SLOT_FILL
		box.Parent = button
		PopupKit.corner(box, 8)
		PopupKit.stroke(box, 3)
		local plus = label(box, "Plus", "+", 40, C.white)
		plus.Size = UDim2.fromScale(1, 1)
		local slotFlash = Theme.MakeFrame(box, "Flash", C.white, 8)
		slotFlash.Size = UDim2.fromScale(1, 1)
		slotFlash.BackgroundTransparency = 1
		slotFlash.ZIndex = 5
		local nameLine = Theme.MakeFrame(button, "NameLine", nil, 0)
		rect(nameLine, 0, 0.6, 1, 0.2)
		local nameLayout = Instance.new("UIListLayout")
		nameLayout.FillDirection = Enum.FillDirection.Horizontal
		nameLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		nameLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		nameLayout.Padding = UDim.new(0.03, 0)
		nameLayout.SortOrder = Enum.SortOrder.LayoutOrder
		nameLayout.Parent = nameLine
		local name =
			label(nameLine, "Text", if category.id == "ability" then "Abilities" else category.name, 18, C.white)
		name.AutomaticSize = Enum.AutomaticSize.X
		name.Size = UDim2.fromScale(0, 1)
		name.TextScaled = false
		name.TextSize = 16
		local icon = Art.Image(nameLine, category.id)
		icon.Size = UDim2.fromScale(1, 1)
		icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
		icon.LayoutOrder = 2
		local note = Style.Text(button, "Note", 13, NOTE_GREY, Style.LabelFont)
		rect(note, 0, 0.81, 1, 0.16)
		note.Text = "Please select"
		-- REVEAL ALL value, top-right of the box (small white outlined number).
		local value = label(box, "Value", "", 22, C.white)
		value.AnchorPoint = Vector2.new(1, 0)
		value.Position = UDim2.fromScale(1.08, -0.1)
		value.Size = UDim2.fromScale(0.62, 0.38)
		value.TextXAlignment = Enum.TextXAlignment.Right
		value.ZIndex = 6
		-- SEE BEST: gold outline and a "BEST!" tag above the box.
		local best = Instance.new("UIStroke")
		best.Name = "Best"
		best.Color = BEST_GOLD
		best.Thickness = 4
		best.Enabled = false
		best.Parent = box
		local bestTag = label(button, "BestTag", "BEST!", 20, BEST_GOLD)
		bestTag.AnchorPoint = Vector2.new(0.5, 1)
		bestTag.Position = UDim2.fromScale(0.5, -0.02)
		bestTag.Size = UDim2.fromScale(1.1, 0.24)
		bestTag.Visible = false
		bestTag.ZIndex = 6
		local slot: Slot = {
			button = button,
			box = box,
			plus = plus,
			note = note,
			name = name,
			value = value,
			best = best,
			bestTag = bestTag,
			flash = slotFlash,
		}
		slots[category.id] = slot
		button.Activated:Connect(function()
			local state = latest
			if state and landed and state.card and not state.slots[category.id] then
				landed = false -- one placement per roll
				callbacks.place(state.revision, state.card.id, category.id)
			end
		end)
	end
	-- Keep the name line readable: shrink the attribute name on small screens.
	local function fitNames()
		local height = row.AbsoluteSize.Y
		for _, slot in slots do
			slot.name.TextSize = math.clamp(math.floor(height * 0.15), 9, 20)
		end
	end
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitNames)

	-- Status line ------------------------------------------------------------------------------
	local status = label(build, "Status", "", 36, C.white)
	rect(status, 0.25, 0.77, 0.5, 0.06)

	-- Boss panel -------------------------------------------------------------------------------
	local bossPanel = Theme.MakeFrame(build, "Boss", nil, 0)
	rect(bossPanel, 0.76, 0.2, 0.16, 0.6)
	local bossContent = Theme.MakeFrame(bossPanel, "Content", nil, 0)
	bossContent.Size = UDim2.fromScale(1, 1)

	-- REVEAL ALL: the current card's five values under the big card.
	local strip = Theme.MakeFrame(build, "RevealedStats", nil, 0)
	strip.AnchorPoint = Vector2.new(0.5, 0)
	rect(strip, 0.5, 0.535, 0.3, 0.04)
	strip.Visible = false
	local stripLayout = Instance.new("UIListLayout")
	stripLayout.FillDirection = Enum.FillDirection.Horizontal
	stripLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	stripLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	stripLayout.Padding = UDim.new(0.02, 0)
	stripLayout.SortOrder = Enum.SortOrder.LayoutOrder
	stripLayout.Parent = strip
	local stripValues: { [string]: TextLabel } = {}
	for i, category in Categories do
		local icon = Art.Image(strip, category.id)
		icon.Size = UDim2.fromScale(1, 1)
		icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
		icon.LayoutOrder = i * 2 - 1
		local value = label(strip, category.id, "", 20, C.white)
		value.Size = UDim2.fromScale(0.1, 1)
		value.LayoutOrder = i * 2
		stripValues[category.id] = value
	end

	-- Tools row + ROLL ODDS ------------------------------------------------------------------
	local purchasing = false -- a tool prompt was requested and hasn't been answered yet
	local function pendingPurchase(): boolean
		return purchasing or Players.LocalPlayer:GetAttribute("PaidMatchPurchasePending") == true
	end
	local refreshTools: () -> ()
	local function buy(product: number, fire: (number) -> ())
		local state = latest
		if not state or pendingPurchase() or product <= 0 then
			return
		end
		purchasing = true
		refreshTools()
		fire(state.revision)
		-- If the server refused before opening a prompt, no result comes back: unlock.
		task.delay(5, function()
			if purchasing and Players.LocalPlayer:GetAttribute("PaidMatchPurchasePending") ~= true then
				purchasing = false
				refreshTools()
			end
		end)
	end
	local tools = Theme.MakeFrame(build, "Tools", nil, 0)
	tools.AnchorPoint = Vector2.new(0.5, 1)
	tools.Position = UDim2.new(0.5, 0, 1, -10)
	tools.Size = UDim2.fromScale(0.44, 0.085)
	local toolsLimit = Instance.new("UISizeConstraint")
	toolsLimit.MinSize = Vector2.new(320, 46)
	toolsLimit.Parent = tools
	local reveal = PopupKit.chunky(tools, "RevealAll", "REVEAL ALL", LAVENDER, 22, HOVER, function()
		local state = latest
		if state and state.card and not state.revealed then
			buy(Tools.TowerRevealProductId, callbacks.revealAll)
		end
	end)
	reveal.hitbox.AnchorPoint = Vector2.new(0, 0.5)
	rect(reveal.hitbox, 0, 0.55, 0.29, 0.8)
	local revealPrice = PopupKit.priceBadge(reveal, Tools.TowerRevealPrice)
	local reroll = PopupKit.chunky(tools, "Reroll", "REROLL", PopupKit.GREEN, 30, HOVER, function()
		local state = latest
		if state and landed and state.card and state.canReroll then
			buy(Tools.TowerRerollProductId, callbacks.reroll)
		end
	end)
	reroll.hitbox.AnchorPoint = Vector2.new(0.5, 0.5)
	rect(reroll.hitbox, 0.5, 0.5, 0.36, 1)
	local rerollPrice = PopupKit.priceBadge(reroll, Tools.TowerRerollPrice)
	local seeBest = PopupKit.chunky(tools, "SeeBest", "SEE BEST", PopupKit.YELLOW, 22, HOVER, function()
		local state = latest
		if state and landed and state.card and not state.best then
			buy(Tools.TowerSeeBestProductId, callbacks.seeBest)
		end
	end)
	seeBest.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	rect(seeBest.hitbox, 1, 0.55, 0.29, 0.8)
	local seeBestPrice = PopupKit.priceBadge(seeBest, Tools.TowerSeeBestPrice)
	-- A saved free retry (from a purchase that couldn't apply) shows FREE instead of the price.
	local function refreshPrices()
		local me = Players.LocalPlayer
		for _, entry in
			{
				{ revealPrice, "towerReveal", Tools.TowerRevealPrice },
				{ rerollPrice, "towerReroll", Tools.TowerRerollPrice },
				{ seeBestPrice, "towerSeeBest", Tools.TowerSeeBestPrice },
			}
		do
			local badge = entry[1] :: TextLabel
			badge.Text = if FreeRetries.Count(me, entry[2] :: string) > 0 then "FREE" else "R$" .. entry[3]
		end
	end
	refreshPrices()
	FreeRetries.Changed(Players.LocalPlayer):Connect(refreshPrices)
	-- A product id of 0 means the tool isn't on sale yet.
	for _, tool in
		{
			{ reveal, Tools.TowerRevealProductId },
			{ reroll, Tools.TowerRerollProductId },
			{ seeBest, Tools.TowerSeeBestProductId },
		}
	do
		if (tool[2] :: number) <= 0 then
			(tool[1] :: PopupKit.Chunky).SetText("UNAVAILABLE")
		end
	end

	-- ROLL CHANCES panel (free): each rarity's share of the floor's unused pool.
	local oddsPanel = Theme.MakeFrame(build, "RollChances", Color3.fromHex("0B1030"), 8)
	oddsPanel.AnchorPoint = Vector2.new(1, 0)
	oddsPanel.Position = UDim2.new(1, -10, 0, 106)
	oddsPanel.Size = UDim2.fromOffset(230, 196)
	oddsPanel.BackgroundTransparency = 0.08
	oddsPanel.Visible = false
	oddsPanel.ZIndex = 15
	PopupKit.stroke(oddsPanel, 3)
	local oddsHeader = Theme.MakeFrame(oddsPanel, "Header", C.blue, 8)
	oddsHeader.Size = UDim2.new(1, 0, 0, 38)
	oddsHeader.ZIndex = 16
	PopupKit.gradient(oddsHeader, C.blueLight, C.blue, 90)
	local oddsTitle = label(oddsHeader, "Title", "ROLL CHANCES", 22, C.white)
	oddsTitle.Position = UDim2.fromOffset(10, 4)
	oddsTitle.Size = UDim2.new(1, -56, 1, -8)
	oddsTitle.TextXAlignment = Enum.TextXAlignment.Left
	oddsTitle.ZIndex = 17
	local oddsRows: { [string]: TextLabel } = {}
	for i, id in Rarity.Order do
		local info = Rarity.Get(id)
		local name = label(oddsPanel, id, info.name, 20, info.color)
		name.Position = UDim2.fromOffset(12, 44 + (i - 1) * 30)
		name.Size = UDim2.new(0.6, -12, 0, 26)
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.ZIndex = 16
		local chance = label(oddsPanel, id .. "Chance", "", 20, info.color)
		chance.AnchorPoint = Vector2.new(1, 0)
		chance.Position = UDim2.new(1, -12, 0, 44 + (i - 1) * 30)
		chance.Size = UDim2.new(0.4, 0, 0, 26)
		chance.TextXAlignment = Enum.TextXAlignment.Right
		chance.ZIndex = 16
		oddsRows[id] = chance
	end
	local oddsNote = Style.Text(oddsPanel, "Note", 13, NOTE_GREY, Style.LabelFont)
	oddsNote.Position = UDim2.new(0, 10, 1, -30)
	oddsNote.Size = UDim2.new(1, -20, 0, 22)
	oddsNote.Text = "Odds for your next roll or reroll"
	oddsNote.ZIndex = 16
	local closeOdds = PopupKit.chunky(oddsHeader, "Close", "X", PopupKit.RED, 20, HOVER, function()
		oddsPanel.Visible = false
	end)
	closeOdds.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	closeOdds.hitbox.Position = UDim2.new(1, -4, 0.5, 0)
	closeOdds.hitbox.Size = UDim2.fromOffset(32, 30)
	closeOdds.hitbox.ZIndex = 17
	local function showOdds(odds: { [string]: number }?)
		for id, chance in oddsRows do
			local share = if odds then odds[id] or 0 else 0
			chance.Text = string.format("%.1f%%", share * 100)
		end
	end
	local odds = PopupKit.chunky(build, "RollOdds", "ROLL ODDS", PopupKit.BLUE, 18, HOVER, function()
		oddsPanel.Visible = not oddsPanel.Visible
	end)
	odds.hitbox.AnchorPoint = Vector2.new(1, 0)
	odds.hitbox.Position = UDim2.new(1, -10, 0, 60)
	odds.hitbox.Size = UDim2.fromOffset(124, 40)

	-- Shared purchase dim while the Roblox prompt is open.
	local dim = Theme.MakeFrame(build, "PurchaseShade", C.navy, 0)
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundTransparency = 0.33
	dim.Active = true
	dim.Visible = false
	dim.ZIndex = 30

	local quit = Style.Button(build, "Quit", "LEAVE", "red", callbacks.leave)
	quit.button.AnchorPoint = Vector2.new(1, 0)
	quit.button.Position = UDim2.new(1, -10, 0, 7)
	quit.button.Size = UDim2.fromOffset(96, 44)

	-- State ------------------------------------------------------------------------------------
	local activeFloor = 0
	local activeBoss: Boss? = nil
	local shownRevision: number? = nil
	local rollStamp = 0
	local firstRollOfFloor = true
	local lastTick = -1
	local ticking: RBXScriptConnection? = nil

	local function showBoss(boss: Boss?)
		bossContent:ClearAllChildren()
		bossPanel.Visible = boss ~= nil
		if not boss then
			return
		end
		local tag = label(bossContent, "Tag", "BOSS", 26, C.red)
		rect(tag, 0, 0, 1, 0.07)
		local face = squareArt(bossContent, boss.card)
		face.AnchorPoint = Vector2.new(0.5, 0)
		rect(face, 0.5, 0.075, 0.9, 0.33)
		local name = label(bossContent, "Name", boss.card.name, 20, C.white)
		rect(name, 0, 0.4, 1, 0.05)
		local series = Style.Text(bossContent, "Series", 13, NOTE_GREY, Style.LabelFont)
		rect(series, 0, 0.45, 1, 0.035)
		series.Text = boss.card.anime
		local rarity = Style.Text(bossContent, "Rarity", 14, CardView.GetRarityColor(boss.card.rarity), Style.LabelFont)
		rect(rarity, 0, 0.485, 1, 0.035)
		rarity.Text = string.upper(boss.card.rarity)
		for index, category in Categories do
			local y = 0.535 + (index - 1) * 0.07
			local icon = Art.Image(bossContent, category.id)
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.fromScale(0, y + 0.03)
			icon.Size = UDim2.fromScale(0.055, 0.055)
			icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
			local stat = Style.Text(bossContent, category.id, 20, C.white, nil, Enum.TextXAlignment.Left)
			rect(stat, 0.2, y, 0.6, 0.06)
			stat.Text = if category.id == "ability" then "Abilities" else category.name
			local value = Style.Text(bossContent, category.id .. "Value", 20, C.yellow, nil, Enum.TextXAlignment.Right)
			rect(value, 0.7, y, 0.3, 0.06)
			value.Text = tostring(boss.stats[category.id])
		end
		local avg = label(bossContent, "Average", ("AVG %.1f"):format(boss.average), 26, C.yellow)
		rect(avg, 0, 0.9, 1, 0.08)
	end

	local function stopTimer()
		if ticking then
			ticking:Disconnect()
			ticking = nil
		end
		timer.Text = ""
		lastTick = -1
	end

	local function startTimer(state: Build)
		stopTimer()
		if not state.card then
			return
		end
		ticking = RunService.RenderStepped:Connect(function()
			local seconds = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
			if seconds == lastTick then
				return
			end
			lastTick = seconds
			timer.Text = tostring(seconds)
			timer.TextColor3 = if seconds <= 5 then TIMER_RED else C.white
			timerStroke.Color = if seconds <= 5 then C.white else TIMER_STROKE
			if not reduced() then
				Style.Pop(timer, 1.12)
			end
		end)
	end

	-- Each tool greys out when it can't be used right now (or isn't on sale).
	function refreshTools()
		local state = latest
		local open = state ~= nil and state.card ~= nil and not pendingPurchase()
		local ready = open and landed
		reveal.SetEnabled(open and not (state :: Build).revealed and Tools.TowerRevealProductId > 0)
		reroll.SetEnabled(ready and (state :: Build).canReroll == true and Tools.TowerRerollProductId > 0)
		seeBest.SetEnabled(ready and (state :: Build).best == nil and Tools.TowerSeeBestProductId > 0)
		dim.Visible = Players.LocalPlayer:GetAttribute("PaidMatchPurchasePending") == true
	end
	Players.LocalPlayer:GetAttributeChangedSignal("PaidMatchPurchasePending"):Connect(refreshTools)

	-- REVEAL ALL numbers: next to each slot (the placed card's value, or what the current card
	-- would score there) and under the big card.
	local function refreshRevealed(state: Build)
		local stats = state.stats
		local current = state.card
		local currentStats = if stats and current and landed then stats[current.id] else nil
		strip.Visible = currentStats ~= nil
		for _, category in Categories do
			stripValues[category.id].Text = if currentStats then tostring(currentStats[category.id]) else ""
			local slot = slots[category.id]
			local assigned = state.slots[category.id]
			local source = if assigned and stats then stats[assigned.id] else currentStats
			slot.value.Text = if source then tostring(source[category.id]) else ""
			slot.value.TextTransparency = if assigned then 0 else 0.3
		end
	end

	-- SEE BEST: gold outline + pulsing "BEST!" on one free slot, for the current card only.
	local bestPulse: Tween? = nil
	local function refreshBest(state: Build)
		local best = if state.card and landed then state.best else nil
		if bestPulse then
			bestPulse:Cancel()
			bestPulse = nil
		end
		for _, category in Categories do
			local slot = slots[category.id]
			local on = best == category.id
			slot.best.Enabled = on
			slot.bestTag.Visible = on
			slot.best.Transparency = 0
			if on and not reduced() then
				bestPulse = game:GetService("TweenService"):Create(
					slot.best,
					TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Transparency = 0.6 }
				);
				(bestPulse :: Tween):Play()
			end
		end
	end

	local function refreshSlots(state: Build, previous: Build?)
		for _, category in Categories do
			local slot = slots[category.id]
			local assigned = state.slots[category.id]
			local available = assigned == nil and state.card ~= nil and landed
			slot.box.BackgroundColor3 = if available then SLOT_FILL else SLOT_FILL:Lerp(Color3.new(0, 0, 0), 0.35)
			slot.plus.Visible = assigned == nil
			slot.plus.TextTransparency = if available then 0 else 0.5
			slot.button.Active = available
			slot.note.Text = if assigned then assigned.name else "Please select"
			slot.note.TextColor3 = if assigned then C.white else NOTE_GREY
			if assigned and slot.cardId ~= assigned.id then
				if slot.portrait then
					slot.portrait:Destroy()
				end
				local portrait = CardView.CreatePortrait(assigned)
				portrait.Size = UDim2.fromScale(1, 1)
				portrait.ZIndex = 3
				portrait.Parent = slot.box
				slot.portrait, slot.cardId = portrait, assigned.id
				local newlyPlaced = previous ~= nil and not previous.slots[category.id]
				if newlyPlaced then
					ArenaAudio.Play("assign")
					if not reduced() then
						-- A copy flies from the centre card into the slot, then the slot fills.
						portrait.Visible = false
						BuildMotion.Fly(flights, assigned, stage, slot.box, function()
							if portrait.Parent then
								portrait.Visible = true
								slot.flash.BackgroundTransparency = 0.61
								PopupKit.tween(slot.flash, 0.4, { BackgroundTransparency = 1 })
							end
						end)
					end
				end
			elseif not assigned and slot.portrait then
				slot.portrait:Destroy()
				slot.portrait, slot.cardId = nil, nil
			end
		end
	end

	-- The roll: GET READY (first roll of a floor), then ROLLING… through random portraits that
	-- slow down and land on the server's card with a pop and a flash.
	local function playRoll(state: Build)
		rollStamp += 1
		local stamp = rollStamp
		local card = state.card :: CardView.CardInfo
		local function land()
			if stamp ~= rollStamp then
				return
			end
			setArt(card, false)
			landed = true
			status.Text = "YOU ROLLED " .. string.upper(card.name)
			BuildMotion.Land(stageScale, flash, if reduced() then 1.05 else 1.12)
			refreshSlots(state, nil)
			refreshTools()
			refreshRevealed(state)
			refreshBest(state)
		end
		landed = false
		refreshSlots(state, nil)
		refreshTools()
		refreshRevealed(state)
		refreshBest(state)
		local pool = PublicCards.Read()
		if reduced() or not pool or #pool.cards == 0 then
			land()
			return
		end
		task.spawn(function()
			if firstRollOfFloor then
				firstRollOfFloor = false
				setArt(nil, false)
				status.Text = "GET READY!"
				task.wait(GET_READY_SECONDS)
				if stamp ~= rollStamp then
					return
				end
			end
			status.Text = "ROLLING…"
			local random = Random.new()
			local endsAt = os.clock() + SPIN_SECONDS
			while stamp == rollStamp and os.clock() < endsAt do
				setArt(pool.cards[random:NextInteger(1, #pool.cards)], true)
				if art then
					BuildMotion.SpinStep(art, streak)
				end
				task.wait(BuildMotion.SpinInterval(endsAt - os.clock()))
			end
			land()
		end)
	end

	local function showBuildChrome(visible: boolean)
		build.Visible = visible
		bossPanel.Visible = visible and activeBoss ~= nil
		if not visible then
			rollStamp += 1
			stopTimer()
			flights:ClearAllChildren()
			oddsPanel.Visible = false
		end
	end

	local function resetFloor()
		shownRevision, latest, landed = nil, nil, false
		firstRollOfFloor = true
		setArt(nil, false)
		for _, slot in slots do
			if slot.portrait then
				slot.portrait:Destroy()
			end
			slot.portrait, slot.cardId = nil, nil
		end
	end

	local function showPreview(state: { [string]: any })
		resetFloor()
		showBuildChrome(false)
		gate.ShowPreview(state.floor, state.completed, if state.boss then state.boss.card.name else nil, state.complete)
	end

	local function showReady(state: { [string]: any })
		resetFloor()
		activeFloor, activeBoss = state.floor, state.boss
		title.Text = "FLOOR " .. activeFloor
		showBoss(activeBoss)
		showBuildChrome(false)
		gate.ShowReady(state.floor, state.completed, state.endsAt)
	end

	local function showBuild(state: Build)
		local previous = latest
		latest = state
		gate.ShowBuild()
		showBuildChrome(true)
		fitNames()
		startTimer(state)
		showOdds(state.odds)
		if state.card and shownRevision ~= state.revision then
			-- A new card (a new round or a reroll): play the roll.
			shownRevision = state.revision
			refreshSlots(state, previous)
			playRoll(state)
			return
		end
		shownRevision = state.revision
		if not state.card then
			-- Between rolls (the card just went into its slot) the centre stays empty; once all
			-- five are placed the server hands off to the showdown after a short beat.
			rollStamp += 1
			landed = false
			setArt(nil, false)
			blank.Visible = false
			local filled = 0
			for _ in state.slots do
				filled += 1
			end
			status.Text = if filled >= #Categories then "READY TO FIGHT!" else ""
		end
		refreshSlots(state, previous)
		refreshTools()
		refreshRevealed(state)
		refreshBest(state)
	end

	local function rootHidden()
		showBuildChrome(false)
		gate.Hide()
	end

	return {
		root = root,
		ShowPreview = showPreview,
		ShowReady = showReady,
		ShowBuild = showBuild,
		Hide = rootHidden,
		SetSkipLabel = gate.SetSkip,
		-- The checkout answered a tool purchase (applied, declined, fallback or rejected).
		PurchaseResult = function()
			purchasing = false
			refreshTools()
		end,
	}
end

return TowerView
