--!strict
-- Routes match snapshots to the universe vote, auction, and match status screens.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local ToolRules = require(ReplicatedStorage.Shared.MatchTools)
local Config = require(ReplicatedStorage.Shared.Config)
local UI = script.Parent.Parent.UI
local AuctionView = require(UI.AuctionView)
local BattleView = require(UI.BattleView)
local PlacementView = require(UI.PlacementView)
local Style = require(UI.Style)
local Theme = require(UI.Theme)
local ToolCheckout = require(UI.ToolCheckout)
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

local toolTray = Style.Panel(gui, "MatchTools", Style.Colors.blue, Style.Colors.navy, 10)
toolTray.AnchorPoint = Vector2.new(0.5, 0.5)
toolTray.Position = UDim2.fromScale(0.5, 0.53)
toolTray.Size = UDim2.new(1, -32, 0, 211)
toolTray.Visible = false
toolTray.Active = true
toolTray.ZIndex = 65
local trayLimit = Instance.new("UISizeConstraint")
trayLimit.MaxSize = Vector2.new(388, 211)
trayLimit.Parent = toolTray
local trayTitle = Style.Text(toolTray, "Title", 24, Style.Colors.yellow)
trayTitle.Position = UDim2.fromOffset(10, 5)
trayTitle.Size = UDim2.new(1, -20, 0, 30)
trayTitle.Text = "MATCH TOOLS"
trayTitle.ZIndex = 66
local trayBackdrop = Instance.new("TextButton")
trayBackdrop.Name = "CloseToolTray"
trayBackdrop.Size = UDim2.fromScale(1, 1)
trayBackdrop.BackgroundColor3 = Style.Colors.navy
trayBackdrop.BackgroundTransparency = 0.33
trayBackdrop.Text = ""
trayBackdrop.Selectable = false
trayBackdrop.AutoButtonColor = false
trayBackdrop.Visible = false
trayBackdrop.ZIndex = 64
trayBackdrop.Parent = gui
trayBackdrop.Activated:Connect(function()
	toolTray.Visible = false
end)
local tools = Style.Button(gui, "Tools", "TOOLS", "purple", function()
	toolTray.Visible = not toolTray.Visible
end)
tools.button.Size = UDim2.fromOffset(106, 44)
tools.button.Position = UDim2.fromOffset(8, 6)
tools.button.Visible = false
tools.button.ZIndex = 60
for _, child in tools.button:GetChildren() do
	if child:IsA("GuiObject") then
		child.ZIndex = 61
	end
end
toolTray:GetPropertyChangedSignal("Visible"):Connect(function()
	trayBackdrop.Visible = toolTray.Visible
	tools.button.ZIndex = if toolTray.Visible then 67 else 60
	for _, child in tools.button:GetChildren() do
		if child:IsA("GuiObject") then
			child.ZIndex = tools.button.ZIndex + 1
		end
	end
	if toolTray.Visible and player:GetAttribute("ReduceArenaEffects") ~= true then
		Style.Pop(toolTray, 0.94)
	end
end)
local function layoutToolbar()
	local compact = gui.AbsoluteSize.X < 780 or gui.AbsoluteSize.Y < 420
	quitButton.Size = UDim2.fromOffset(if compact then 88 else 116, 44)
	quitButton.Position = UDim2.new(1, -8, 0, 6)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutToolbar)
layoutToolbar()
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

local buy = Style.Button(toolTray, "BuyCredit", "BUY TOOL CREDIT", "yellow", function()
	local message = ToolCheckout.Prompt()
	if message then
		showToolNotice(message)
	end
end)
buy.button.Position = UDim2.fromOffset(8, 155)
buy.button.Size = UDim2.new(1, -16, 0, 48)
buy.button.ZIndex = 66
for _, child in buy.button:GetChildren() do
	if child:IsA("GuiObject") then
		child.ZIndex = 67
	end
end
local activeCardId: string? = nil
local function updateCredits()
	local amount = player:GetAttribute("MatchToolCredits") or 0
	buy.label.Text = if ToolCheckout.Available()
		then string.format("BUY CREDIT  ·  %d OWNED", amount)
		else "ROBUX TOOLS UNAVAILABLE"
end
player:GetAttributeChangedSignal("MatchToolCredits"):Connect(updateCredits)
updateCredits()

local toolPhase: string? = nil
local toolButtons: { [string]: Style.Button } = {}

