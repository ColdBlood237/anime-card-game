--!strict
-- Routes match snapshots to the universe vote, auction, and match status screens.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ToolRules = require(ReplicatedStorage.Shared.MatchTools)
local Config = require(ReplicatedStorage.Shared.Config)
local UI = script.Parent.Parent.UI
local AuctionView = require(UI.AuctionView)
local BattleView = require(UI.BattleView)
local PhaseTransition = require(UI.PhaseTransition)
local PlacementView = require(UI.PlacementView)
local Style = require(UI.Style)
local UniverseView = require(UI.UniverseView)
local TutorialOverlay = require(UI.TutorialOverlay)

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
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false

local tutorialView = TutorialOverlay.new(gui, function()
	fire("TutorialAction", "Next")
end, function()
	fire("TutorialAction", "Skip")
end)

local universeView = UniverseView.new(gui, function(universeId: string)
	fire("CastUniverseVote", universeId)
end)
local battleView = BattleView.new(gui, {
	onRematch = function()
		fire("RequestRematch")
	end,
	onLeave = function()
		fire("LeaveTable")
	end,
	onTutorialNext = function()
		fire("TutorialAction", "Next")
	end,
})

-- Placement floats over the blurred world (no panel), like every match screen.
local placementPanel = Instance.new("CanvasGroup")
placementPanel.Name = "PlacementPanel"
placementPanel.BackgroundTransparency = 1
placementPanel.AnchorPoint = Vector2.new(0.5, 0.5)
placementPanel.Position = UDim2.fromScale(0.5, 0.5)
placementPanel.Size = UDim2.fromScale(0.98, 0.97)
placementPanel.Visible = false
placementPanel.Parent = gui
local placementLimit = Instance.new("UISizeConstraint")
placementLimit.MaxSize = Vector2.new(1510, 820)
placementLimit.Parent = placementPanel
local placementView = PlacementView.new(placementPanel, function(cardId: string, categoryId: string)
	fire("PlaceCard", cardId, categoryId)
end, function(kind: ToolRules.PaidBuildKind, rivalId: number?)
	fire("PaidBuildRequest", kind, rivalId)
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

local toolNote = Style.Text(gui, "ToolNotice", 19, Style.Colors.yellow)
toolNote.AnchorPoint = Vector2.new(0.5, 1)
toolNote.Position = UDim2.new(0.5, 0, 1, -60)
toolNote.Size = UDim2.new(0.60, 0, 0, 42)
toolNote.TextWrapped = true
toolNote.ZIndex = 70
toolNote.Text = ""
local noteVersion = 0

local function showToolNotice(message: string)
	noteVersion += 1
	local stamp = noteVersion
	toolNote.Text = message
	task.delay(3, function()
		if stamp == noteVersion then
			toolNote.Text = ""
		end
	end)
end

local auctionView = AuctionView.new(gui, {
	onBid = function(increment: number)
		fire("PlaceBid", increment)
	end,
	onPass = function()
		fire("PassCard")
	end,
	onPaidAuctionRequest = function(request)
		fire("PaidAuctionRequest", request)
	end,
})

local function showContent(content: GuiObject)
	if battleView.root.Visible and content ~= battleView.root then
		battleView.Reset()
	end
	for _, area in { universeView.root, auctionView.root, placementPanel, battleView.root, cancelled } do
		area.Visible = area == content
	end
end

local function revealBuild(opacity: number, showVs: boolean)
	if not placementPanel.Visible then
		showContent(placementPanel)
	end
	placementPanel.GroupTransparency = 1 - opacity
	placementView.SetVsVisible(showVs)
end

local phaseTransition = PhaseTransition.new(gui, {
	beginAuction = auctionView.BeginTransition,
	exitControls = auctionView.SetControlsExit,
	showRails = auctionView.SetRailsVisible,
	getRail = auctionView.GetCardSlot,
	revealBuild = revealBuild,
	getBuildSlot = placementView.GetFlightTarget,
	buildVs = placementView.Vs,
})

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
	if state.phase ~= "AuctionDone" then
		phaseTransition.Stop()
	end
	gui.Enabled = true

	if state.phase == "UniverseVote" then
		showContent(universeView.root)
		universeView.ShowVote(state :: UniverseView.VoteState, isCurrent)
	elseif state.phase == "UniverseResult" then
		showContent(universeView.root)
		universeView.ShowResult(state :: UniverseView.ResultState, isCurrent)
	elseif state.phase == "Auction" then
		showContent(auctionView.root)
		auctionView.ShowBidding(state :: AuctionView.BiddingState, isCurrent)
	elseif state.phase == "AuctionSold" then
		showContent(auctionView.root)
		auctionView.ShowSold(state :: AuctionView.SoldState)
	elseif state.phase == "AuctionDone" then
		placementView.Prepare(state.mode)
		showContent(auctionView.root)
		if not phaseTransition.PlayAuctionToBuild(state :: AuctionView.SummaryState, isCurrent) then
			revealBuild(1, true)
		end
	elseif
		state.phase == "PlacementRolling"
		or state.phase == "Placement"
		or state.phase == "PlacementReveal"
		or state.phase == "PlacementDone"
	then
		revealBuild(1, true)
		placementView.Show(state :: PlacementView.State)
	elseif state.phase == "BattleIntro" then
		showContent(battleView.root)
		battleView.ShowIntro(
			state.fighters,
			state.fightAt,
			isCurrent,
			state.tutorial ~= nil and state.tutorial.waitFor == "next"
		)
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
	elseif state.phase == "TutorialWaiting" then
		for _, area in { universeView.root, auctionView.root, placementPanel, battleView.root, cancelled } do
			area.Visible = false
		end
	else
		gui.Enabled = false
	end
	if state.phase == "TutorialWaiting" then
		tutorialView.Show({
			step = -1,
			text = state.message or "Finding a table for your first match…",
			target = "none",
			waitFor = "",
		}, nil)
	elseif gui.Enabled then
		local content: GuiObject? = if auctionView.root.Visible
			then auctionView.root
			elseif placementPanel.Visible then placementPanel
			else nil
		tutorialView.Show(state.tutorial, content)
	else
		tutorialView.Show(nil, nil)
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
	if not gui.Enabled then
		phaseTransition.Stop()
		battleView.Reset()
		placementView.Prepare(nil)
	end
	TweenService:Create(blur, TweenInfo.new(0.25), { Size = if gui.Enabled then 16 else 0 }):Play()
end)

