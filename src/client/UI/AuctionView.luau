--!strict
-- The auction HUD renders the current server snapshot and sends bid/pass requests.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local CardView = require(script.Parent.CardView)
local PurchaseView = require(script.Parent.PurchaseView)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local frame, rect, money = Theme.MakeFrame, Theme.SetRect, Theme.FormatMoney
local WHITE = Color3.fromRGB(255, 255, 255)
local BLACK = Color3.fromRGB(10, 11, 18)
local DARK = Color3.fromRGB(21, 21, 31)
local GREEN = Color3.fromRGB(139, 255, 23)
local RED = Color3.fromRGB(246, 50, 68)
local ORANGE = Color3.fromRGB(255, 154, 32)
local PURPLE = Color3.fromRGB(154, 88, 228)
local BLUE = Color3.fromRGB(151, 213, 255)
local DISABLED = Color3.fromRGB(83, 87, 83)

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
type BidControl = { button: TextButton, price: TextLabel, increment: number }

local AuctionView = {}

local function label(parent: Instance, name: string, tint: Color3, size: number, left: boolean?): TextLabel
	local n = Theme.MakeLabel(parent, name, Enum.Font.GothamBlack, tint, size, left)
	n.TextStrokeColor3 = BLACK
	n.TextStrokeTransparency = 0
	return n
end

local function button(parent: Instance, name: string, title: string, tint: Color3, activate: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = title
	b.Font = Enum.Font.GothamBlack
	b.TextScaled = true
	b.TextColor3 = WHITE
	b.TextStrokeColor3 = BLACK
	b.TextStrokeTransparency = 0
	b.BackgroundColor3 = tint
	b.BorderSizePixel = 0
	Theme.AddStroke(b, 2, BLACK)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 5)
	padding.Parent = b
	local clamp = Instance.new("UITextSizeConstraint")
	clamp.MaxTextSize = 31
	clamp.Parent = b
	b.Parent = parent
	b.Activated:Connect(function()
		if b.Interactable then
			activate()
		end
	end)
	return b
end

local function enable(b: TextButton, enabled: boolean, tint: Color3)
	b.Interactable = enabled
	b.Selectable = enabled
	b.BackgroundColor3 = if enabled then tint else DISABLED
	b.TextTransparency = if enabled then 0 else 0.22
end

