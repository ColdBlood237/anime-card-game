--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local TableSpectate = require(ReplicatedStorage.Shared.TableSpectate)
local UI = script.Parent.Parent.UI
local BrawlCloud = require(UI.BrawlCloud)
local PopupKit = require(UI.PopupKit)
local TableAuctionBoard = require(UI.TableAuctionBoard)
local TableBuildBoard = require(UI.TableBuildBoard)
local Theme = require(UI.Theme)

local TABLE_TAG = "GameTable"
local BOARD_HEIGHT = 4.1 -- Shared canvas center above the tabletop.
local BUILD_HEIGHT = 4.15 -- Lift cards clear of the seated fighters.
local FIGHT_HEIGHT = 5.55 -- Keep the card rows above the cloud and impact words.
local COMPACT_HEIGHT = 2.6
local CANVAS_SIZE = UDim2.new(10, 88, 6.7, 36)
local BUILD_SIZE = UDim2.new(10, 88, 3.55, 30)
local COMPACT_SIZE = UDim2.new(4.4, 70, 2.3, 36)
local FADE_START = 50
local MAX_DISTANCE = 60
local LIVE_HEIGHT = 40
local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromHex("0B1640")
local player = Players.LocalPlayer

type PageId = "Idle" | "Live" | "Build"
type Page = { root: CanvasGroup, alpha: NumberValue }

local TableBoardController = {}
local destroyBoards: { [Instance]: () -> () } = {}

local function newPage(parent: BillboardGui, name: PageId): Page
	local root = Instance.new("CanvasGroup")
	root.Name = name
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.GroupTransparency = 1
	root.Visible = false
	root.Parent = parent
	local alpha = Instance.new("NumberValue")
	alpha.Value = 1
	alpha.Parent = root
	return { root = root, alpha = alpha }
end

local function hudText(parent: Instance, name: string, y: number, height: number, color: Color3, thickness: number)
	local label = Theme.MakeLabel(parent, name, Theme.DisplayFont, color, 1000)
	label.Position = UDim2.fromScale(0, y)
	label.Size = UDim2.fromScale(1, height)
	local outline = Theme.AddStroke(label, thickness, INK)
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	outline.LineJoinMode = Enum.LineJoinMode.Round
	return label
end

local function liveLine(parent: GuiObject): TextLabel
	local label = Theme.MakeLabel(parent, "Status", Theme.DisplayFont, Color3.fromHex("FFD21F"), 1000)
	label.Position = UDim2.fromOffset(4, 2)
	label.Size = UDim2.new(1, -8, 0, LIVE_HEIGHT)
	label.BackgroundColor3 = INK
	label.BackgroundTransparency = 0.1
	label.BorderSizePixel = 0
	label.TextStrokeTransparency = 0.15
	Theme.AddCorner(label, 10)
	Theme.AddStroke(label, 2, Color3.fromHex("4FA3FF"))
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	inset.Parent = label
	return label
end

