--!strict
-- The placement screen: five category slots on top, your cards below. Click a card, then
-- a category, to place it (clicking a filled slot picks up its card to move it; placing
-- onto a filled slot swaps). "Lock in" once all cards are placed. Stats stay hidden.
-- Clicks only send requests; the server decides. MatchController shows this inside the
-- match panel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Categories = require(ReplicatedStorage.Shared.Categories)
local CardView = require(script.Parent.CardView)
local Theme = require(script.Parent.Theme)

local COLORS = Theme.Colors
local SLOT_GAP = 10
local HAND_GAP = 8
local LOW_TIME_SECONDS = 5 -- the timer turns red below this

export type Callbacks = {
	onPlace: (cardId: string, categoryId: string) -> (),
	onLockIn: () -> (),
}

type PlayerProgress = { userId: number, name: string, placedCount: number, cardCount: number, lockedIn: boolean }

export type View = {
	root: Frame,
	ShowPlacement: (state: { [string]: any }, isCurrent: () -> boolean) -> (string, string),
	ShowResult: (state: { [string]: any }) -> (string, string),
}

local PlacementView = {}

local localPlayer = Players.LocalPlayer

local function clearGuiChildren(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function makeRow(parent: Instance, name: string, gap: number): Frame
	local row = Instance.new("Frame")
	row.Name = name
	row.BackgroundTransparency = 1
	row.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, gap)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	return row
end

local function placeCardIn(parent: Instance, card: CardView.CardInfo)
	local cardFrame = CardView.Create(card)
	cardFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	cardFrame.Position = UDim2.fromScale(0.5, 0.5)
	cardFrame.Parent = parent
end

