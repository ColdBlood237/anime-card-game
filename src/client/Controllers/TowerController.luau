--!strict
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Tools = require(ReplicatedStorage.Shared.MatchTools)
local UI = script.Parent.Parent.UI
local BattleView = require(UI.BattleView)
local Style = require(UI.Style)
local TowerView = require(UI.TowerView)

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
	if (player:GetAttribute("TowerSkipCredits") or 0) > 0 then
		request:FireServer("Skip", previewFloor)
	elseif purchasesAvailable() then
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, Tools.TowerSkipProductId)
		if not ok then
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
	reroll = function(revision)
		request:FireServer("Reroll", revision)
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
		request:FireServer("Leave")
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

local cameraHome: { camera: Camera, mode: Enum.CameraType, cframe: CFrame, zoom: number }? = nil
local cameraTween: Tween? = nil

local function focus(portal: Model?)
	if cameraHome or not portal or not portal.PrimaryPart then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	cameraHome = { camera = camera, mode = camera.CameraType, cframe = camera.CFrame, zoom = camera.FieldOfView }
	local view = portal:FindFirstChild("View")
	local target = if view and view:IsA("BasePart")
		then view.CFrame
		else CFrame.lookAt(
			portal.PrimaryPart.Position + Vector3.new(0, 6, 22),
			portal.PrimaryPart.Position + Vector3.new(0, 4, 0)
		)
	camera.CameraType = Enum.CameraType.Scriptable
	if player:GetAttribute("ReduceArenaEffects") == true then
		camera.CFrame = target
		camera.FieldOfView = 53
		return
	end
	cameraTween =
		TweenService:Create(camera, TweenInfo.new(0.55, Enum.EasingStyle.Quart), { CFrame = target, FieldOfView = 53 })
	cameraTween:Play()
end

local function restoreCamera()
	if cameraTween then
		cameraTween:Cancel()
		cameraTween = nil
	end
	local home = cameraHome
	cameraHome = nil
	if home then
		home.camera.CFrame = home.cframe
		home.camera.FieldOfView = home.zoom
		home.camera.CameraType = home.mode
	end
end

local version = 0

local function updateSkip()
	tower.SetSkipLabel((player:GetAttribute("TowerSkipCredits") or 0) > 0, purchasesAvailable())
end

local function onUpdate(state: { [string]: any })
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
		gui.Enabled = false
		note.Visible = false
		tower.Hide()
		blur.Size = 0
		restoreCamera()
		return
	end
	gui.Enabled = true
	exitClash.button.Visible = state.phase == "BattleIntro" or state.phase == "Clash"
	blur.Size = if state.phase == "Preview" then 8 else 15

	if state.phase == "Preview" or state.phase == "Ready" or state.phase == "Build" then
		tower.root.Visible = true
		battle.root.Visible = false
		if state.phase == "Preview" then
			focus(state.portal)
			previewFloor = state.floor
			tower.ShowPreview(state)
			updateSkip()
		elseif state.phase == "Ready" then
			tower.ShowReady(state)
		else
			tower.ShowBuild(state :: TowerView.Build)
		end
	else
		tower.root.Visible = false
		tower.Hide()
		battle.root.Visible = true
		if state.phase == "BattleIntro" then
			battle.ShowIntro(state.fighters)
		elseif state.phase == "Clash" then
			battle.ShowClash(state.index, state.clash, isCurrent)
		elseif state.phase == "Result" then
			retrySave = not state.tower.saved
			battle.ShowResult(state :: BattleView.ResultState, isCurrent)
		end
	end
end

function controller.Start()
	local playerGui = player:WaitForChild("PlayerGui")
	gui.Parent = playerGui
	noticeGui.Parent = playerGui
	blur.Parent = Lighting
	remote.OnClientEvent:Connect(onUpdate)
	player:GetAttributeChangedSignal("TowerSkipCredits"):Connect(updateSkip)

	local vortices: { [Model]: CFrame } = {}
	local function watch(portal: Instance)
		local vortex = portal:FindFirstChild("Vortex")
		if vortex and vortex:IsA("Model") then
			vortices[vortex] = vortex:GetPivot()
		end
	end
	for _, portal in CollectionService:GetTagged("TowerPortal") do
		watch(portal)
	end
	CollectionService:GetInstanceAddedSignal("TowerPortal"):Connect(watch)
	local elapsed = 0
	RunService.PreRender:Connect(function(dt)
		elapsed += dt
		if elapsed < 1 / 28 then
			return
		end
		elapsed = 0
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		for vortex, pivot in vortices do
			if not vortex:IsDescendantOf(workspace) then
				vortices[vortex] = nil
			elseif (camera.CFrame.Position - pivot.Position).Magnitude < 135 then
				vortex:PivotTo(pivot * CFrame.Angles(0, 0, -workspace:GetServerTimeNow() % (math.pi * 8) * 0.25))
			end
		end
	end)
end

return controller