local function showTools(phase: string, used: { [string]: boolean }?)
	local group = if phase == "Auction" then "Auction" elseif phase == "Placement" then "Build" else nil
	tools.button.Visible = group ~= nil
	if group ~= toolPhase then
		for _, button in toolButtons do
			button.button:Destroy()
		end
		table.clear(toolButtons)
		toolTray.Visible = false
		toolPhase = group
		if group then
			tools.label.Text = if group == "Auction" then "LOT TOOLS" else "BUILD TOOLS"
			local actions = if group == "Auction" then Catalog.AuctionActions else Catalog.BuildActions
			for i, action in actions do
				local control = Style.Button(toolTray, action, action, "blue", function()
					if not toolButtons[action] or not toolButtons[action].button.Active then
						return
					end
					if ToolRules.Paid[action] then
						if not ToolCheckout.Available() then
							showToolNotice("Robux tools are unavailable here.")
							return
						end
						if (player:GetAttribute("MatchToolCredits") or 0) == 0 then
							showToolNotice("Buy a Tool Credit to use this action.")
							return
						end
					end
					fire("MatchAction", action, activeCardId)
				end)
				control.button.Position = UDim2.new(((i - 1) % 3) / 3, 6, 0, math.floor((i - 1) / 3) * 53 + 43)
				control.button.Size = UDim2.new(1 / 3, -12, 0, 46)
				control.button.ZIndex = 66
				for _, item in control.button:GetChildren() do
					if item:IsA("GuiObject") then
						item.ZIndex = 67
					end
				end
				toolButtons[action] = control
			end
		end
	end
	for action, button in toolButtons do
		local consumed = used and used[action] == true
		button.label.Text = action .. (if ToolRules.Paid[action] then " · 1" else "")
		button.button.Active = not consumed
		button.label.TextTransparency = if consumed then 0.55 else 0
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
	activeCardId = nil
	local used = state.used
	if state.phase == "Auction" then
		activeCardId = state.card.id
		for _, side in state.players do
			if side.userId == player.UserId then
				used = side.used
				break
			end
		end
	end
	if state.phase == "Placement" then
		for _, side in state.sides do
			if side.userId == player.UserId and not side.ready then
				activeCardId = side.card.id
				break
			end
		end
	end
	showTools(state.phase, used)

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
		if state.toolNote then
			placementSubtitle.Text = state.toolNote
		end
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
	for _, name in
		{ "CastUniverseVote", "PlaceBid", "PassCard", "PlaceCard", "RequestRematch", "LeaveTable", "MatchAction" }
	do
		remotes[name] = remotesFolder:WaitForChild(name) :: RemoteEvent
	end
	local matchUpdated = remotesFolder:WaitForChild("MatchUpdated") :: RemoteEvent

	gui.Parent = player:WaitForChild("PlayerGui")
	matchUpdated.OnClientEvent:Connect(onMatchUpdated)
	local toolNoticeRemote = remotesFolder.MatchToolNotice :: RemoteEvent
	toolNoticeRemote.OnClientEvent:Connect(showToolNotice)
	local overlay = Instance.new("ScreenGui")
	overlay.Name = "ArenaEffects"
	overlay.DisplayOrder = 20
	overlay.ResetOnSpawn = false
	overlay.Parent = player.PlayerGui
	local enabled = true
	local effect = remotesFolder.MatchEffect :: RemoteEvent
	effect.OnClientEvent:Connect(function(action: string)
		if not enabled or player:GetAttribute("ReduceArenaEffects") == true then
			return
		end
		enabled = false
		local tint = if action == "Mist"
			then Color3.fromRGB(180, 193, 221)
			elseif action == "Splash" then Color3.fromRGB(70, 111, 240)
			else Color3.fromRGB(165, 88, 247)
		local backdrop = Theme.MakeFrame(overlay, "PartyEffect", tint, 0)
		backdrop.Size = UDim2.fromScale(1, 1)
		backdrop.BackgroundTransparency = if action == "Confetti" then 1 else 0.78
		local expires = TweenInfo.new(0.65)
		for index = 1, 18 do
			local fleck = Theme.MakeFrame(backdrop, "Spark", if index % 2 == 0 then Style.Colors.yellow else tint, 5)
			fleck.Size = UDim2.fromOffset(12 + index % 8, 14)
			fleck.Position = UDim2.fromScale((index * 0.173) % 1, (index * 0.253) % 0.8)
			fleck.Rotation = if action == "Turn" then 180 else index * 23
			TweenService:Create(fleck, expires, {
				Position = fleck.Position + UDim2.fromScale(0, 0.28),
				Rotation = fleck.Rotation + 90,
				BackgroundTransparency = 1,
			}):Play()
		end
		TweenService:Create(backdrop, expires, { BackgroundTransparency = 1 }):Play()
		task.delay(0.7, function()
			backdrop:Destroy()
			enabled = true
		end)
	end)
end

return MatchController