function AuctionView.new(parent: Instance, callbacks: Callbacks): View
	local root = frame(parent, "Auction", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	local board = frame(root, "AuctionBoard", BLACK, 2)
	Theme.AddStroke(board, 3, BLACK)
	local header = frame(board, "FighterHeader", WHITE, 0)
	Theme.AddGradient(header, Color3.fromRGB(193, 144, 255), Color3.fromRGB(99, 55, 175))
	local title = label(header, "CharacterName", WHITE, 28)
	local lot = label(header, "LotNumber", WHITE, 15)
	local tierChip = frame(header, "TierChip", PURPLE, 5)
	local tier = label(tierChip, "Tier", WHITE, 15)
	tier.Size = UDim2.fromScale(1, 1)
	local art = frame(board, "Portrait", Color3.fromRGB(56, 35, 102), 0)
	local bidCaption = label(board, "BidCaption", WHITE, 17, true)
	local amount = label(board, "BidAmount", GREEN, 54, true)
	local statusBar = frame(board, "StatusBar", Color3.fromRGB(48, 145, 82), 3)
	Theme.AddStroke(statusBar, 2, BLACK)
	local status = label(statusBar, "Status", WHITE, 23, true)
	status.Position = UDim2.fromOffset(7, 2)
	status.Size = UDim2.new(1, -14, 1, -4)
	local timerTrack = frame(board, "TimeTrack", DARK, 11)
	timerTrack.ClipsDescendants = true
	local timerFill = frame(timerTrack, "TimeRemaining", ORANGE, 11)
	local timer = label(timerTrack, "Seconds", WHITE, 16)
	timer.Size = UDim2.fromScale(1, 1)
	timer.ZIndex = 2

	local actions = frame(root, "Actions", nil, 0)
	local bids: { BidControl } = {}
	for i, increment in Config.BidIncrements do
		local b = button(actions, "Bid" .. increment, "+" .. money(increment), GREEN, function()
			callbacks.onBid(increment)
		end)
		bids[i] = { button = b, price = label(actions, "NextBid" .. increment, WHITE, 17), increment = increment }
	end
	local pass = button(actions, "Pass", "PASS", RED, callbacks.onPass)

	local summary = frame(root, "Summary", DARK, 12)
	Theme.AddStroke(summary, 3, BLACK)
	local summaryTitle = label(summary, "SummaryTitle", WHITE, 32)
	summaryTitle.Text = "AUCTION COMPLETE"
	local popup = frame(root, "PurchasePanel", DARK, 12)
	Theme.AddStroke(popup, 2, PURPLE)
	local teams = PurchaseView.new(root)
	local showingSummary, compact, showCards = false, false, false
	local toggle: TextButton
	local function showTeams()
		teams.root.Visible = showingSummary or not compact or showCards
		popup.Visible = compact and showCards and not showingSummary
		toggle.Text = if showCards and compact then "HIDE CARDS" else "CARDS WON"
	end
	toggle = button(actions, "CardsWon", "CARDS WON", PURPLE, function()
		showCards = not showCards
		showTeams()
	end)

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
		local short = v.Y < 400
		local margin = if short then 6 else 12
		local width = if rails then math.clamp(math.floor(v.X * 0.38), 360, 580) else math.min(v.X - 2 * margin, 530)
		local x = math.floor((v.X - width) / 2)
		local headerHeight = if short then 31 else 40
		local artSize = if short
			then math.clamp(math.floor(v.Y * 0.27), 63, 96)
			else math.min(math.floor(width * 0.35), 176)
		local trackHeight = if short then 17 else 20
		local boardHeight = headerHeight + artSize + trackHeight + 9
		rect(board, x, margin, width, boardHeight)
		rect(header, 0, 0, width, headerHeight)
		rect(title, 69, 2, width - 154, headerHeight - 4)
		rect(lot, width - 83, 3, 78, headerHeight - 6)
		rect(tierChip, 5, 4, 58, headerHeight - 8)
		rect(art, 0, headerHeight, artSize, artSize)
		local detailX = artSize + 11
		local detailWidth = width - detailX - 10
		local caption = if short then 15 else 21
		local statusHeight = if short then 22 else 36
		rect(bidCaption, detailX, headerHeight + 3, detailWidth, caption)
		rect(amount, detailX, headerHeight + caption + 4, detailWidth, artSize - caption - statusHeight - 10)
		rect(statusBar, detailX, headerHeight + artSize - statusHeight - 4, detailWidth, statusHeight)
		rect(timerTrack, 7, headerHeight + artSize + 4, width - 14, trackHeight)

		local columns = if v.X < 500 and not short then 3 else #bids
		local rows = math.ceil(#bids / columns)
		local buttonHeight = if short then 44 else 48
		local rowHeight = buttonHeight + 22
		local trayHeight = rows * rowHeight + 51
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
			rect(b.button, bx, by, bw, buttonHeight)
			rect(b.price, bx, by + buttonHeight, bw, 19)
		end

		local inlineY = margin + boardHeight + 6
		compact = not rails and inlineY + PurchaseView.RowsHeight + 5 > ay
		toggle.Visible = compact
		if rails then
			teams.PlaceRails(v.X, v.Y)
		else
			local listY = if compact then math.max(margin, ay - PurchaseView.RowsHeight - 8) else inlineY
			rect(popup, x - 4, listY - 4, width + 8, PurchaseView.RowsHeight + 8)
			teams.PlaceRows(x, listY, width)
		end
		local passWidth = math.min(aw * 0.45, 184)
		if compact then
			rect(pass, aw / 2 - passWidth - 5, rows * rowHeight + 3, passWidth, 44)
			rect(toggle, aw / 2 + 5, rows * rowHeight + 3, passWidth, 44)
		else
			rect(pass, (aw - passWidth) / 2, rows * rowHeight + 3, passWidth, 44)
		end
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
	local function setPlayers(states: { PlayerState }, leader: number?): PlayerState?
		local me, rival = nil :: PlayerState?, nil :: PlayerState?
		for _, state in states do
			if state.userId == player.UserId then
				me = state
			else
				rival = state
			end
		end
		teams.SetPlayers(me, rival, leader)
		return me
	end

	local function setLot(state: Snapshot, leader: number?): PlayerState?
		showingSummary = false
		layout()
		lot.Text = "LOT " .. state.cardIndex .. "/" .. state.cardCount
		if currentId ~= state.card.id then
			currentId = state.card.id
			if currentArt then
				currentArt:Destroy()
			end
			local face = CardView.CreatePortrait(state.card)
			face.Size = UDim2.fromScale(1, 1)
			face.Parent = art
			currentArt = face
			title.Text = string.upper(state.card.name)
			tier.Text = "TIER " .. state.card.tier
			tierChip.BackgroundColor3 = CardView.GetTierColor(state.card.tier)
		end
		return setPlayers(state.players, leader)
	end

	local function setStatus(message: string, tint: Color3)
		status.Text = message
		statusBar.BackgroundColor3 = tint
	end

	local function lock()
		for _, b in bids do
			enable(b.button, false, GREEN)
		end
		enable(pass, false, RED)
	end

	local view = {} :: View
	view.root = root
	function view.ShowBidding(state: BiddingState, isCurrent: () -> boolean)
		local me = setLot(state, state.highestBidderUserId)
		local leading = state.highestBidderUserId == player.UserId
		local full = me ~= nil and #(me.cards or {}) >= Config.CardsPerPlayer
		bidCaption.Text = "CURRENT BID"
		amount.Text = money(state.highestBid)
		amount.TextColor3 = if state.highestBidderUserId and not leading then RED else GREEN
		if full then
			setStatus("YOUR TEAM IS FULL", Color3.fromRGB(67, 92, 167))
		elseif me and me.passed then
			setStatus("YOU PASSED", Color3.fromRGB(103, 64, 151))
		elseif leading then
			setStatus("YOU LEAD!", Color3.fromRGB(39, 160, 79))
		elseif state.highestBidderName then
			setStatus(string.upper(state.highestBidderName) .. " LEADS", Color3.fromRGB(188, 37, 56))
		else
			setStatus("PLACE THE FIRST BID", Color3.fromRGB(62, 95, 170))
		end
		local canAct = me ~= nil and not full and not me.passed and not leading
		local maxBid = if me then me.maxBid or me.budget else 0
		for _, b in bids do
			local price = state.highestBid + b.increment
			b.price.Text = money(price)
			enable(b.button, canAct and price <= maxBid, GREEN)
		end
		enable(pass, canAct, RED)

		local function redraw(): boolean
			local left = math.max(0, state.endsAt - workspace:GetServerTimeNow())
			timer.Text = tostring(math.ceil(left)) .. "s"
			timerFill.Size = UDim2.fromScale(math.clamp(left / Config.AuctionBidSeconds, 0, 1), 1)
			timerFill.BackgroundColor3 = if left <= 3 then RED else ORANGE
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
			bidCaption.Text = if state.automatic then "AUTO-FILL PRICE" else "WINNING BID"
			amount.Text = money(state.price)
			amount.TextColor3 = GREEN
			local winner = if state.winnerUserId == player.UserId
				then "YOU"
				else string.upper(state.winnerName or "OPPONENT")
			setStatus(
				winner .. (if state.automatic then " RECEIVED THIS CARD" else " WON THIS LOT"),
				Color3.fromRGB(39, 160, 79)
			)
		else
			bidCaption.Text = "AUCTION CLOSED"
			amount.Text = "NO SALE"
			amount.TextColor3 = BLUE
			setStatus("NOBODY BID", Color3.fromRGB(80, 60, 128))
		end
	end

	function view.ShowSummary(state: SummaryState)
		showingSummary = true
		setPlayers(state.players, nil)
		layout()
	end

	lock()
	layout()
	return view
end

return AuctionView
