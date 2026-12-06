--!strict
-- The auction screen: the card on offer, a countdown, the current bid, both players'
-- budgets, the bid buttons (+$1M ... +$100M) and Pass. Buttons only send requests;
-- the server decides. MatchController shows this inside the match panel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CardView = require(script.Parent.CardView)
local Theme = require(script.Parent.Theme)

local COLORS = Theme.Colors
local money = Theme.FormatMoney
local LOW_TIME_SECONDS = 3 -- the timer turns red below this

export type Callbacks = {
	onBid: (increment: number) -> (),
	onPass: () -> (),
}

type PlayerState = { userId: number, name: string, budget: number, passed: boolean, cardCount: number }

export type View = {
	root: Frame,
	ShowBidding: (state: { [string]: any }, isCurrent: () -> boolean) -> (string, string),
	ShowSold: (state: { [string]: any }) -> (string, string),
}

local AuctionView = {}

local localPlayer = Players.LocalPlayer

local function findMe(players: { PlayerState }): PlayerState?
	for _, playerState in players do
		if playerState.userId == localPlayer.UserId then
			return playerState
		end
	end
	return nil
end

local function getBudgetsText(players: { PlayerState }): string
	local parts = {}
	for _, playerState in players do
		local name = if playerState.userId == localPlayer.UserId then "You" else playerState.name
		local passed = if playerState.passed then " (passed)" else ""
		local cards = `{playerState.cardCount}/{Config.CardsPerPlayer} cards`
		table.insert(parts, `{name}: {money(playerState.budget)}, {cards}{passed}`)
	end
	return table.concat(parts, "   ·   ")
end