-- Builds the placement screen inside `parent`, hidden until MatchController shows it.
function PlacementView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "Placement"
	root.BackgroundTransparency = 1
	root.Position = UDim2.fromOffset(20, 96)
	root.Size = UDim2.new(1, -40, 1, -112)
	root.Visible = false
	root.Parent = parent

	local slotsRow = makeRow(root, "Slots", SLOT_GAP)
	slotsRow.Size = UDim2.fromScale(1, 0.55)

	local handRow = makeRow(root, "Hand", HAND_GAP)
	handRow.Position = UDim2.fromScale(0, 0.6)
	handRow.Size = UDim2.fromScale(0.78, 0.4)

	local timer = Theme.MakeLabel(root, "Timer", Enum.Font.GothamBlack, COLORS.berry, 40)
	timer.Position = UDim2.fromScale(0.8, 0.62)
	timer.Size = UDim2.fromScale(0.2, 0.14)

	local lockButton = Instance.new("TextButton")
	lockButton.Name = "LockIn"
	lockButton.Position = UDim2.fromScale(0.8, 0.78)
	lockButton.Size = UDim2.fromScale(0.2, 0.2)
	lockButton.Font = Enum.Font.GothamBold
	lockButton.TextColor3 = COLORS.ink
	lockButton.TextScaled = true
	lockButton.Text = "Lock in"
	lockButton.Parent = root
	Theme.AddCorner(lockButton, 10)
	local lockPadding = Instance.new("UIPadding")
	lockPadding.PaddingTop = UDim.new(0.2, 0)
	lockPadding.PaddingBottom = UDim.new(0.2, 0)
	lockPadding.Parent = lockButton
	local lockEnabled = false
	lockButton.Activated:Connect(function()
		if lockEnabled then
			callbacks.onLockIn()
		end
	end)

	local function setLockEnabled(isEnabled: boolean)
		lockEnabled = isEnabled
		lockButton.AutoButtonColor = isEnabled
		lockButton.BackgroundColor3 = if isEnabled then COLORS.mint else COLORS.disabled
		lockButton.TextTransparency = if isEnabled then 0 else 0.6
	end

	-- What the screen currently shows, so a local click (select a card) can re-render.
	local lastState: { [string]: any }? = nil
	local selectedCardId: string? = nil
	local interactive = false
	local render: (state: { [string]: any }) -> ()

	local function findCard(cards: { CardView.CardInfo }, cardId: string): CardView.CardInfo?
		for _, card in cards do
			if card.id == cardId then
				return card
			end
		end
		return nil
	end

	local function makeSlot(category: Categories.Category, order: number, card: CardView.CardInfo?, isRandom: boolean)
		local slot = Instance.new("TextButton")
		slot.Name = category.id
		slot.LayoutOrder = order
		slot.Size = UDim2.new(0.2, -SLOT_GAP * 4 / 5, 1, 0)
		slot.BackgroundColor3 = COLORS.lavender
		slot.AutoButtonColor = interactive
		slot.Text = ""
		Theme.AddCorner(slot, 10)
		if card and card.id == selectedCardId then
			Theme.AddStroke(slot, 3)
		end

		local header = Theme.MakeLabel(slot, "Header", Enum.Font.GothamBold, COLORS.berry, 20)
		header.Position = UDim2.fromScale(0.05, 0.02)
		header.Size = UDim2.fromScale(0.9, 0.14)
		header.Text = if isRandom then `{category.name} (random)` else category.name

		local cardArea = Instance.new("Frame")
		cardArea.Name = "CardArea"
		cardArea.BackgroundTransparency = 1
		cardArea.Position = UDim2.fromScale(0.05, 0.18)
		cardArea.Size = UDim2.fromScale(0.9, 0.8)
		cardArea.Parent = slot
		if card then
			placeCardIn(cardArea, card)
		else
			local empty = Theme.MakeLabel(cardArea, "Empty", Enum.Font.Gotham, COLORS.muted, 18)
			empty.Size = UDim2.fromScale(1, 1)
			empty.Text = if selectedCardId and interactive then "Place here" else "Empty"
		end

		slot.Activated:Connect(function()
			if not interactive then
				return
			end
			if selectedCardId then
				callbacks.onPlace(selectedCardId, category.id)
				selectedCardId = nil
			elseif card then
				selectedCardId = card.id -- pick up this card to move it
			end
			if lastState then
				render(lastState)
			end
		end)
		slot.Parent = slotsRow
	end

	local function makeHandCard(card: CardView.CardInfo, order: number)
		local button = Instance.new("TextButton")
		button.Name = card.id
		button.LayoutOrder = order
		button.Size = UDim2.new(0.2, -HAND_GAP * 4 / 5, 1, 0)
		button.BackgroundColor3 = COLORS.berry
		button.BackgroundTransparency = if card.id == selectedCardId then 0.55 else 1
		button.AutoButtonColor = false
		button.Text = ""
		Theme.AddCorner(button, 10)
		placeCardIn(button, card)

		button.Activated:Connect(function()
			if not interactive then
				return
			end
			selectedCardId = if selectedCardId == card.id then nil else card.id
			if lastState then
				render(lastState)
			end
		end)
		button.Parent = handRow
	end

	-- Draws the slots and the hand from a state with `cards` and `placements`.
	function render(state: { [string]: any })
		lastState = state
		local cards = state.cards :: { CardView.CardInfo }
		local placements = state.placements :: { [string]: string }
		local randomIds = (state.autoPlaced or {}) :: { string }

		local cardInCategory: { [string]: string } = {}
		for cardId, categoryId in placements do
			cardInCategory[categoryId] = cardId
		end

		clearGuiChildren(slotsRow)
		for order, category in Categories do
			local cardId = cardInCategory[category.id]
			local card = if cardId then findCard(cards, cardId) else nil
			makeSlot(category, order, card, cardId ~= nil and table.find(randomIds, cardId) ~= nil)
		end

		clearGuiChildren(handRow)
		for order, card in cards do
			if not placements[card.id] then
				makeHandCard(card, order)
			end
		end
	end

	local view = {} :: View
	view.root = root

	-- Placement is open. Returns the title and subtitle for the panel.
	function view.ShowPlacement(state: { [string]: any }, isCurrent: () -> boolean): (string, string)
		local cards = state.cards :: { CardView.CardInfo }
		local placements = state.placements :: { [string]: string }
		local lockedIn = state.lockedIn == true
		interactive = not lockedIn

		-- Forget the selection if that card no longer exists or the player locked in.
		if lockedIn or (selectedCardId and not findCard(cards, selectedCardId)) then
			selectedCardId = nil
		end
		render(state)

		local placedCount = 0
		for _ in placements do
			placedCount += 1
		end
		lockButton.Visible = true
		lockButton.Text = if lockedIn then "Locked in" else "Lock in"
		setLockEnabled(not lockedIn and placedCount == #cards)

		local endsAt = state.endsAt :: number
		task.spawn(function()
			while isCurrent() do
				local left = math.max(0, endsAt - workspace:GetServerTimeNow())
				timer.Text = `{math.ceil(left)}s`
				timer.TextColor3 = if left <= LOW_TIME_SECONDS then COLORS.berry else COLORS.berry
				if left <= 0 then
					break
				end
				task.wait(0.1)
			end
		end)

		local others = {}
		for _, progress in state.players :: { PlayerProgress } do
			if progress.userId ~= localPlayer.UserId then
				local status = if progress.lockedIn
					then "locked in"
					else `{progress.placedCount}/{progress.cardCount} placed`
				table.insert(others, `{progress.name}: {status}`)
			end
		end

		local hint
		if lockedIn then
			hint = "Locked in. Waiting for the others..."
		elseif placedCount == #cards then
			hint = "All cards placed. Lock in, or keep swapping."
		elseif selectedCardId then
			hint = "Now click a category for that card."
		else
			hint = "Click a card, then a category. Unplaced cards go in at random."
		end
		return "Placement: one card per category", `{hint}   ·   {table.concat(others, "   ·   ")}`
	end

	-- Placement is over: shows the final lineup. Returns the title and subtitle.
	function view.ShowResult(state: { [string]: any }): (string, string)
		interactive = false
		selectedCardId = nil
		render(state)
		lockButton.Visible = false
		timer.TextColor3 = COLORS.berry
		timer.Text = "Done"

		local randomCount = #((state.autoPlaced or {}) :: { string })
		local subtitle = if randomCount == 0
			then "Every card is where you put it."
			else `{randomCount} card(s) were placed at random when time ran out.`
		return "Your lineup", subtitle
	end

	return view
end

return PlacementView
