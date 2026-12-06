--!strict
-- Match screens: shows what the server sends through MatchUpdated, one screen per
-- phase: the universe vote, its result, the auction (AuctionView), the end-of-auction
-- summary, placement (PlacementView), and a "match cancelled" message. The UI is built
-- in code. Buttons only send requests (vote, bid, pass, place, lock in); the server
-- decides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local UI = script.Parent.Parent.UI
local AuctionView = require(UI.AuctionView)
local CardView = require(UI.CardView)
local PlacementView = require(UI.PlacementView)
local Theme = require(UI.Theme)

local player = Players.LocalPlayer
local COLORS = Theme.Colors
local money = Theme.FormatMoney

type VoteOption = { id: string, name: string, cardCount: number }
type PlayerVote = { userId: number, name: string, vote: string? }
type PlayerSummary = {
	userId: number,
	name: string,
	budget: number,
	cards: { CardView.CardInfo },
	dealtCount: number,
}

local OPTION_GAP = 12
local CARD_GAP = 10

local MatchController = {}

local remotes: { [string]: RemoteEvent } = {}
local version = 0 -- goes up on every update, so timers from older screens stop

local function fire(remoteName: string, ...: any)
	local remote = remotes[remoteName]
	if remote then
		remote:FireServer(...)
	end
end

local function makeContentFrame(parent: Instance, name: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.Position = UDim2.fromOffset(20, 96)
	frame.Size = UDim2.new(1, -40, 1, -140)
	frame.Visible = false
	frame.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	return frame
end

-- The panel and every content area. Only one content area is visible at a time.
local gui = Instance.new("ScreenGui")
gui.Name = "MatchUI"
gui.ResetOnSpawn = false
gui.Enabled = false

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.7, 0.6)
panel.BackgroundColor3 = COLORS.panel
panel.BackgroundTransparency = 0.05
panel.Parent = gui
Theme.AddCorner(panel, 16)
Theme.AddStroke(panel, 2)
local panelLimit = Instance.new("UISizeConstraint")
panelLimit.MinSize = Vector2.new(320, 260)
panelLimit.MaxSize = Vector2.new(960, 500)
panelLimit.Parent = panel

local title = Theme.MakeLabel(panel, "Title", Enum.Font.GothamBold, COLORS.gold, 34)
title.Position = UDim2.fromOffset(20, 16)
title.Size = UDim2.new(1, -40, 0, 40)

local subtitle = Theme.MakeLabel(panel, "Subtitle", Enum.Font.Gotham, COLORS.muted, 20)
subtitle.Position = UDim2.fromOffset(20, 60)
subtitle.Size = UDim2.new(1, -40, 0, 24)

local footer = Theme.MakeLabel(panel, "Footer", Enum.Font.Gotham, COLORS.muted, 18)
footer.Position = UDim2.new(0, 20, 1, -38)
footer.Size = UDim2.new(1, -40, 0, 24)

local optionsFrame = makeContentFrame(panel, "Options")
local optionsLayout = optionsFrame:FindFirstChildOfClass("UIListLayout") :: UIListLayout
optionsLayout.Padding = UDim.new(0, OPTION_GAP)

local cardsFrame = makeContentFrame(panel, "Cards")
local cardsLayout = cardsFrame:FindFirstChildOfClass("UIListLayout") :: UIListLayout
cardsLayout.Padding = UDim.new(0, CARD_GAP)

local message = Theme.MakeLabel(panel, "Message", Enum.Font.GothamBold, COLORS.text, 30)
message.Position = UDim2.fromOffset(20, 96)
message.Size = UDim2.new(1, -40, 1, -140)
message.TextWrapped = true
message.Visible = false

local auctionView = AuctionView.new(panel, {
	onBid = function(increment: number)
		fire("PlaceBid", increment)
	end,
	onPass = function()
		fire("PassCard")
	end,
})

local placementView = PlacementView.new(panel, {
	onPlace = function(cardId: string, categoryId: string)
		fire("PlaceCard", cardId, categoryId)
	end,
	onLockIn = function()
		fire("LockInPlacement")
	end,
})

