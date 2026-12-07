--!strict
-- Routes match snapshots to the universe vote, auction, and match status screens.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local UI = script.Parent.Parent.UI
local AuctionView = require(UI.AuctionView)
local BattleView = require(UI.BattleView)
local PlacementView = require(UI.PlacementView)
local Theme = require(UI.Theme)
local UniverseView = require(UI.UniverseView)

local COLORS = Theme.Colors
local player = Players.LocalPlayer

local MatchController = {}
local remotes: { [string]: RemoteEvent } = {}
local version = 0 -- A new snapshot stops the previous countdown.

local function fire(remoteName: string, ...: any)
	local remote = remotes[remoteName]
	if remote then
		remote:FireServer(...)
	end
end

local gui = Instance.new("ScreenGui")
gui.Name = "MatchUI"
gui.ResetOnSpawn = false
gui.Enabled = false

local universeView = UniverseView.new(gui, function(universeId: string)
	fire("CastUniverseVote", universeId)
end)
local auctionView = AuctionView.new(gui, {
	onBid = function(increment: number)
		fire("PlaceBid", increment)
	end,
	onPass = function()
		fire("PassCard")
	end,
})

local battleView = BattleView.new(gui, {
	onRematch = function()
		fire("RequestRematch")
	end,
	onLeave = function()
		fire("LeaveTable")
	end,
})

local placementPanel = Theme.MakeFrame(gui, "PlacementPanel", COLORS.cream, 16)
placementPanel.AnchorPoint = Vector2.new(0.5, 0.5)
placementPanel.Position = UDim2.fromScale(0.5, 0.5)
placementPanel.Size = UDim2.fromScale(0.94, 0.84)
placementPanel.Visible = false
Theme.AddStroke(placementPanel, 3)
local placementLimit = Instance.new("UISizeConstraint")
placementLimit.MaxSize = Vector2.new(960, 520)
placementLimit.Parent = placementPanel
local placementTitle = Theme.MakeLabel(placementPanel, "Title", Theme.DisplayFont, COLORS.ink, 34)
placementTitle.Position = UDim2.fromScale(0.04, 0.025)
placementTitle.Size = UDim2.fromScale(0.92, 0.12)
local placementSubtitle = Theme.MakeLabel(placementPanel, "Subtitle", Enum.Font.GothamBold, COLORS.ink, 18)
placementSubtitle.Position = UDim2.fromScale(0.04, 0.15)
placementSubtitle.Size = UDim2.fromScale(0.92, 0.11)
placementSubtitle.TextWrapped = true
local placementView = PlacementView.new(placementPanel, function(cardId: string, categoryId: string)
	fire("PlaceCard", cardId, categoryId)
end)

local cancelled = Theme.MakeFrame(gui, "Cancelled", COLORS.cream, 22)
cancelled.AnchorPoint = Vector2.new(0.5, 0.5)
cancelled.Position = UDim2.fromScale(0.5, 0.5)
cancelled.Size = UDim2.new(1, -28, 0, 164)
cancelled.Visible = false
Theme.AddStroke(cancelled, 3)

local panelLimit = Instance.new("UISizeConstraint")
panelLimit.MaxSize = Vector2.new(510, 164)
panelLimit.Parent = cancelled

local title = Theme.MakeLabel(cancelled, "Title", Theme.DisplayFont, COLORS.berry, 38)
title.Position = UDim2.fromOffset(14, 14)
title.Size = UDim2.new(1, -28, 0, 50)
title.Text = "Match cancelled"

local reason = Theme.MakeLabel(cancelled, "Reason", Enum.Font.GothamBold, COLORS.ink, 20)
reason.Position = UDim2.fromOffset(16, 73)
reason.Size = UDim2.new(1, -32, 0, 72)
reason.TextWrapped = true

-- Quit button, shown during a match (the result screen has its own Leave button).
-- Jumping is off during a match, so this is the way out. Tap twice to confirm, so a
-- stray tap doesn't end the match for both players.
local QUIT_CONFIRM_SECONDS = 3
local quitButton = Instance.new("TextButton")
quitButton.Name = "Quit"
quitButton.AnchorPoint = Vector2.new(1, 0)
quitButton.Position = UDim2.new(1, -12, 0, 10)
quitButton.Size = UDim2.fromOffset(112, 44)
quitButton.BackgroundColor3 = Color3.fromRGB(255, 95, 95)
quitButton.Font = Theme.DisplayFont
quitButton.TextColor3 = COLORS.white
quitButton.TextScaled = true
quitButton.Text = "QUIT"
quitButton.ZIndex = 50
quitButton.Visible = false
Theme.AddCorner(quitButton, 12)
Theme.AddStroke(quitButton, 3, COLORS.ink)
local quitPadding = Instance.new("UIPadding")
quitPadding.PaddingTop = UDim.new(0, 8)
quitPadding.PaddingBottom = UDim.new(0, 8)
quitPadding.PaddingLeft = UDim.new(0, 8)
quitPadding.PaddingRight = UDim.new(0, 8)
quitPadding.Parent = quitButton
quitButton.Parent = gui

