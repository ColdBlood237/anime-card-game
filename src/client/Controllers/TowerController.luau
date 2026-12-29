--!strict
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Tools = require(ReplicatedStorage.Shared.MatchTools)
local UI = script.Parent.Parent.UI
local BattleView = require(UI.BattleView)
local Style = require(UI.Style)
local TowerView = require(UI.TowerView)
local TowerScene = require(script.Parent.Parent.TowerScene)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local request = remotes:WaitForChild("TowerAction") :: RemoteEvent
local remote = remotes:WaitForChild("TowerUpdated") :: RemoteEvent
local controller = {}

local gui = Instance.new("ScreenGui")
gui.Name = "BattleTower"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
gui.Enabled = false
local blur = Instance.new("BlurEffect")
blur.Name = "TowerBlur"
blur.Size = 0
local blurTween: Tween? = nil
local blurActive = false
local blurGoal = 0

local function refreshBlur(animate: boolean)
	local reduced = player:GetAttribute("ReduceArenaEffects") == true
	local target = if blurActive and not reduced then Config.TowerGateReadyBlur else 0
	if blurGoal == target then
		return
	end
	blurGoal = target
	if blurTween then
		blurTween:Cancel()
		blurTween = nil
	end
	if animate and not reduced then
		blurTween = TweenService:Create(blur, TweenInfo.new(Config.TowerGateTransitionSeconds), { Size = target })
		blurTween:Play()
	else
		blur.Size = target
	end
end

local noticeGui = Instance.new("ScreenGui")
noticeGui.Name = "TowerNotices"
noticeGui.ResetOnSpawn = false
noticeGui.DisplayOrder = 9
local note = Style.Text(noticeGui, "Notice", 20, Style.Colors.yellow)
note.AnchorPoint = Vector2.new(0.5, 1)
note.Position = UDim2.new(0.5, 0, 1, -56)
note.Size = UDim2.new(0.78, 0, 0, 40)
note.TextWrapped = true
note.Visible = false
local noticeId = 0
local function toast(message: string)
	noticeId += 1
	local stamp = noticeId
	note.Text = message
	note.Visible = true
	task.delay(3.2, function()
		if stamp == noticeId then
			note.Visible = false
		end
	end)
end

local function purchasesAvailable(): boolean
	return Tools.TowerSkipProductId > 0 and Tools.UniverseId == game.GameId and not RunService:IsStudio()
end

local previewFloor: number? = nil

local function skip()
	if not previewFloor or previewFloor >= Config.TowerFloors then
		return
	end
	if (player:GetAttribute("TowerSkipCredits") or 0) > 0 then
		request:FireServer("Skip", previewFloor)
	elseif purchasesAvailable() then
		player:SetAttribute("TowerCheckoutOpen", true)
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, Tools.TowerSkipProductId)
		if not ok then
			player:SetAttribute("TowerCheckoutOpen", nil)
			toast("Could not open Roblox checkout.")
		end
	else
		toast("Paid skips are available in the published game.")
	end
end

local tower = TowerView.new(gui, {
	enter = function()
		request:FireServer("Enter")
	end,
	leave = function()
		request:FireServer("Leave")
	end,
	skip = skip,
	-- Paid tools: the server opens the Roblox prompt and decides everything on the receipt.
	reroll = function(revision)
		request:FireServer("BuyReroll", revision)
	end,
	revealAll = function(revision)
		request:FireServer("BuyReveal", revision)
	end,
	seeBest = function(revision)
		request:FireServer("BuySeeBest", revision)
	end,
	place = function(revision, card, category)
		request:FireServer("Place", revision, card, category)
	end,
})
local retrySave = false
local battle = BattleView.new(gui, {
	onRematch = function()
		request:FireServer(if retrySave then "RetrySave" else "Enter")
	end,
	onLeave = function()
		-- Results LEAVE returns to the gate (floor and rail updated); the gate's own LEAVE
		-- exits to the Lobby.
		request:FireServer("Gate")
	end,
})

local exitClash = Style.Button(gui, "LeaveShowdown", "LEAVE", "red", function()
	request:FireServer("Leave")
end)
exitClash.button.AnchorPoint = Vector2.new(1, 0)
exitClash.button.Position = UDim2.new(1, -8, 0, 7)
exitClash.button.Size = UDim2.fromOffset(84, 44)
exitClash.button.Visible = false
exitClash.button.ZIndex = 12
for _, child in exitClash.button:GetChildren() do
	if child:IsA("GuiObject") then
		child.ZIndex = 13
	end
end

local version = 0
local arenaLoadFailed = false

local function updateSkip()
	tower.SetSkipLabel(
		(player:GetAttribute("TowerSkipCredits") or 0) > 0,
		purchasesAvailable() or RunService:IsStudio()
	)
end