local function trackTable(model: Model, playerGui: PlayerGui): () -> ()
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TableStatus"
	billboard.Size = CANVAS_SIZE
	billboard.StudsOffsetWorldSpace = Vector3.new(0, BOARD_HEIGHT, 0)
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = MAX_DISTANCE
	billboard.DistanceStep = 0.25
	billboard.DistanceLowerLimit = 8
	billboard.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	billboard.ResetOnSpawn = false
	local lobby = playerGui:FindFirstChild("ArenaLobby")
	if lobby and lobby:IsA("ScreenGui") then
		billboard.Enabled = lobby.Enabled
	end

	local pages: { [PageId]: Page } = {
		Idle = newPage(billboard, "Idle"),
		Live = newPage(billboard, "Live"),
		Build = newPage(billboard, "Build"),
	}
	local mode = hudText(pages.Idle.root, "Mode", 0, 0.22, WHITE, 3)
	local seats = hudText(pages.Idle.root, "Seats", 0.18, 0.56, WHITE, 4)
	local reward = hudText(pages.Idle.root, "Reward", 0.71, 0.27, Color3.fromHex("8CFF3C"), 3)
	reward.Text = "WIN +$" .. Catalog.Settings.winCash
	local live = liveLine(pages.Live.root)
	local buildPage = TableBuildBoard.new(pages.Build.root)

	local alive = true
	local active: PageId? = nil
	local hideForParticipant = false
	local snapshot: TableSpectate.Board? = nil
	local auction: TableAuctionBoard.View? = nil
	local fighting = false
	local cloud: BrawlCloud.View? = nil
	local retiring: BrawlCloud.View? = nil
	local sizePages: () -> ()
	local connections: { RBXScriptConnection } = {}

	local function stopAuction()
		if auction then
			auction.Destroy()
			auction = nil
		end
	end

	local function updateAuction(now: number)
		local state = snapshot
		local anchor = billboard.Adornee
		if
			state
			and state.phase == "Auction"
			and not hideForParticipant
			and billboard.Enabled
			and anchor
			and anchor:IsA("Attachment")
			and TableAuctionBoard.InView(anchor)
		then
			local view = auction or TableAuctionBoard.new(model, anchor, playerGui)
			auction = view
			view.Update(state, now)
		else
			stopAuction()
		end
	end

	local function stopCloud(shrink: boolean)
		local current = cloud
		if not current then
			return
		end
		cloud = nil
		current.Stop(shrink)
		if shrink then
			retiring = current
			task.delay(0.25, function()
				if retiring == current then
					retiring = nil
				end
			end)
		end
	end

	local function updateCloud(now: number)
		local state = snapshot
		local anchor = billboard.Adornee
		local finished = state and (state.phase == "Result" or (state.phase == "Fight" and now >= state.endsAt))
		if finished then
			stopCloud(not hideForParticipant and billboard.Enabled and anchor ~= nil)
		elseif
			state
			and state.phase == "Fight"
			and fighting
			and not hideForParticipant
			and billboard.Enabled
			and anchor
			and anchor:IsA("Attachment")
			and BrawlCloud.InView(anchor)
		then
			local current = cloud or BrawlCloud.new(model, anchor, now)
			cloud = current
			current.Update(now)
		else
			stopCloud(false)
		end
	end

	local function updateVisibility()
		local fade = math.clamp((billboard.CurrentDistance - FADE_START) / (MAX_DISTANCE - FADE_START), 0, 1)
		for id, page in pages do
			page.root.GroupTransparency = 1 - (1 - page.alpha.Value) * (1 - fade)
			page.root.Visible = not hideForParticipant and (id == active or page.alpha.Value < 1)
		end
	end

	local function choosePage(id: PageId?)
		if id == active then
			updateVisibility()
			return
		end
		local duration = if active and not PopupKit.reduced() then 0.25 else 0
		active = id
		for key, page in pages do
			PopupKit.tween(page.alpha, duration, { Value = if key == id then 0 else 1 })
		end
		updateVisibility()
	end

	local function refresh()
		local public = model:GetAttribute("PublicMatch")
		local tableMode = model:GetAttribute("Mode")
		mode.Text = (if type(tableMode) == "string" then tableMode else "Duel") .. " Mode"
		local occupied = model:GetAttribute("TableOccupancy")
		local capacity = model:GetAttribute("TableSeats")
		seats.Text = string.format(
			"%d/%d",
			if type(occupied) == "number" then occupied else 0,
			if type(capacity) == "number" then capacity else 0
		)
		reward.Visible = tableMode ~= "Practice"
		local now = workspace:GetServerTimeNow()
		local state = snapshot
		fighting = state ~= nil and state.phase == "Fight" and now >= state.fightAt
		local running = type(public) == "string" or state ~= nil
		hideForParticipant = running and player:GetAttribute("WaitingTable") == model.Name
		if state and state.phase == "Auction" then
			for _, seat in state.seats do
				hideForParticipant = hideForParticipant or (seat.userId ~= 0 and seat.userId == player.UserId)
			end
			buildPage.Hide()
			choosePage(nil)
		elseif state then
			for _, side in state.sides do
				hideForParticipant = hideForParticipant or (side.userId ~= 0 and side.userId == player.UserId)
			end
			buildPage.Show(state, fighting, active == "Build" and not hideForParticipant and billboard.Enabled)
			choosePage("Build")
		elseif type(public) == "string" then
			buildPage.Hide()
			live.Text = public
			choosePage("Live")
		else
			buildPage.Hide()
			choosePage("Idle")
		end
		sizePages()
		updateAuction(now)
		updateCloud(now)
	end

	local refreshQueued = false
	local function queueRefresh()
		if refreshQueued then
			return
		end
		refreshQueued = true
		task.defer(function()
			refreshQueued = false
			if alive then
				refresh()
			end
		end)
	end
	local function decode()
		snapshot = TableSpectate.Read(model:GetAttribute("Spectate"))
		queueRefresh()
	end

	local function attach()
		local anchor = model:FindFirstChild("HudCenter", true)
		billboard.Adornee = if anchor and anchor:IsA("Attachment") then anchor else nil
	end

	sizePages = function()
		-- Recover the pixels per stud from the mixed billboard size, so the idle and
		-- live pages keep their size and height while crossfading with the higher Build page.
		local size = billboard.AbsoluteSize
		local pixelsX = math.max(0, (size.X - CANVAS_SIZE.X.Offset) / CANVAS_SIZE.X.Scale)
		local pixelsY = math.max(0, (size.Y - CANVAS_SIZE.Y.Offset) / CANVAS_SIZE.Y.Scale)
		for id, page in pages do
			local pageSize = if id == "Build" then BUILD_SIZE else COMPACT_SIZE
			local worldHeight = if id == "Build"
				then (if fighting then FIGHT_HEIGHT else BUILD_HEIGHT)
				else COMPACT_HEIGHT
			page.root.AnchorPoint = Vector2.new(0.5, 0.5)
			page.root.Position = UDim2.new(0.5, 0, 0.5, (BOARD_HEIGHT - worldHeight) * pixelsY)
			page.root.Size = UDim2.fromOffset(
				pageSize.X.Scale * pixelsX + pageSize.X.Offset,
				pageSize.Y.Scale * pixelsY + pageSize.Y.Offset
			)
		end
	end

	for _, attribute in { "PublicMatch", "Mode", "TableSeats", "TableOccupancy" } do
		table.insert(connections, model:GetAttributeChangedSignal(attribute):Connect(queueRefresh))
	end
	table.insert(connections, model:GetAttributeChangedSignal("Spectate"):Connect(decode))
	table.insert(connections, player:GetAttributeChangedSignal("WaitingTable"):Connect(queueRefresh))
	table.insert(connections, player:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(queueRefresh))
	table.insert(
		connections,
		model.DescendantAdded:Connect(function(instance)
			if instance.Name == "HudCenter" then
				attach()
			end
		end)
	)
	table.insert(
		connections,
		model.DescendantRemoving:Connect(function(instance)
			if instance == billboard.Adornee then
				billboard.Adornee = nil
				stopAuction()
				stopCloud(false)
				if retiring then
					retiring.Stop(false)
					retiring = nil
				end
			end
		end)
	)
	billboard:GetPropertyChangedSignal("CurrentDistance"):Connect(updateVisibility)
	billboard:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizePages)
	billboard:GetPropertyChangedSignal("Enabled"):Connect(queueRefresh)
	for _, page in pages do
		page.alpha.Changed:Connect(updateVisibility)
	end

	billboard.Parent = playerGui
	billboard:AddTag("ArenaBillboard")
	attach()
	sizePages()
	decode()

	task.spawn(function()
		while alive do
			task.wait(2)
			if
				alive
				and active == "Build"
				and billboard.Adornee
				and billboard.Enabled
				and not hideForParticipant
				and billboard.CurrentDistance < MAX_DISTANCE
				and not PopupKit.reduced()
			then
				buildPage.Flicker()
			end
		end
	end)

	task.spawn(function()
		while alive do
			local state = snapshot
			if state and state.phase == "Auction" then
				updateAuction(workspace:GetServerTimeNow())
				task.wait(0.06)
			elseif state and state.phase == "Fight" then
				local now = workspace:GetServerTimeNow()
				if not fighting and now >= state.fightAt then
					refresh()
				else
					updateCloud(now)
				end
				task.wait(0.06)
			else
				task.wait(0.2)
			end
		end
	end)

	return function()
		alive = false
		stopAuction()
		stopCloud(false)
		if retiring then
			retiring.Stop(false)
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		billboard:Destroy()
	end
end

function TableBoardController.Start()
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local function add(instance: Instance)
		if instance:IsA("Model") and not destroyBoards[instance] then
			destroyBoards[instance] = trackTable(instance, playerGui)
		end
	end
	CollectionService:GetInstanceAddedSignal(TABLE_TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TABLE_TAG):Connect(function(instance)
		local destroy = destroyBoards[instance]
		if destroy then
			destroyBoards[instance] = nil
			destroy()
		end
	end)
	for _, instance in CollectionService:GetTagged(TABLE_TAG) do
		add(instance)
	end
end

return TableBoardController
