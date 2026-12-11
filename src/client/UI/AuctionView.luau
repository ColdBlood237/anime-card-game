--!strict
-- The auction HUD renders the current server snapshot and sends bid/pass requests.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local ArenaAudio = require(script.Parent.ArenaAudio)
local AuctionActions = require(script.Parent.AuctionActions)
local ToolRules = require(ReplicatedStorage.Shared.MatchTools)
local OfferSlot = require(script.Parent.OfferSlot)
local Rarity = require(ReplicatedStorage.Shared.Rarity)
local RarityCard = require(script.Parent.RarityCard)
local PurchaseView = require(script.Parent.PurchaseView)
local Style = require(script.Parent.Style)
local PaidPickView = require(script.Parent.PaidPickView)
local Theme = require(script.Parent.Theme)
local UniverseView = require(script.Parent.UniverseView)

type Kind = ToolRules.PaidAuctionKind
local player = Players.LocalPlayer
local frame, rect, money = Theme.MakeFrame, Theme.SetRect, Theme.FormatMoney
local C = Style.Colors

export type Callbacks = {
	onBid: (number) -> (),
	onPass: () -> (),
	onPaidAuctionRequest: (PaidPickView.Request) -> (),
}
type PlayerState = PurchaseView.PlayerCards & { passed: boolean?, maxBid: number?, used: { [string]: boolean }? }
type UniverseHeader = { universeId: string?, universeName: string? }
type Snapshot = UniverseHeader & {
	card: RarityCard.Card,
	players: { PlayerState },
	cardIndex: number,
	cardCount: number,
}
export type BiddingState = Snapshot & {
	highestBid: number,
	highestBidderUserId: number?,
	highestBidderName: string?,
	endsAt: number,
	paidAction: PaidPickView.Exchange?,
	stealTooLate: boolean?,
}
export type SoldState = Snapshot & {
	winnerUserId: number?,
	winnerName: string?,
	price: number?,
	automatic: boolean?,
	complete: boolean?,
}
export type SummaryState = { players: { PlayerState }, buildStartsAt: number }
export type View = {
	root: Frame,
	ShowBidding: (BiddingState, () -> boolean) -> (),
	ShowSold: (SoldState) -> (),
	BeginTransition: (SummaryState, number) -> (),
	SetControlsExit: (number, number) -> (),
	SetRailsVisible: (boolean) -> (),
	GetCardSlot: (number, string) -> Frame?,
	PaidAuctionPurchaseResult: (kind: Kind, status: string, message: string?) -> (),
}

local AuctionView = {}

local function label(parent: Instance, name: string, tint: Color3, size: number, left: boolean?): TextLabel
	return Style.Text(
		parent,
		name,
		size,
		tint,
		if size >= 22 then Style.TitleFont else Style.LabelFont,
		if left then Enum.TextXAlignment.Left else nil
	)
end