local function onUpdate(scene: TowerScene.View, state: { [string]: any })
	if state.phase == "Notice" or state.phase == "Unavailable" or state.phase == "SaveFailed" then
		toast(state.message)
		return
	end
	version += 1
	local stamp = version
	local function isCurrent(): boolean
		return stamp == version and gui.Enabled
	end
	if state.phase == "Closed" then
		battle.Reset()
		gui.Enabled = false
		note.Visible = false
		tower.Hide()
		blurActive = false
		refreshBlur(false)
		previewFloor = nil
		scene.Close()
		if arenaLoadFailed then
			arenaLoadFailed = false
			toast("The arena did not load. Try entering the Tower again.")
		end
		return
	end
	if state.phase == "Preview" or state.phase == "Ready" then
		scene.SetFloor(state.floor)
	end
	if state.phase == "Preview" and not gui.Enabled then
		local opened = scene.Open()
		if stamp ~= version then
			return
		end
		if not opened then
			arenaLoadFailed = true
			request:FireServer("Leave")
			return
		end
	end
	gui.Enabled = true
	exitClash.button.Visible = state.phase == "BattleIntro" or state.phase == "Clash"
	local faceOff = state.phase == "BattleIntro"
	exitClash.button.AnchorPoint = if faceOff then Vector2.new(0.5, 1) else Vector2.new(1, 0)
	exitClash.button.Position = if faceOff then UDim2.new(0.5, 0, 1, -6) else UDim2.new(1, -8, 0, 7)
	blurActive = state.phase ~= "Preview"
	refreshBlur(state.phase == "Ready")

	if state.phase == "Preview" or state.phase == "Ready" or state.phase == "Build" then
		tower.root.Visible = true
		if battle.root.Visible then
			battle.Reset()
		end
		battle.root.Visible = false
		if state.phase == "Preview" then
			previewFloor = state.floor
			tower.ShowPreview(state)
			updateSkip()
		elseif state.phase == "Ready" then
			previewFloor = nil
			tower.ShowReady(state)
		else
			tower.ShowBuild(state :: TowerView.Build)
		end
	else
		tower.root.Visible = false
		tower.Hide()
		battle.root.Visible = true
		if state.phase == "BattleIntro" then
			battle.ShowIntro(state.fighters, state.fightAt, isCurrent)
		elseif state.phase == "Clash" then
			battle.ShowClash(state.index, state.clash, isCurrent)
		elseif state.phase == "Result" then
			retrySave = not state.tower.saved
			battle.ShowResult(state :: BattleView.ResultState, isCurrent)
		end
	end
end

type PortalEffects = {
	vortex: Model,
	rest: CFrame,
	rim: { BasePart },
	sparkles: { ParticleEmitter },
	turnSeconds: number,
	pulseSeconds: number,
	sparkleSeconds: number,
	lastSparkle: number?,
}

local function startPortalEffects()
	local portals: { [Instance]: PortalEffects } = {}
	local function watch(art: Instance)
		local vortex = art:FindFirstChild("Vortex")
		if not vortex or not vortex:IsA("Model") then
			return
		end
		local rim: { BasePart } = {}
		local sparkles: { ParticleEmitter } = {}
		for _, object in art:GetDescendants() do
			if object:IsA("BasePart") and object.Name == "PulseRim" then
				table.insert(rim, object)
			elseif object:IsA("ParticleEmitter") and object.Name == "PortalSparkles" then
				table.insert(sparkles, object)
			end
		end
		portals[art] = {
			vortex = vortex,
			rest = vortex:GetPivot(),
			rim = rim,
			sparkles = sparkles,
			turnSeconds = (art:GetAttribute("TurnSeconds") or 8 * math.pi) :: number,
			pulseSeconds = (art:GetAttribute("PulseSeconds") or 1) :: number,
			sparkleSeconds = (art:GetAttribute("SparkleSeconds") or 1) :: number,
		}
	end
	for _, tag in { "TowerPortalArt", "TowerPortal" } do
		for _, art in CollectionService:GetTagged(tag) do
			watch(art)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(art)
			portals[art] = nil
		end)
	end

	local reduced = player:GetAttribute("ReduceArenaEffects") == true
	player:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(function()
		reduced = player:GetAttribute("ReduceArenaEffects") == true
		if reduced then
			for _, art in portals do
				art.vortex:PivotTo(art.rest)
				for _, rim in art.rim do
					rim.Transparency = 0.22
				end
				for _, emitter in art.sparkles do
					emitter:Clear()
				end
			end
		end
	end)

	local elapsed = 0
	RunService.PreRender:Connect(function(dt)
		if reduced then
			return
		end
		elapsed += dt
		if elapsed < 1 / 28 then
			return
		end
		elapsed = 0
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local time = workspace:GetServerTimeNow()
		for _, art in portals do
			if (camera.CFrame.Position - art.rest.Position).Magnitude < 135 then
				local turn = (time % art.turnSeconds) / art.turnSeconds
				art.vortex:PivotTo(art.rest * CFrame.Angles(0, 0, -turn * 2 * math.pi))
				local pulse = (time % art.pulseSeconds) / art.pulseSeconds
				for _, rim in art.rim do
					rim.Transparency = 0.22 - 0.16 * math.cos(pulse * 2 * math.pi)
				end
				local beat = math.floor(time / art.sparkleSeconds)
				if #art.sparkles > 0 and beat ~= art.lastSparkle then
					art.lastSparkle = beat
					art.sparkles[beat % #art.sparkles + 1]:Emit(2)
				end
			end
		end
	end)
end

function controller.Start()
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local scene = TowerScene.new(playerGui)
	gui.Parent = playerGui
	noticeGui.Parent = playerGui
	blur.Parent = Lighting
	remote.OnClientEvent:Connect(function(state)
		onUpdate(scene, state)
	end)
	player:GetAttributeChangedSignal("TowerSkipCredits"):Connect(updateSkip)
	-- Tower tool purchases report through the shared paid-action remotes.
	local paidResult = remotes:WaitForChild("PaidMatchResult") :: RemoteEvent
	paidResult.OnClientEvent:Connect(function(kind: string, _status: string, message: string?)
		if string.sub(kind, 1, 5) ~= "tower" then
			return
		end
		tower.PurchaseResult()
		if message then
			toast(message)
		end
	end)
	local toolNotice = remotes:WaitForChild("MatchToolNotice") :: RemoteEvent
	toolNotice.OnClientEvent:Connect(function(message: string)
		if gui.Enabled and tower.root.Visible then
			toast(message) -- e.g. "Reroll complete!" or the free-retry fallback
		end
	end)
	player:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(function()
		refreshBlur(false)
	end)
	startPortalEffects()
end

return controller