local quitArmedAt = 0
local function resetQuit()
	quitArmedAt = 0
	quitButton.Text = "QUIT"
	quitButton.BackgroundColor3 = Color3.fromRGB(255, 95, 95)
end
quitButton.Activated:Connect(function()
	if os.clock() - quitArmedAt < QUIT_CONFIRM_SECONDS then
		resetQuit()
		fire("LeaveTable")
		return
	end
	quitArmedAt = os.clock()
	quitButton.Text = "SURE?"
	quitButton.BackgroundColor3 = Color3.fromRGB(200, 40, 70)
	task.delay(QUIT_CONFIRM_SECONDS, function()
		if quitArmedAt ~= 0 and os.clock() - quitArmedAt >= QUIT_CONFIRM_SECONDS then
			resetQuit()
		end
	end)
end)

local function showContent(content: GuiObject)
	for _, area in { universeView.root, auctionView.root, placementPanel, battleView.root, cancelled } do
		area.Visible = area == content
	end
end

local function hideLater(myVersion: number, seconds: number)
	task.delay(seconds, function()
		if version == myVersion then
			gui.Enabled = false
		end
	end)
end

local function onMatchUpdated(state: { [string]: any })
	-- Rematch votes only update the result screen that is already showing.
	if state.phase == "RematchUpdated" then
		if gui.Enabled then
			battleView.UpdateRematch(state :: BattleView.RematchState)
		end
		return
	end

	version += 1
	local myVersion = version
	local function isCurrent(): boolean
		return version == myVersion
	end
	gui.Enabled = true
	local inMatch = state.phase ~= "BattleResult"
		and state.phase ~= "ForfeitWin"
		and state.phase ~= "Cancelled"
		and state.phase ~= "Closed"
	if inMatch ~= quitButton.Visible then
		resetQuit()
	end
	quitButton.Visible = inMatch

	if state.phase == "UniverseVote" then
		showContent(universeView.root)
		universeView.ShowVote(state :: UniverseView.VoteState, isCurrent)
	elseif state.phase == "UniverseResult" then
		showContent(universeView.root)
		universeView.ShowResult(state :: UniverseView.ResultState)
	elseif state.phase == "Auction" then
		showContent(auctionView.root)
		auctionView.ShowBidding(state :: AuctionView.BiddingState, isCurrent)
	elseif state.phase == "AuctionSold" then
		showContent(auctionView.root)
		auctionView.ShowSold(state :: AuctionView.SoldState)
	elseif state.phase == "AuctionDone" then
		showContent(auctionView.root)
		auctionView.ShowSummary(state :: AuctionView.SummaryState)
	elseif state.phase == "Placement" or state.phase == "PlacementReveal" or state.phase == "PlacementDone" then
		showContent(placementPanel)
		placementTitle.Text, placementSubtitle.Text = placementView.Show(state :: PlacementView.State, isCurrent)
	elseif state.phase == "BattleIntro" then
		showContent(battleView.root)
		battleView.ShowIntro(state.fighters)
	elseif state.phase == "BattleClash" then
		showContent(battleView.root)
		battleView.ShowClash(state.index, state.clash, isCurrent)
	elseif state.phase == "BattleResult" then
		showContent(battleView.root)
		battleView.ShowResult(state :: BattleView.ResultState, isCurrent)
	elseif state.phase == "ForfeitWin" then
		showContent(battleView.root)
		battleView.ShowForfeit(state :: BattleView.ForfeitState, isCurrent)
	elseif state.phase == "Cancelled" then
		showContent(cancelled)
		reason.Text = state.reason
		hideLater(myVersion, Config.MatchMessageSeconds)
	else
		gui.Enabled = false
	end
end

function MatchController.Init() end

-- While a match screen is open the 3D world behind it is blurred (see "Look & feel").
-- Created on this client only, so it never affects other players.
local blur = Instance.new("BlurEffect")
blur.Name = "MatchBlur"
blur.Size = 0
blur.Parent = Lighting
gui:GetPropertyChangedSignal("Enabled"):Connect(function()
	TweenService:Create(blur, TweenInfo.new(0.25), { Size = if gui.Enabled then 16 else 0 }):Play()
end)

function MatchController.Start()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
	for _, name in { "CastUniverseVote", "PlaceBid", "PassCard", "PlaceCard", "RequestRematch", "LeaveTable" } do
		remotes[name] = remotesFolder:WaitForChild(name) :: RemoteEvent
	end
	local matchUpdated = remotesFolder:WaitForChild("MatchUpdated") :: RemoteEvent

	gui.Parent = player:WaitForChild("PlayerGui")
	matchUpdated.OnClientEvent:Connect(onMatchUpdated)
end

return MatchController