local function clearChildren(frame: Frame)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Shows one content area of the panel and hides (and empties) the others.
local function showContent(content: GuiObject)
	for _, area in { optionsFrame, cardsFrame, message, auctionView.root, placementView.root } :: { GuiObject } do
		area.Visible = area == content
	end
	if content ~= optionsFrame then
		clearChildren(optionsFrame)
	end
	if content ~= cardsFrame then
		clearChildren(cardsFrame)
	end
	footer.Text = ""
end

local function hideLater(myVersion: number, seconds: number)
	task.delay(seconds, function()
		if version == myVersion then
			gui.Enabled = false
		end
	end)
end

local function showCards(cards: { CardView.CardInfo })
	clearChildren(cardsFrame)
	for index, card in cards do
		-- Each card gets an equal slot; CardView keeps card proportions inside it.
		local slot = Instance.new("Frame")
		slot.Name = `Slot{index}`
		slot.LayoutOrder = index
		slot.BackgroundTransparency = 1
		slot.Size = UDim2.new(1 / #cards, -CARD_GAP * (#cards - 1) / #cards, 1, 0)
		slot.Parent = cardsFrame

		local cardFrame = CardView.Create(card)
		cardFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		cardFrame.Position = UDim2.fromScale(0.5, 0.5)
		cardFrame.Parent = slot
	end
end

-- Universe vote ------------------------------------------------------------------------

local function makeOptionButton(option: VoteOption, index: number, total: number, voters: { string }, isMine: boolean)
	local button = Instance.new("TextButton")
	button.Name = option.id
	button.LayoutOrder = index
	button.Size = UDim2.new(1 / total, -OPTION_GAP * (total - 1) / total, 1, 0)
	button.BackgroundColor3 = if isMine then COLORS.selected else COLORS.button
	button.AutoButtonColor = true
	button.Text = ""
	Theme.AddCorner(button, 12)
	if isMine then
		Theme.AddStroke(button, 2)
	end

	local name = Theme.MakeLabel(button, "Name", Enum.Font.GothamBold, COLORS.text, 26)
	name.Position = UDim2.new(0, 8, 0.12, 0)
	name.Size = UDim2.new(1, -16, 0.3, 0)
	name.Text = option.name

	local cards = Theme.MakeLabel(button, "Cards", Enum.Font.Gotham, COLORS.muted, 18)
	cards.Position = UDim2.new(0, 8, 0.45, 0)
	cards.Size = UDim2.new(1, -16, 0.14, 0)
	cards.Text = `{option.cardCount} cards`

	local votersLabel = Theme.MakeLabel(button, "Voters", Enum.Font.GothamBold, COLORS.gold, 18)
	votersLabel.Position = UDim2.new(0, 8, 0.7, 0)
	votersLabel.Size = UDim2.new(1, -16, 0.18, 0)
	votersLabel.Text = table.concat(voters, ", ")

	button.Activated:Connect(function()
		fire("CastUniverseVote", option.id)
	end)
	button.Parent = optionsFrame
end

local function showVote(state: { [string]: any }, myVersion: number)
	local options = state.options :: { VoteOption }
	local playerVotes = state.players :: { PlayerVote }
	local endsAt = state.endsAt :: number
	local myVote: string? = nil
	for _, playerVote in playerVotes do
		if playerVote.userId == player.UserId then
			myVote = playerVote.vote
		end
	end

	title.Text = "Choose the universe"
	showContent(optionsFrame)
	clearChildren(optionsFrame)
	for index, option in options do
		local voters = {}
		for _, playerVote in playerVotes do
			if playerVote.vote == option.id then
				table.insert(voters, if playerVote.userId == player.UserId then "You" else playerVote.name)
			end
		end
		makeOptionButton(option, index, #options, voters, option.id == myVote)
	end

	-- Countdown until the server closes the vote (server clock, same for everyone).
	task.spawn(function()
		while version == myVersion do
			local left = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
			subtitle.Text = if myVote then `You voted. {left}s left` else `{state.tableName}: {left}s left to vote`
			if left == 0 then
				break
			end
			task.wait(0.2)
		end
	end)
end

local function showVoteResult(state: { [string]: any })
	title.Text = `Universe: {state.universeName}`
	if state.noVotes then
		subtitle.Text = "Nobody voted, so it's the Multiverse."
	elseif state.wasTie then
		subtitle.Text = "It was a tie, so the universe was picked at random."
	else
		subtitle.Text = "Chosen by vote."
	end
	showContent(message)
	message.Text = `Get ready: the auction starts in a moment. You have {money(Config.StartingBudget)} to spend.`
end

-- Auction ------------------------------------------------------------------------------

local function showAuction(state: { [string]: any }, myVersion: number)
	showContent(auctionView.root)
	title.Text, subtitle.Text = auctionView.ShowBidding(state, function()
		return version == myVersion
	end)
end

local function showSold(state: { [string]: any })
	showContent(auctionView.root)
	title.Text, subtitle.Text = auctionView.ShowSold(state)
end

local function showAuctionDone(state: { [string]: any })
	local summaries = state.players :: { PlayerSummary }
	local mine: PlayerSummary? = nil
	local parts = {}
	for _, summary in summaries do
		local isMe = summary.userId == player.UserId
		if isMe then
			mine = summary
		end
		local name = if isMe then "You" else summary.name
		local dealt = if summary.dealtCount > 0 then ` ({summary.dealtCount} dealt)` else ""
		table.insert(parts, `{name}: {#summary.cards} cards{dealt}, {money(summary.budget)} left`)
	end

	title.Text = "Auction over"
	subtitle.Text = table.concat(parts, "   ·   ")
	if mine and #mine.cards > 0 then
		showContent(cardsFrame)
		showCards(mine.cards)
	else
		showContent(message)
		message.Text = "You have no cards."
	end
	local dealtNote = ""
	if mine and mine.dealtCount > 0 then
		dealtNote = `{mine.dealtCount} of them were dealt to you at random, for free. `
	end
	footer.Text = `Your cards. {dealtNote}Placement starts in a moment.`
end

-- Placement ----------------------------------------------------------------------------

local function showPlacement(state: { [string]: any }, myVersion: number)
	showContent(placementView.root)
	title.Text, subtitle.Text = placementView.ShowPlacement(state, function()
		return version == myVersion
	end)
end

local function showPlacementDone(state: { [string]: any }, myVersion: number)
	showContent(placementView.root)
	title.Text, subtitle.Text = placementView.ShowResult(state)
	footer.Text = "Stats are revealed in the battle, which comes next (not built yet)."
	hideLater(myVersion, Config.PlacementResultSeconds)
end

-- Routing ------------------------------------------------------------------------------

local function showCancelled(state: { [string]: any }, myVersion: number)
	title.Text = "Match cancelled"
	subtitle.Text = ""
	showContent(message)
	message.Text = `The match was cancelled: {state.reason}.`
	hideLater(myVersion, Config.MatchMessageSeconds)
end

local function onMatchUpdated(state: { [string]: any })
	version += 1
	local myVersion = version
	gui.Enabled = true
	if state.phase == "UniverseVote" then
		showVote(state, myVersion)
	elseif state.phase == "UniverseResult" then
		showVoteResult(state)
	elseif state.phase == "Auction" then
		showAuction(state, myVersion)
	elseif state.phase == "AuctionSold" then
		showSold(state)
	elseif state.phase == "AuctionDone" then
		showAuctionDone(state)
	elseif state.phase == "Placement" then
		showPlacement(state, myVersion)
	elseif state.phase == "PlacementDone" then
		showPlacementDone(state, myVersion)
	elseif state.phase == "Cancelled" then
		showCancelled(state, myVersion)
	else
		gui.Enabled = false
	end
end

function MatchController.Init() end

function MatchController.Start()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
	for _, name in { "CastUniverseVote", "PlaceBid", "PassCard", "PlaceCard", "LockInPlacement" } do
		remotes[name] = remotesFolder:WaitForChild(name) :: RemoteEvent
	end
	local matchUpdated = remotesFolder:WaitForChild("MatchUpdated") :: RemoteEvent

	gui.Parent = player:WaitForChild("PlayerGui")
	matchUpdated.OnClientEvent:Connect(onMatchUpdated)
end

return MatchController