-- Builds the auction screen inside `parent`, hidden until MatchController shows it.
function AuctionView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "Auction"
	root.BackgroundTransparency = 1
	root.Position = UDim2.fromOffset(20, 96)
	root.Size = UDim2.new(1, -40, 1, -112)
	root.Visible = false
	root.Parent = parent

	local cardSlot = Instance.new("Frame")
	cardSlot.Name = "CardSlot"
	cardSlot.BackgroundTransparency = 1
	cardSlot.Size = UDim2.fromScale(0.34, 1)
	cardSlot.Parent = root

	local info = Instance.new("Frame")
	info.Name = "Info"
	info.BackgroundTransparency = 1
	info.Position = UDim2.fromScale(0.37, 0)
	info.Size = UDim2.fromScale(0.63, 1)
	info.Parent = root

	local timer = Theme.MakeLabel(info, "Timer", Enum.Font.GothamBlack, COLORS.gold, 48)
	timer.Size = UDim2.fromScale(1, 0.2)

	local bidLabel = Theme.MakeLabel(info, "Bid", Enum.Font.GothamBold, COLORS.text, 28)
	bidLabel.Position = UDim2.fromScale(0, 0.21)
	bidLabel.Size = UDim2.fromScale(1, 0.14)

	local budgetsLabel = Theme.MakeLabel(info, "Budgets", Enum.Font.Gotham, COLORS.muted, 20)
	budgetsLabel.Position = UDim2.fromScale(0, 0.37)
	budgetsLabel.Size = UDim2.fromScale(1, 0.1)

	local buttons = Instance.new("Frame")
	buttons.Name = "Buttons"
	buttons.BackgroundTransparency = 1
	buttons.Position = UDim2.fromScale(0, 0.52)
	buttons.Size = UDim2.fromScale(1, 0.48)
	buttons.Parent = info
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromScale(0.235, 0.44)
	grid.CellPadding = UDim2.fromScale(0.02, 0.1)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = buttons

	local enabled: { [TextButton]: boolean } = {}
	local normalColor: { [TextButton]: Color3 } = {}

	local function makeButton(name: string, text: string, order: number, color: Color3, onClick: () -> ()): TextButton
		local button = Instance.new("TextButton")
		button.Name = name
		button.LayoutOrder = order
		button.BackgroundColor3 = color
		button.Font = Enum.Font.GothamBold
		button.TextColor3 = COLORS.text
		button.TextScaled = true
		button.Text = text
		local sizeLimit = Instance.new("UITextSizeConstraint")
		sizeLimit.MaxTextSize = 24
		sizeLimit.Parent = button
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0.08, 0)
		padding.PaddingRight = UDim.new(0.08, 0)
		padding.PaddingTop = UDim.new(0.15, 0)
		padding.PaddingBottom = UDim.new(0.15, 0)
		padding.Parent = button
		Theme.AddCorner(button, 10)
		button.Parent = buttons
		normalColor[button] = color
		button.Activated:Connect(function()
			if enabled[button] then
				onClick()
			end
		end)
		return button
	end

	local function setEnabled(button: TextButton, isEnabled: boolean)
		enabled[button] = isEnabled
		button.AutoButtonColor = isEnabled
		button.BackgroundColor3 = if isEnabled then normalColor[button] else COLORS.disabled
		button.TextTransparency = if isEnabled then 0 else 0.6
	end

	local bidButtons: { [number]: TextButton } = {}
	for order, increment in Config.BidIncrements do
		bidButtons[increment] = makeButton(`Bid{increment}`, `+{money(increment)}`, order, COLORS.button, function()
			callbacks.onBid(increment)
		end)
	end
	local passButton = makeButton("Pass", "Pass", #Config.BidIncrements + 1, COLORS.pass, callbacks.onPass)

	local currentCardId: string? = nil
	local function setCard(card: CardView.CardInfo)
		if card.id == currentCardId then
			return
		end
		currentCardId = card.id
		for _, child in cardSlot:GetChildren() do
			child:Destroy()
		end
		local cardFrame = CardView.Create(card)
		cardFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		cardFrame.Position = UDim2.fromScale(0.5, 0.5)
		cardFrame.Parent = cardSlot
	end

	local function getTitle(state: { [string]: any }): string
		return `Auction · Card {state.cardNumber}`
	end

	local view = {} :: View
	view.root = root

	-- Bidding is open on a card. Returns the title and subtitle for the panel.
	function view.ShowBidding(state: { [string]: any }, isCurrent: () -> boolean): (string, string)
		local players = state.players :: { PlayerState }
		local me = findMe(players)
		local highestBid = state.highestBid :: number
		local isHighest = state.highestBidderUserId == localPlayer.UserId

		setCard(state.card :: CardView.CardInfo)
		if highestBid > 0 then
			local bidder = if isHighest then "You" else state.highestBidderName
			bidLabel.Text = `Current bid: {money(highestBid)} by {bidder}`
		else
			bidLabel.Text = "No bids yet"
		end
		budgetsLabel.Text = getBudgetsText(players)

		local hasAllCards = me ~= nil and me.cardCount >= Config.CardsPerPlayer
		local canAct = me ~= nil and not me.passed and not isHighest and not hasAllCards
		for increment, button in bidButtons do
			setEnabled(button, canAct and me ~= nil and me.budget >= highestBid + increment)
		end
		setEnabled(passButton, canAct)

		-- Countdown to the server's deadline (it moves when someone bids).
		local endsAt = state.endsAt :: number
		task.spawn(function()
			while isCurrent() do
				local left = math.max(0, endsAt - workspace:GetServerTimeNow())
				timer.Text = `{math.ceil(left)}s`
				timer.TextColor3 = if left <= LOW_TIME_SECONDS then COLORS.warning else COLORS.gold
				if left <= 0 then
					break
				end
				task.wait(0.1)
			end
		end)

		local subtitle
		if hasAllCards then
			subtitle = `You have all {Config.CardsPerPlayer} cards.`
		elseif me and me.passed then
			subtitle = "You passed on this card."
		elseif isHighest then
			subtitle = "You have the highest bid."
		else
			subtitle = "Raise the bid or pass."
		end
		return getTitle(state), subtitle
	end

	-- The card was sold (or nobody bid). Returns the title and subtitle for the panel.
	function view.ShowSold(state: { [string]: any }): (string, string)
		setCard(state.card :: CardView.CardInfo)
		for _, button in bidButtons do
			setEnabled(button, false)
		end
		setEnabled(passButton, false)
		budgetsLabel.Text = getBudgetsText(state.players :: { PlayerState })
		timer.TextColor3 = COLORS.gold

		if state.winnerUserId then
			local winner = if state.winnerUserId == localPlayer.UserId then "You" else state.winnerName
			timer.Text = "SOLD!"
			bidLabel.Text = `{winner} bought it for {money(state.price)}`
		else
			timer.Text = "NO SALE"
			bidLabel.Text = "Nobody bid: the card is discarded"
		end
		return getTitle(state), if state.continues then "Next card coming up..." else "That was the last card."
	end

	return view
end

return AuctionView
