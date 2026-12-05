--!strict
-- Match screens: shows what the server sends through MatchUpdated. For now: the
-- universe vote, its result with the cards drawn for the match, and a "match
-- cancelled" message. The UI is built in code; cards are drawn by CardView.
-- Clicking a universe only asks the server to count the vote; the server decides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CardView = require(script.Parent.Parent.UI.CardView)

local player = Players.LocalPlayer

type VoteOption = { id: string, name: string, cardCount: number }
type PlayerVote = { userId: number, name: string, vote: string? }

local COLORS = {
	panel = Color3.fromRGB(22, 17, 30),
	gold = Color3.fromRGB(232, 190, 90),
	text = Color3.fromRGB(242, 238, 230),
	muted = Color3.fromRGB(165, 155, 175),
	button = Color3.fromRGB(46, 38, 60),
	selected = Color3.fromRGB(122, 88, 32),
}
local OPTION_GAP = 12
local CARD_GAP = 10

local MatchController = {}

local castVote: RemoteEvent? = nil
local version = 0 -- goes up on every update, so timers from older screens stop

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: Instance, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.gold
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

local function makeLabel(parent: Instance, name: string, font: Enum.Font, color: Color3, maxSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextColor3 = color
	label.TextScaled = true
	label.Text = ""
	local sizeLimit = Instance.new("UITextSizeConstraint")
	sizeLimit.MaxTextSize = maxSize
	sizeLimit.Parent = label
	label.Parent = parent
	return label
end

local function buildUi(): (ScreenGui, TextLabel, TextLabel, Frame, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = "MatchUI"
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.7, 0.55)
	panel.BackgroundColor3 = COLORS.panel
	panel.BackgroundTransparency = 0.05
	panel.Parent = gui
	addCorner(panel, 16)
	addStroke(panel, 2)
	local panelLimit = Instance.new("UISizeConstraint")
	panelLimit.MinSize = Vector2.new(320, 240)
	panelLimit.MaxSize = Vector2.new(960, 480)
	panelLimit.Parent = panel

	local title = makeLabel(panel, "Title", Enum.Font.GothamBold, COLORS.gold, 34)
	title.Position = UDim2.fromOffset(20, 16)
	title.Size = UDim2.new(1, -40, 0, 40)

	local subtitle = makeLabel(panel, "Subtitle", Enum.Font.Gotham, COLORS.muted, 20)
	subtitle.Position = UDim2.fromOffset(20, 60)
	subtitle.Size = UDim2.new(1, -40, 0, 24)

	local options = Instance.new("Frame")
	options.Name = "Options"
	options.BackgroundTransparency = 1
	options.Position = UDim2.fromOffset(20, 100)
	options.Size = UDim2.new(1, -40, 1, -120)
	options.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, OPTION_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = options

	local message = makeLabel(panel, "Message", Enum.Font.GothamBold, COLORS.text, 30)
	message.Position = UDim2.fromOffset(20, 100)
	message.Size = UDim2.new(1, -40, 1, -120)
	message.TextWrapped = true

	local cards = Instance.new("Frame")
	cards.Name = "Cards"
	cards.BackgroundTransparency = 1
	cards.Position = UDim2.fromOffset(20, 96)
	cards.Size = UDim2.new(1, -40, 1, -140)
	cards.Parent = panel
	local cardsLayout = Instance.new("UIListLayout")
	cardsLayout.FillDirection = Enum.FillDirection.Horizontal
	cardsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cardsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cardsLayout.Padding = UDim.new(0, CARD_GAP)
	cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardsLayout.Parent = cards

	local footer = makeLabel(panel, "Footer", Enum.Font.Gotham, COLORS.muted, 18)
	footer.Position = UDim2.new(0, 20, 1, -38)
	footer.Size = UDim2.new(1, -40, 0, 24)

	return gui, title, subtitle, options, message, cards, footer
end

local screenGui, title, subtitle, optionsFrame, message, cardsFrame, footer = buildUi()

local function clearOptions()
	for _, child in optionsFrame:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
end

local function clearCards()
	for _, child in cardsFrame:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

-- Shows one content area of the panel and hides the others.
local function showContent(content: GuiObject?)
	for _, area in { optionsFrame, message, cardsFrame } :: { GuiObject } do
		area.Visible = area == content
	end
	if content ~= optionsFrame then
		clearOptions()
	end
	if content ~= cardsFrame then
		clearCards()
	end
	footer.Text = ""
end

local function showCards(cards: { CardView.CardInfo })
	clearCards()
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

local function hideLater(myVersion: number, seconds: number)
	task.delay(seconds, function()
		if version == myVersion then
			screenGui.Enabled = false
		end
	end)
end

local function getVoterNames(playerVotes: { PlayerVote }, optionId: string): { string }
	local names = {}
	for _, playerVote in playerVotes do
		if playerVote.vote == optionId then
			table.insert(names, if playerVote.userId == player.UserId then "You" else playerVote.name)
		end
	end
	return names
end

local function makeOptionButton(option: VoteOption, index: number, total: number, voters: { string }, isMine: boolean)
	local button = Instance.new("TextButton")
	button.Name = option.id
	button.LayoutOrder = index
	button.Size = UDim2.new(1 / total, -OPTION_GAP * (total - 1) / total, 1, 0)
	button.BackgroundColor3 = if isMine then COLORS.selected else COLORS.button
	button.AutoButtonColor = true
	button.Text = ""
	addCorner(button, 12)
	if isMine then
		addStroke(button, 2)
	end

	local name = makeLabel(button, "Name", Enum.Font.GothamBold, COLORS.text, 26)
	name.Position = UDim2.new(0, 8, 0.12, 0)
	name.Size = UDim2.new(1, -16, 0.3, 0)
	name.Text = option.name

	local cards = makeLabel(button, "Cards", Enum.Font.Gotham, COLORS.muted, 18)
	cards.Position = UDim2.new(0, 8, 0.45, 0)
	cards.Size = UDim2.new(1, -16, 0.14, 0)
	cards.Text = `{option.cardCount} cards`

	local votersLabel = makeLabel(button, "Voters", Enum.Font.GothamBold, COLORS.gold, 18)
	votersLabel.Position = UDim2.new(0, 8, 0.7, 0)
	votersLabel.Size = UDim2.new(1, -16, 0.18, 0)
	votersLabel.Text = table.concat(voters, ", ")

	button.Activated:Connect(function()
		if castVote then
			castVote:FireServer(option.id)
		end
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
	clearOptions()
	for index, option in options do
		makeOptionButton(option, index, #options, getVoterNames(playerVotes, option.id), option.id == myVote)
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

local function showResult(state: { [string]: any }, myVersion: number)
	title.Text = `Universe: {state.universeName}`
	if state.noVotes then
		subtitle.Text = "Nobody voted, so it's the Multiverse."
	elseif state.wasTie then
		subtitle.Text = "It was a tie, so the universe was picked at random."
	else
		subtitle.Text = "Chosen by vote."
	end
	showContent(cardsFrame)
	showCards(state.cards :: { CardView.CardInfo })
	footer.Text = "These cards go up for auction. The auction comes next (not built yet)."
	hideLater(myVersion, Config.CardPreviewSeconds)
end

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
	screenGui.Enabled = true
	if state.phase == "UniverseVote" then
		showVote(state, myVersion)
	elseif state.phase == "UniverseResult" then
		showResult(state, myVersion)
	elseif state.phase == "Cancelled" then
		showCancelled(state, myVersion)
	else
		screenGui.Enabled = false
	end
end

function MatchController.Init() end

function MatchController.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	castVote = remotes:WaitForChild("CastUniverseVote") :: RemoteEvent
	local matchUpdated = remotes:WaitForChild("MatchUpdated") :: RemoteEvent

	screenGui.Parent = player:WaitForChild("PlayerGui")
	matchUpdated.OnClientEvent:Connect(onMatchUpdated)
end

return MatchController