function AuctionView.new(parent: Instance, callbacks: Callbacks): View
	local root = frame(parent, "Auction", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	local universeHeader = Style.Panel(root, "UniverseHeader", C.blue, C.navySoft, 9)
	universeHeader.ZIndex = 3
	universeHeader.Visible = false
	local universeLogo = Instance.new("ImageLabel")
	universeLogo.Name = "UniverseLogo"
	universeLogo.BackgroundTransparency = 1
	universeLogo.ZIndex = 4
	universeLogo.Parent = universeHeader
	local universeName = label(universeHeader, "UniverseName", C.white, 23)
	universeName.ZIndex = 4

	local function setUniverse(state: UniverseHeader)
		universeHeader.Visible = state.universeName ~= nil
		universeName.Text = string.upper(state.universeName or "")
		universeLogo.Visible = state.universeId ~= nil and UniverseView.SetTitleImage(universeLogo, state.universeId)
	end

	local function placeUniverseHeader(viewWidth: number, panelWidth: number, panelTop: number, short: boolean)
		local h = if short then 23 else 30
		-- Center the universe strip above the lot, clear of Quit on narrow screens.
		local w = math.max(1, math.min(panelWidth, viewWidth - 2 * 134))
		local imageH = h - 4
		local imageW = math.floor(imageH * UniverseView.TitleRectSize.X / UniverseView.TitleRectSize.Y)
		local inset = if universeLogo.Visible then imageW + 12 else 6
		rect(universeHeader, (viewWidth - w) / 2, math.max(4, panelTop - h - 4), w, h)
		rect(universeLogo, 6, 2, imageW, imageH)
		rect(universeName, inset, 2, w - inset - 6, h - 4)
	end

	local lotPill = Style.Panel(root, "LotPill", C.yellow, C.yellowDark, 99)
	local lot = label(lotPill, "LotNumber", C.navy, 17)
	lot.Size = UDim2.fromScale(1, 1)
	local lotStroke = lot:FindFirstChildOfClass("UIStroke")
	if lotStroke then
		lotStroke.Enabled = false
	end
	local edgeFlash = frame(root, "LegendaryFlash", nil, 0)
	edgeFlash.Size = UDim2.fromScale(1, 1)
	local edgeStroke = Theme.AddStroke(edgeFlash, 22, Rarity.Details.legendary.light, 1)
	edgeStroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local flash = OfferSlot.Image(root, "glow")
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.ImageTransparency = 1

	local hero = frame(root, "LotCard", nil, 0)
	hero.AnchorPoint = Vector2.new(0.5, 0.5)
	hero.ZIndex = 5
	hero.Visible = false
	local flightScale = Instance.new("UIScale")
	flightScale.Parent = hero
	local canvas = Instance.new("CanvasGroup")
	canvas.Name = "CardEffects"
	canvas.BackgroundTransparency = 1
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.Parent = hero
	local bumpLayer = frame(canvas, "BidMotion", nil, 0)
	bumpLayer.Size = UDim2.fromScale(1, 1)
	bumpLayer.AnchorPoint = Vector2.new(0.5, 0.5)
	bumpLayer.Position = UDim2.fromScale(0.5, 0.5)
	local bumpScale = Instance.new("UIScale")
	bumpScale.Parent = bumpLayer
	local cardMount = frame(bumpLayer, "CardMount", nil, 0)
	cardMount.Size = UDim2.fromScale(1 / 1.36, 1 / 1.36)
	cardMount.AnchorPoint = Vector2.new(0.5, 0.5)
	cardMount.Position = UDim2.fromScale(0.5, 0.5)
	local entryScale = Instance.new("UIScale")
	entryScale.Parent = cardMount

	local bidCaption = label(root, "BidCaption", C.white, 18)
	local amount = label(root, "BidAmount", C.yellow, 60)
	local statusBar = Style.Panel(root, "LeaderPill", C.navySoft, C.navy, 99)
	local statusFill = statusBar:FindFirstChildOfClass("UIGradient") :: UIGradient
	local status = label(statusBar, "Leader", C.white, 22)
	status.Position = UDim2.fromOffset(7, 1)
	status.Size = UDim2.new(1, -14, 1, -2)
	local timerTrack = Style.Panel(root, "TimeTrack", C.navy, nil, 99)
	timerTrack.ClipsDescendants = true
	local timerFill = frame(timerTrack, "TimeRemaining", C.yellow, 99)
	local timer = label(timerTrack, "Seconds", C.white, 21)
	timer.Size = UDim2.fromScale(1, 1)
	timer.ZIndex = 2
	local stamp = Style.Text(root, "Stamp", 80, C.yellow)
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Rotation = -8
	stamp.ZIndex = 9
	stamp.Visible = false

	local picker: PaidPickView.View
	local swapReason: string? = nil
	local stealReason: string? = nil
	local actions = AuctionActions.new(root, {
		onBid = callbacks.onBid,
		onPass = callbacks.onPass,
		onPick = function(kind)
			picker.Toggle(kind)
		end,
	})
	local function updatePaidActions(mode: Kind?)
		if player:GetAttribute("PaidMatchPurchasePending") then
			actions.SetPaidAction(mode, "A purchase is pending.", "A purchase is pending.")
		else
			actions.SetPaidAction(mode, swapReason, stealReason)
		end
	end

	local popup = Style.Panel(root, "PurchasePanel", C.navySoft, C.navy, 14)
	local teams = PurchaseView.new(root)
	picker = PaidPickView.new(root, teams.GetCardSlot, callbacks.onPaidAuctionRequest, updatePaidActions)
	local pendingChanged = player:GetAttributeChangedSignal("PaidMatchPurchasePending"):Connect(function()
		updatePaidActions(picker.GetMode())
	end)
	root.Destroying:Connect(function()
		pendingChanged:Disconnect()
	end)
	popup.ZIndex = 7
	teams.root.ZIndex = 8
	local ending, compact, showCards = false, false, false
	local railsVisible = true
	local exitGroup: CanvasGroup? = nil
	local controls = { bidCaption, amount, statusBar, timerTrack, actions.root }
	local toggle: Style.Button
	local nextTeam: Style.Button
	local function showTeams()
		teams.root.Visible = if ending then railsVisible else not compact or showCards
		popup.Visible = compact and (if ending then railsVisible else showCards)
		teams.root.ZIndex = if popup.Visible then 8 else 3
		toggle.label.Text = if showCards and compact then "HIDE CARDS" else "CARDS WON"
		local atBottom = compact and showCards
		toggle.button.AnchorPoint = Vector2.new(0, if atBottom then 1 else 0)
		toggle.button.Position = if atBottom then UDim2.new(0, 8, 1, -6) else UDim2.fromOffset(8, 53)
		local rivalAtBottom = not compact or atBottom
		nextTeam.button.AnchorPoint = Vector2.new(1, if rivalAtBottom then 1 else 0)
		nextTeam.button.Position = if rivalAtBottom then UDim2.new(1, -8, 1, -6) else UDim2.new(1, -8, 0, 53)
	end
	toggle = Style.Button(root, "CardsWon", "CARDS WON", "purple", function()
		showCards = not showCards
		showTeams()
	end)
	toggle.button.ZIndex = 9
	for _, child in toggle.button:GetChildren() do
		if child:IsA("GuiObject") then
			child.ZIndex = 10
		end
	end

	local otherIndex = 1
	local lastPlayers: { PlayerState } = {}
	local currentLeader: number? = nil
	local setPlayers: ({ PlayerState }, number?) -> PlayerState?
	nextTeam = Style.Button(root, "NextTeam", "NEXT RIVAL", "blue", function()
		otherIndex = otherIndex % math.max(1, #lastPlayers - 1) + 1
		setPlayers(lastPlayers, currentLeader)
	end)
	nextTeam.button.AnchorPoint = Vector2.new(1, 1)
	nextTeam.button.Position = UDim2.new(1, -8, 1, -8)
	nextTeam.button.Size = UDim2.fromOffset(104, 44)
	nextTeam.button.Visible = false
	nextTeam.button.ZIndex = 10
	for _, child in nextTeam.button:GetChildren() do
		if child:IsA("GuiObject") then
			child.ZIndex = 11
		end
	end

	local cardView: RarityCard.View? = nil
	local currentId: string? = nil
	local currentLot: number? = nil
	local lastBid = 0
	local cardSize = 1
	local flying = false
	local transition = 0
	local motions: { Tween } = {}
	local bumpTween: Tween? = nil
	local arrival: Frame? = nil
	local function motion(item: Instance, info: TweenInfo, goal: { [string]: any }): Tween
		local tween = TweenService:Create(item, info, goal)
		table.insert(motions, tween)
		tween:Play()
		return tween
	end

	local function stopTransition()
		transition += 1
		for _, tween in motions do
			tween:Cancel()
		end
		table.clear(motions)
		if bumpTween then
			bumpTween:Cancel()
			bumpTween = nil
		end
		if arrival then
			arrival:Destroy()
			arrival = nil
		end
		flying = false
		flightScale.Scale, bumpScale.Scale, entryScale.Scale = 1, 1, 1
		cardMount.Rotation = 0
		canvas.GroupTransparency = 0
		flash.ImageTransparency, edgeStroke.Transparency = 1, 1
	end

	local function clearCard()
		stopTransition()
		local view = cardView
		if view then
			view.Destroy()
			cardView = nil
		end
		currentId, currentLot, lastBid = nil, nil, 0
		hero.Visible, stamp.Visible = false, false
	end

	local function reduced(): boolean
		return player:GetAttribute("ReduceArenaEffects") == true
	end

	local function layout()
		local v = root.AbsoluteSize
		if v.X < 1 or v.Y < 1 then
			return
		end
		lotPill.Visible = not ending
		local short = v.Y < 420
		local wideRails = v.X >= 940 and v.Y >= 475
		local narrowRails = not wideRails and not short and v.X >= 600 and v.X > v.Y
		compact = not wideRails and not narrowRails
		local margin = if short then 6 else 12
		local touch = UserInputService.TouchEnabled
		local inset = if touch and v.X <= v.Y and v.Y >= 540 then 76 else margin
		local sideInset = if wideRails then 120 elseif narrowRails then 112 elseif touch and v.X > v.Y then 84 else margin
		local ay = actions.Layout(v, sideInset, inset)
		toggle.button.Visible = compact and not ending
		toggle.button.Size = UDim2.fromOffset(if short then 96 else 106, 44)
		if wideRails or narrowRails then
			teams.PlaceRails(v.X, v.Y - 56, narrowRails)
		else
			-- A shorter landscape viewport fits larger portraits by keeping the list between the top controls.
			local betweenControls = v.Y < 310 and v.X >= 480
			local top = if betweenControls then 8 else 56
			local width = math.min(v.X - (if betweenControls then 208 else 28), 520)
			local height = math.min(PurchaseView.RowsHeight, math.max(1, v.Y - top - 58))
			local y = math.clamp(ay - height - 8, top, math.max(top, v.Y - height - 58))
			rect(popup, (v.X - width) / 2 - 4, y - 4, width + 8, height + 8)
			teams.PlaceRows((v.X - width) / 2, y, width, height)
		end

		local sideBySide = short and v.X > v.Y
		local inlineHeader = sideBySide and v.X >= 500 and universeHeader.Visible
		local headerSpace = if universeHeader.Visible and not inlineHeader then (if short then 29 else 39) else 5
		local lotH = if short then 16 else 23
		local headingH = if inlineHeader then 23 else lotH
		local compactInfo = v.Y < 650
		local captionH = if compactInfo then 13 else 18
		local amountH = if short then 24 elseif compactInfo then 31 else 44
		local leaderH = if compactInfo then 19 else 28
		local timerH = if compactInfo then 17 else 24
		local stackH = if sideBySide then 0 else captionH + amountH + leaderH + timerH + 12
		local horizontal = v.X - (if wideRails then 410 elseif narrowRails then 195 else 24)
		local available = ay - headerSpace - headingH - stackH - 12
		cardSize =
			math.max(1, math.floor(math.min(v.Y * (if short then 0.53 else 0.4), horizontal / 1.36, available / 1.36)))
		local outer = cardSize * 1.36
		local cardH = cardSize * 1.30
		local occupied = headingH + 5 + cardH + stackH + 4
		local top = math.max(headerSpace, math.min((v.Y - occupied) / 2, ay - occupied - 8))
		local cx = v.X / 2
		local cardY = top + headingH + 5 + cardH / 2
		local lotW = math.clamp(cardSize * 0.48, 77, 134)
		if inlineHeader then
			local width = math.min(v.X - 268, math.max(248, cardSize + 83))
			local universeW = width - lotW - 8
			placeUniverseHeader(v.X, universeW, top + headingH + 4, true)
			local x = cx - width / 2
			universeHeader.Position = UDim2.fromOffset(x, top)
			rect(lotPill, x + universeW + 8, top + (headingH - lotH) / 2, lotW, lotH)
		else
			placeUniverseHeader(v.X, math.max(220, cardSize), top, short)
			rect(lotPill, cx - lotW / 2, top, lotW, lotH)
		end
		if not flying then
			rect(hero, cx, cardY, outer, outer)
		end
		flash.Position = UDim2.fromOffset(cx, cardY)
		flash.Size = UDim2.fromOffset(outer * 1.35, outer * 1.35)
		stamp.Position = UDim2.fromOffset(cx, cardY)
		stamp.Size = UDim2.fromOffset(outer * 0.86, cardSize * 0.37)

		if sideBySide then
			local railInset = if narrowRails then 96 else 114
			local infoW = math.max(1, math.min(160, (v.X - outer) / 2 - railInset - 9))
			local leftX, rightX = cx - outer / 2 - infoW - 8, cx + outer / 2 + 8
			local y = math.min(cardY - 18, ay - 43)
			rect(bidCaption, leftX, y, infoW, captionH)
			rect(amount, leftX, y + captionH, infoW, amountH)
			rect(statusBar, rightX, y, infoW, leaderH)
			rect(timerTrack, rightX, y + leaderH + 5, infoW, timerH)
		else
			local y = top + headingH + 5 + cardH + 4
			local infoW = math.max(132, cardSize)
			local x = cx - infoW / 2
			rect(bidCaption, x, y, infoW, captionH)
			rect(amount, x, y + captionH, infoW, amountH)
			y += captionH + amountH
			rect(statusBar, x, y + 4, infoW, leaderH)
			rect(timerTrack, cx - cardSize / 2, y + leaderH + 10, cardSize, timerH)
		end
		showTeams()
	end
	local function resetTransition()
		if exitGroup then
			for _, control in controls do
				control.Parent = root
			end
			exitGroup:Destroy()
			exitGroup = nil
		end
		ending, railsVisible = false, true
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	root:GetPropertyChangedSignal("Visible"):Connect(function()
		if not root.Visible then
			resetTransition()
			showCards = false
			picker.Hide()
			actions.Lock()
			clearCard()
		end
	end)

	function setPlayers(states: { PlayerState }, leader: number?): PlayerState?
		lastPlayers, currentLeader = states, leader
		local me: PlayerState? = nil
		local rivals: { PlayerState } = {}
		for _, state in states do
			if state.userId == player.UserId then
				me = state
			else
				table.insert(rivals, state)
			end
		end
		otherIndex = math.clamp(otherIndex, 1, math.max(1, #rivals))
		nextTeam.button.Visible = not ending and #rivals > 1
		if #rivals > 1 then
			nextTeam.label.Text = string.format("RIVAL %d/%d", otherIndex, #rivals)
		end
		teams.SetPlayers(me, rivals[otherIndex], leader)
		return me
	end

	local function chooseRival(states: { PlayerState }, userId: number)
		local index = 0
		for _, side in states do
			if side.userId ~= player.UserId then
				index += 1
				if side.userId == userId then
					otherIndex = index
					return
				end
			end
		end
	end

	local function setLot(state: Snapshot, leader: number?, enter: boolean): (PlayerState?, boolean)
		resetTransition()
		setUniverse(state)
		local newLot = currentId ~= state.card.id or currentLot ~= state.cardIndex
		if newLot then
			clearCard()
			currentId, currentLot = state.card.id, state.cardIndex
			local card = RarityCard.new(cardMount, state.card)
			cardView = card
			hero.Visible = true
			card.Play()
		end
		layout()
		lot.Text = "LOT " .. state.cardIndex .. "/" .. state.cardCount
		if newLot and enter and not reduced() then
			entryScale.Scale = 0.6
			cardMount.Rotation = 8
			local info = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			motion(entryScale, info, { Scale = 1 })
			motion(cardMount, info, { Rotation = 0 })
			local kind = state.card.rarity
			if kind == "epic" or kind == "legendary" then
				flash.ImageColor3 = Rarity.Get(kind).color
				flash.ImageTransparency = 0.29
				motion(flash, TweenInfo.new(0.32), { ImageTransparency = 1 })
				if kind == "legendary" then
					edgeStroke.Transparency = 0.56
					motion(edgeStroke, TweenInfo.new(0.38), { Transparency = 1 })
				end
			end
		end
		return setPlayers(state.players, leader), newLot
	end

	local STATUS_COLORS: { [string]: { Color3 } } = {
		you = { C.green, C.greenDark },
		them = { Color3.fromRGB(255, 120, 110), C.redDark },
		quiet = { Color3.fromHex("596477"), Color3.fromHex("2E374A") },
	}
	local function setStatus(message: string, kind: string)
		local changed = status.Text ~= message
		status.Text = message
		local colors = STATUS_COLORS[kind]
		statusFill.Color = ColorSequence.new(colors[1], colors[2])
		if changed and not reduced() then
			Style.Pop(status, 0.94)
		end
	end

	local function exitLot(winnerId: number?, cardId: string)
		if reduced() then
			return
		end
		local token = transition
		task.delay(0.6, function()
			if token ~= transition or not root.Visible or reduced() then
				return
			end
			stamp.Visible = false
			local target = if winnerId then teams.GetCardSlot(winnerId, cardId) else nil
			local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			local tween: Tween
			if target then
				flying = true
				local center = target.AbsolutePosition - root.AbsolutePosition + target.AbsoluteSize / 2
				if not teams.root.Visible then
					local preview = target:Clone()
					preview.Name = "WinningSlot"
					preview.AnchorPoint = Vector2.new(0.5, 0.5)
					preview.Position = UDim2.fromOffset(center.X, center.Y)
					preview.Size = UDim2.fromOffset(target.AbsoluteSize.X, target.AbsoluteSize.Y)
					preview.ZIndex = 4
					preview.Parent = root
					arrival = preview
				end
				motion(hero, info, { Position = UDim2.fromOffset(center.X, center.Y) })
				tween = motion(flightScale, info, { Scale = math.min(0.6, target.AbsoluteSize.X / cardSize) })
			else
				tween = motion(canvas, info, { GroupTransparency = 1 })
			end
			tween.Completed:Once(function(playback)
				if token == transition and playback == Enum.PlaybackState.Completed then
					hero.Visible = false
					local card = cardView
					if card then
						card.Stop()
					end
				end
			end)
		end)
	end

	local view = {} :: View
	view.root = root
	view.PaidAuctionPurchaseResult = picker.PurchaseResult
	function view.ShowBidding(state: BiddingState, isCurrent: () -> boolean)
		local exchange = state.paidAction
		if exchange then
			if exchange.buyer == player.UserId then
				chooseRival(state.players, exchange.rival)
				if exchange.kind == "steal" then
					setPlayers(lastPlayers, currentLeader)
				end
			elseif exchange.rival == player.UserId then
				chooseRival(state.players, exchange.buyer)
			end
		end
		local source = if exchange then picker.CaptureSource(exchange) else nil
		local me, newLot = setLot(state, state.highestBidderUserId, true)
		local bidChanged = state.highestBid > lastBid
		if bidChanged then
			ArenaAudio.Play("bid")
		end
		lastBid = state.highestBid
		local leading = state.highestBidderUserId == player.UserId
		local full = me ~= nil and #(me.cards or {}) >= Config.CardsPerPlayer
		stamp.Visible = false
		bidCaption.Text = "CURRENT BID"
		if amount.Text ~= money(state.highestBid) then
			amount.Text = money(state.highestBid)
			if not reduced() then
				Style.Pop(amount, 0.87)
			end
		end
		if bidChanged and not newLot and not reduced() then
			if bumpTween then
				bumpTween:Cancel()
			end
			bumpScale.Scale = 1.03
			local bump = TweenService:Create(bumpScale, TweenInfo.new(0.14), { Scale = 1 })
			bumpTween = bump
			bump:Play()
		end
		amount.TextColor3 = C.yellow
		if full then
			setStatus("YOUR TEAM IS FULL", "quiet")
		elseif me and me.passed then
			setStatus("YOU PASSED", "quiet")
		elseif leading then
			setStatus("YOU LEAD", "you")
		elseif state.highestBidderName then
			setStatus(string.upper(state.highestBidderName) .. " LEADS", "them")
		else
			setStatus("NO BIDS YET", "quiet")
		end
		local canAct = me ~= nil and not full and not me.passed and not leading
		local maxBid = if me then me.maxBid or me.budget else 0
		local rivalHasCard = false
		for _, side in state.players do
			if side.userId ~= player.UserId and #(side.cards or {}) > 0 then
				rivalHasCard = true
				break
			end
		end
		local robuxUnavailable = game.GameId ~= ToolRules.UniverseId or RunService:IsStudio()
		swapReason = if ToolRules.SwapProductId <= 0 or robuxUnavailable
			then "Robux purchases are unavailable here."
			elseif me and me.used and me.used.Swap then "You already swapped this match."
			elseif not me or #(me.cards or {}) == 0 then "You need a fighter to give."
			elseif not rivalHasCard then "An opponent needs a fighter."
			else nil
		stealReason = if ToolRules.StealProductId <= 0 or robuxUnavailable
			then "Robux purchases are unavailable here."
			elseif me and me.used and me.used.Steal then "You already stole a fighter this match."
			elseif not me or full then "You need an empty team slot."
			elseif not rivalHasCard then "An opponent needs a fighter."
			elseif state.stealTooLate then "Too late to steal this round."
			else nil
		updatePaidActions(picker.GetMode())
		actions.ShowBidding(state.highestBid, maxBid, canAct, bidChanged and not newLot)
		local lotOpen = state.endsAt > workspace:GetServerTimeNow()
		if exchange and exchange.buyer == player.UserId then
			picker.Exchange(exchange, source)
		end
		picker.Update(state.players, lotOpen)
		if exchange and exchange.rival == player.UserId then
			picker.Exchange(exchange, source)
		end

		local function redraw(): boolean
			local left = math.max(0, state.endsAt - workspace:GetServerTimeNow())
			timer.Text = tostring(math.ceil(left)) .. "s"
			timerFill.Size = UDim2.fromScale(math.clamp(left / Config.AuctionBidSeconds, 0, 1), 1)
			timerFill.BackgroundColor3 = if left <= 3 then C.red else C.yellow
			if left <= 0 then
				actions.Lock()
				picker.Update(state.players, false)
			end
			return left > 0
		end
		if redraw() then
			task.spawn(function()
				while isCurrent() do
					task.wait(0.08)
					if not isCurrent() or not redraw() then
						return
					end
				end
			end)
		end
	end

	function view.ShowSold(state: SoldState)
		if state.winnerUserId and state.winnerUserId ~= player.UserId and not state.automatic then
			chooseRival(state.players, state.winnerUserId)
		end
		setLot(state, state.winnerUserId, false)
		actions.Lock()
		picker.Update(state.players, false)
		timerFill.Size = UDim2.fromScale(0, 1)
		timer.Text = if state.complete
			then "TEAMS COMPLETE"
			elseif state.automatic then "AUTO-FILL"
			elseif state.winnerUserId then "SOLD!"
			else "NEXT CARD"
		if state.winnerUserId and state.price then
			ArenaAudio.Play("sold")
			bidCaption.Text = if state.automatic then "AUTO-FILL PRICE" else "WINNING BID"
			amount.Text = if state.automatic and state.price == 0 then "FREE" else money(state.price)
			amount.TextColor3 = C.yellow
			local mine = state.winnerUserId == player.UserId
			local winner = if mine then "YOU" else string.upper(state.winnerName or "OPPONENT")
			setStatus(
				winner .. (if state.automatic then " GOT THIS CARD" else " WON IT!"),
				if mine then "you" else "them"
			)
			stamp.Text = if state.automatic then "AUTO!" else "SOLD!"
			stamp.TextColor3 = if mine then C.yellow else C.red
		else
			bidCaption.Text = "AUCTION CLOSED"
			amount.Text = "NO SALE"
			amount.TextColor3 = C.white
			setStatus("NOBODY BID", "quiet")
			stamp.Text = "NO SALE"
			stamp.TextColor3 = C.white
		end
		stamp.Visible = true
		if not reduced() then
			Style.Pop(stamp, 0.76)
		end
		exitLot(if state.automatic then nil else state.winnerUserId, state.card.id)
	end

	function view.BeginTransition(state: SummaryState, rivalId: number)
		resetTransition()
		ending = true
		picker.Hide()
		actions.Lock()
		clearCard()
		universeHeader.Visible = false
		chooseRival(state.players, rivalId)
		setPlayers(state.players, nil)
		local group = Instance.new("CanvasGroup")
		group.Name = "AuctionControlsExit"
		group.BackgroundTransparency = 1
		group.Size = UDim2.fromScale(1, 1)
		group.Parent = root
		exitGroup = group
		for _, control in controls do
			control.Parent = group
		end
		layout()
	end

	function view.SetControlsExit(progress: number, offset: number)
		if exitGroup then
			exitGroup.Position = UDim2.fromOffset(0, offset)
			exitGroup.GroupTransparency = progress
			exitGroup.Visible = progress < 1
		end
	end

	function view.SetRailsVisible(visible: boolean)
		railsVisible = visible
		showTeams()
	end

	view.GetCardSlot = teams.GetCardSlot

	layout()
	return view
end

return AuctionView
