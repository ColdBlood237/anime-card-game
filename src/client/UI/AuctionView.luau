--!strict
-- The auction HUD renders the current server snapshot and sends bid/pass requests.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Art = require(script.Parent.Art)
local ArenaAudio = require(script.Parent.ArenaAudio)
local CardView = require(script.Parent.CardView)
local PurchaseView = require(script.Parent.PurchaseView)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local frame, rect, money = Theme.MakeFrame, Theme.SetRect, Theme.FormatMoney
local C = Style.Colors

export type Callbacks = { onBid: (number) -> (), onPass: () -> () }
type PlayerState = PurchaseView.PlayerCards & { passed: boolean?, maxBid: number? }
type Snapshot = { card: CardView.CardInfo, players: { PlayerState }, cardIndex: number, cardCount: number }
export type BiddingState = Snapshot & {
	highestBid: number,
	highestBidderUserId: number?,
	highestBidderName: string?,
	endsAt: number,
}
export type SoldState = Snapshot & {
	winnerUserId: number?,
	winnerName: string?,
	price: number?,
	automatic: boolean?,
	complete: boolean?,
}
export type SummaryState = { players: { PlayerState } }
export type View = {
	root: Frame,
	ShowBidding: (BiddingState, () -> boolean) -> (),
	ShowSold: (SoldState) -> (),
	ShowSummary: (SummaryState) -> (),
}
type BidControl = { control: Style.Button, price: TextLabel, increment: number }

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
	local board = Style.Panel(root, "AuctionBoard", C.navySoft, C.navy, 16)
	board.ClipsDescendants = true
	local header = Style.Panel(board, "FighterHeader", C.blueLight, C.blue, 0)
	local title = label(header, "CharacterName", C.white, 30)
	local lot = label(header, "LotNumber", C.yellow, 16)
	local tierChip = frame(header, "TierChip", nil, 0)
	local tierBadge = Art.Image(tierChip, "tierC")
	tierBadge.Size = UDim2.fromScale(1, 1)
	local tier = label(tierChip, "Tier", C.white, 14)
	tier.Visible = false
	local art = Style.Panel(board, "Portrait", C.navySoft, nil, 12)
	art.ClipsDescendants = true
	local bidCaption = label(board, "BidCaption", C.white, 17, true)
	local amount = label(board, "BidAmount", C.yellow, 60, true)
	local statusBar = Style.Panel(board, "StatusBar", C.blueLight, C.blue, 10)
	local statusFill = statusBar:FindFirstChildOfClass("UIGradient") :: UIGradient
	local status = label(statusBar, "Status", C.white, 24, true)
	status.Position = UDim2.fromOffset(9, 2)
	status.Size = UDim2.new(1, -18, 1, -4)
	local timerTrack = Style.Panel(board, "TimeTrack", C.navy, nil, 11)
	timerTrack.ClipsDescendants = true
	local timerFill = frame(timerTrack, "TimeRemaining", C.yellow, 11)
	local timer = label(timerTrack, "Seconds", C.white, 16)
	timer.Size = UDim2.fromScale(1, 1)
	timer.ZIndex = 2
	-- Big "SOLD!" stamp that pops over the board when a lot closes.
	local stamp = Style.Text(root, "Stamp", 80, C.yellow)
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Rotation = -8
	stamp.ZIndex = 10
	stamp.Visible = false

	local actions = frame(root, "Actions", nil, 0)
	local bids: { BidControl } = {}
	for i, increment in Config.BidIncrements do
		local b = Style.Button(actions, "Bid" .. increment, "+" .. money(increment), "green", function()
			callbacks.onBid(increment)
		end)
		bids[i] = { control = b, price = label(actions, "NextBid" .. increment, C.white, 17), increment = increment }
	end
	local pass = Style.Button(actions, "Pass", "PASS", "red", callbacks.onPass)

	local summary = Style.Panel(root, "Summary", C.navySoft, C.navy, 16)
	local summaryTitle = label(summary, "SummaryTitle", C.yellow, 36)
	summaryTitle.Text = "AUCTION COMPLETE!"
	local popup = Style.Panel(root, "PurchasePanel", C.navySoft, C.navy, 14)
	local teams = PurchaseView.new(root)
	local showingSummary, compact, showCards = false, false, false
	local toggle: Style.Button
	local function showTeams()
		teams.root.Visible = showingSummary or not compact or showCards
		popup.Visible = compact and showCards and not showingSummary
		toggle.label.Text = if showCards and compact then "HIDE CARDS" else "CARDS WON"
	end
	toggle = Style.Button(actions, "CardsWon", "CARDS WON", "purple", function()
		showCards = not showCards
		showTeams()
	end)

	local otherIndex = 1
	local lastPlayers: { PlayerState } = {}
	local currentLeader: number? = nil
	local setPlayers: ({ PlayerState }, number?) -> PlayerState?
	local nextTeam = Style.Button(root, "NextTeam", "NEXT RIVAL", "blue", function()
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

	local function layout()
		local v = root.AbsoluteSize
		if v.X < 1 or v.Y < 1 then
			return
		end
		board.Visible = not showingSummary
		actions.Visible = not showingSummary
		summary.Visible = showingSummary
		if showingSummary then
			local w = math.min(v.X - 30, 520)
			local h = PurchaseView.RowsHeight + 60
			local x, y = math.floor((v.X - w) / 2), math.floor((v.Y - h) / 2)
			rect(summary, x, y, w, h)
			rect(summaryTitle, 8, 7, w - 16, 40)
			teams.PlaceRows(x + 12, y + 54, w - 24)
			showTeams()
			return
		end

		local rails = v.X >= 940 and v.Y >= 475
		local short = v.Y < 420
		local margin = if short then 6 else 12
		local boardTop = 55
		local width = if rails then math.clamp(math.floor(v.X * 0.46), 380, 680) else math.min(v.X - 2 * margin, 560)
		local x = math.floor((v.X - width) / 2)
		local headerHeight = if short then 32 else 48
		local artSize = if short
			then math.clamp(math.floor(v.Y * 0.205), 60, 84)
			else math.min(math.floor(width * 0.36), 236)
		local trackHeight = if short then 17 else 24
		local boardHeight = headerHeight + artSize + trackHeight + 9
		rect(board, x, boardTop, width, boardHeight)
		rect(header, 0, 0, width, headerHeight)
		rect(title, 69, 2, width - 154, headerHeight - 4)
		rect(lot, width - 83, 3, 78, headerHeight - 6)
		rect(tierChip, 5, 4, 58, headerHeight - 8)
		rect(art, 0, headerHeight, artSize, artSize)
		local detailX = artSize + 11
		local detailWidth = width - detailX - 10
		local caption = if short then 15 else 21
		local statusHeight = if short then 22 else 36
		if short then
			local labelWidth = math.min(102, math.floor(detailWidth * 0.45))
			rect(bidCaption, detailX, headerHeight + 3, labelWidth, artSize - statusHeight - 10)
			rect(
				amount,
				detailX + labelWidth + 4,
				headerHeight + 3,
				detailWidth - labelWidth - 4,
				artSize - statusHeight - 10
			)
		else
			rect(bidCaption, detailX, headerHeight + 3, detailWidth, caption)
			rect(amount, detailX, headerHeight + caption + 4, detailWidth, artSize - caption - statusHeight - 10)
		end
		rect(statusBar, detailX, headerHeight + artSize - statusHeight - 4, detailWidth, statusHeight)
		rect(timerTrack, 7, headerHeight + artSize + 4, width - 14, trackHeight)

		local columns = if v.X < 500 and not short then 3 else #bids
		local rows = math.ceil(#bids / columns)
		local buttonHeight = if short then 44 else 58
		local rowHeight = buttonHeight + (if short then 18 else 22)
		local trayHeight = rows * rowHeight + (if short then 51 else 60)
		local touch = UserInputService.TouchEnabled
		local inset = if touch and v.X <= v.Y and v.Y >= 540 then 76 else margin
		local sideSpace = if touch and v.X > v.Y then 168 else 2 * margin
		local minWidth = columns * 44 + (columns - 1) * 9
		local aw = math.min(v.X - 2 * margin, math.max(minWidth, math.min(v.X - sideSpace, if rails then 710 else 620)))
		local ay = v.Y - inset - trayHeight
		rect(actions, math.floor((v.X - aw) / 2), ay, aw, trayHeight)
		local bw = (aw - (columns - 1) * 9) / columns
		for i, b in bids do
			local bx = ((i - 1) % columns) * (bw + 9)
			local by = math.floor((i - 1) / columns) * rowHeight
			rect(b.control.button, bx, by, bw, buttonHeight)
			rect(b.price, bx, by + buttonHeight, bw, 19)
		end

		local inlineY = boardTop + boardHeight + 6
		compact = not rails and inlineY + PurchaseView.RowsHeight + 5 > ay
		toggle.button.Visible = compact
		if rails then
			teams.PlaceRails(v.X, v.Y)
		else
			local listY = if compact then math.max(margin, ay - PurchaseView.RowsHeight - 8) else inlineY
			rect(popup, x - 4, listY - 4, width + 8, PurchaseView.RowsHeight + 8)
			teams.PlaceRows(x, listY, width)
		end
		local passWidth = math.min(aw * 0.45, 220)
		local passHeight = if short then 44 else 52
		if compact then
			rect(pass.button, aw / 2 - passWidth - 5, rows * rowHeight + 3, passWidth, passHeight)
			rect(toggle.button, aw / 2 + 5, rows * rowHeight + 3, passWidth, passHeight)
		else
			rect(pass.button, (aw - passWidth) / 2, rows * rowHeight + 3, passWidth, passHeight)
		end
		-- On the card portrait, like a stamp, so the price stays readable.
		stamp.Position = UDim2.fromOffset(x + artSize / 2, boardTop + headerHeight + artSize / 2)
		stamp.Size = UDim2.fromOffset(artSize * 1.1, artSize * 0.45)
		showTeams()
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	root:GetPropertyChangedSignal("Visible"):Connect(function()
		if not root.Visible then
			showCards = false
		end
	end)

	local currentId: string? = nil
	local currentArt: Frame? = nil
	local lastBid = 0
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
		nextTeam.button.Visible = #rivals > 1
		if #rivals > 1 then
			nextTeam.label.Text = string.format("RIVAL %d/%d", otherIndex, #rivals)
		end
		teams.SetPlayers(me, rivals[otherIndex], leader)
		return me
	end

	local function setLot(state: Snapshot, leader: number?): PlayerState?
		showingSummary = false
		layout()
		lot.Text = "LOT " .. state.cardIndex .. "/" .. state.cardCount
		if currentId ~= state.card.id then
			currentId = state.card.id
			lastBid = 0
			if currentArt then
				currentArt:Destroy()
			end
			local face = CardView.CreatePortrait(state.card)
			face.Size = UDim2.fromScale(1, 1)
			face.Parent = art
			currentArt = face
			title.Text = string.upper(state.card.name)
			tier.Text = "TIER " .. state.card.tier
			tierBadge:Destroy()
			tierBadge = Art.Image(tierChip, "tier" .. state.card.tier)
			tierBadge.Size = UDim2.fromScale(1, 1)
			if player:GetAttribute("ReduceArenaEffects") ~= true then
				Style.Pop(art, 0.87)
			end
		end
		return setPlayers(state.players, leader)
	end

	local STATUS_COLORS: { [string]: { Color3 } } = {
		you = { C.blueLight, C.blue },
		them = { Color3.fromRGB(255, 120, 110), C.redDark },
		neutral = { Color3.fromRGB(128, 240, 120), C.greenDark },
		quiet = { Color3.fromRGB(178, 140, 255), C.purpleDark },
	}
	local function setStatus(message: string, kind: string)
		local changed = status.Text ~= message
		status.Text = message
		local colors = STATUS_COLORS[kind]
		statusFill.Color = ColorSequence.new(colors[1], colors[2])
		if changed and player:GetAttribute("ReduceArenaEffects") ~= true then
			Style.Pop(status, 0.94)
		end
	end

	local function lock()
		for _, b in bids do
			Style.SetEnabled(b.control, false)
		end
		Style.SetEnabled(pass, false)
	end

	local view = {} :: View
	view.root = root
	function view.ShowBidding(state: BiddingState, isCurrent: () -> boolean)
		local me = setLot(state, state.highestBidderUserId)
		if state.highestBid > lastBid then
			ArenaAudio.Play("bid")
		end
		lastBid = state.highestBid
		local leading = state.highestBidderUserId == player.UserId
		local full = me ~= nil and #(me.cards or {}) >= Config.CardsPerPlayer
		stamp.Visible = false
		bidCaption.Text = "CURRENT BID"
		if amount.Text ~= money(state.highestBid) then
			amount.Text = money(state.highestBid)
			if player:GetAttribute("ReduceArenaEffects") ~= true then
				Style.Pop(amount, 0.87)
			end
		end
		amount.TextColor3 = C.yellow
		if full then
			setStatus("YOUR TEAM IS FULL", "quiet")
		elseif me and me.passed then
			setStatus("YOU PASSED", "quiet")
		elseif leading then
			setStatus("YOU LEAD!", "you")
		elseif state.highestBidderName then
			setStatus(string.upper(state.highestBidderName) .. " LEADS", "them")
		else
			setStatus("PLACE THE FIRST BID!", "neutral")
		end
		local canAct = me ~= nil and not full and not me.passed and not leading
		local maxBid = if me then me.maxBid or me.budget else 0
		for _, b in bids do
			local price = state.highestBid + b.increment
			b.price.Text = money(price)
			Style.SetEnabled(b.control, canAct and price <= maxBid)
		end
		Style.SetEnabled(pass, canAct)

		local function redraw(): boolean
			local left = math.max(0, state.endsAt - workspace:GetServerTimeNow())
			timer.Text = tostring(math.ceil(left)) .. "s"
			timerFill.Size = UDim2.fromScale(math.clamp(left / Config.AuctionBidSeconds, 0, 1), 1)
			timerFill.BackgroundColor3 = if left <= 3 then C.red else C.yellow
			if left <= 0 then
				lock()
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
		setLot(state, state.winnerUserId)
		lock()
		for _, b in bids do
			b.price.Text = ""
		end
		timerFill.Size = UDim2.fromScale(0, 1)
		timer.Text = if state.complete
			then "TEAMS COMPLETE"
			elseif state.automatic then "AUTO-FILL"
			elseif state.winnerUserId then "SOLD!"
			else "NEXT LOT"
		if state.winnerUserId and state.price then
			ArenaAudio.Play("sold")
			bidCaption.Text = if state.automatic then "AUTO-FILL PRICE" else "WINNING BID"
			amount.Text = money(state.price)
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
		if player:GetAttribute("ReduceArenaEffects") ~= true then
			Style.Pop(stamp, 0.76)
		end
	end

	function view.ShowSummary(state: SummaryState)
		showingSummary = true
		stamp.Visible = false
		setPlayers(state.players, nil)
		layout()
	end

	lock()
	layout()
	return view
end

return AuctionView
