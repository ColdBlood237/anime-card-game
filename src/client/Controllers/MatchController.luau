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
local Style = require(UI.Style)
local Theme = require(UI.Theme)
local UniverseView = require(UI.UniverseView)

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

-- Placement floats over the blurred world (no panel), like every match screen.
local placementPanel = Theme.MakeFrame(gui, "PlacementPanel", nil, 0)
placementPanel.AnchorPoint = Vector2.new(0.5, 0.5)
placementPanel.Position = UDim2.fromScale(0.5, 0.5)
placementPanel.Size = UDim2.fromScale(0.98, 0.97)
placementPanel.Visible = false
local placementLimit = Instance.new("UISizeConstraint")
placementLimit.MaxSize = Vector2.new(1180, 640)
placementLimit.Parent = placementPanel
local placementTitle = Style.Text(placementPanel, "Title", 52, Style.Colors.white)
placementTitle.Position = UDim2.fromScale(0.17, 0.01)
placementTitle.Size = UDim2.fromScale(0.66, 0.11)
local placementSubtitle = Style.Text(placementPanel, "Subtitle", 22, Style.Colors.yellow, Style.LabelFont)
placementSubtitle.Position = UDim2.fromScale(0.17, 0.12)
placementSubtitle.Size = UDim2.fromScale(0.66, 0.07)
placementSubtitle.TextWrapped = true
local placementView = PlacementView.new(placementPanel, function(cardId: string, categoryId: string)
	fire("PlaceCard", cardId, categoryId)
end)

local cancelled = Style.Panel(gui, "Cancelled", Color3.fromRGB(255, 120, 110), Style.Colors.redDark, 20)
cancelled.AnchorPoint = Vector2.new(0.5, 0.5)
cancelled.Position = UDim2.fromScale(0.5, 0.5)
cancelled.Size = UDim2.new(1, -28, 0, 170)
cancelled.Visible = false

local panelLimit = Instance.new("UISizeConstraint")
panelLimit.MaxSize = Vector2.new(540, 170)
panelLimit.Parent = cancelled

local title = Style.Text(cancelled, "Title", 46, Style.Colors.white)
title.Position = UDim2.fromOffset(14, 12)
title.Size = UDim2.new(1, -28, 0, 58)
title.Text = "MATCH CANCELLED"

local reason = Style.Text(cancelled, "Reason", 24, Style.Colors.yellow)
reason.Position = UDim2.fromOffset(16, 78)
reason.Size = UDim2.new(1, -32, 0, 72)
reason.TextWrapped = true

-- Quit button, shown during a match (the result screen has its own Leave button).
-- Jumping is off during a match, so this is the way out. Tap twice to confirm, so a
-- stray tap doesn't end the match for both players.
local QUIT_CONFIRM_SECONDS = 3
local quitArmedAt = 0
local quit: Style.Button
local function resetQuit()
	quitArmedAt = 0
	quit.label.Text = "QUIT"
end
quit = Style.Button(gui, "Quit", "QUIT", "red", function()
	if os.clock() - quitArmedAt < QUIT_CONFIRM_SECONDS then
		resetQuit()
		fire("LeaveTable")
		return
	end
	quitArmedAt = os.clock()
	quit.label.Text = "SURE?"
	Style.Pop(quit.button)
	task.delay(QUIT_CONFIRM_SECONDS, function()
		if quitArmedAt ~= 0 and os.clock() - quitArmedAt >= QUIT_CONFIRM_SECONDS then
			resetQuit()
		end
	end)
end)
local quitButton = quit.button
quitButton.AnchorPoint = Vector2.new(1, 0)
quitButton.Position = UDim2.new(1, -12, 0, 10)
quitButton.Size = UDim2.fromOffset(116, 46)
quitButton.ZIndex = 50
quitButton.Visible = false
-- Keep the button's text and shine above it (they'd sit underneath at ZIndex 50).
for _, child in quitButton:GetChildren() do
	if child:IsA("GuiObject") then
		child.ZIndex = 51
	end
end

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