function MatchController.Start()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
	for _, name in
		{
			"CastUniverseVote",
			"PlaceBid",
			"PassCard",
			"PlaceCard",
			"RequestRematch",
			"LeaveTable",
			"PaidBuildRequest",
			"PaidAuctionRequest",
			"TutorialAction",
		}
	do
		remotes[name] = remotesFolder:WaitForChild(name) :: RemoteEvent
	end
	local matchUpdated = remotesFolder:WaitForChild("MatchUpdated") :: RemoteEvent

	gui.Parent = player:WaitForChild("PlayerGui")
	matchUpdated.OnClientEvent:Connect(onMatchUpdated)
	local toolNoticeRemote = remotesFolder.MatchToolNotice :: RemoteEvent
	toolNoticeRemote.OnClientEvent:Connect(showToolNotice)
	local paidResult = remotesFolder:WaitForChild("PaidMatchResult") :: RemoteEvent
	paidResult.OnClientEvent:Connect(function(kind: ToolRules.PaidMatchKind, status: string, message: string?)
		if string.sub(kind, 1, 5) == "tower" then
			return -- Battle Tower tools: TowerController handles them
		elseif kind == "revealAll" or kind == "shuffle" then
			placementView.PurchaseResult(kind)
			if message then
				showToolNotice(message)
			end
		else
			auctionView.PaidAuctionPurchaseResult(kind, status, message)
		end
	end)
end

return MatchController
