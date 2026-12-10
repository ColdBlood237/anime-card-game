--!strict
-- World leaderboards: one tall slate-blue monument per board (Cash, Wins, Streaks,
-- Playtime, Tower) along the hall's back wall, each with a podium on its right (as seen
-- from the walkway) holding a full-body avatar of that board's #1 player and an
-- @username plaque. The rows themselves are drawn by each player's client
-- (LeaderboardController) from the live rankings published here, so they can scroll.
--
-- The monuments replace the Studio-built ranking kiosks at runtime (the Studio file is
-- left as it is); the row needs more room than the kiosks had, to fit the podiums.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Leaderboards = require(ReplicatedStorage.Shared.Leaderboards)
local Progression = require(script.Parent.ProgressionService)

type Entry = Leaderboards.Entry

local LeaderboardService = {}

-- Fallback for places without an authored RowAnchor. Each podium stays on its board's right.
local FIRST_BOARD_X = -71.3
local STEP = 12.5
local ROW_Z = -44
local PODIUM_OFFSET = 6.1
local BOARD_HEIGHT = 21.5 -- floor to the top of the neon trim
local BASE_HEIGHT = 1
local TRIM_HEIGHT = 0.35

local SLATE = Color3.fromRGB(78, 96, 140)
local SLATE_LIGHT = Color3.fromRGB(100, 120, 168)
local NAVY = Color3.fromRGB(14, 24, 60)

local published = Instance.new("Folder") -- attributes: <key> = JSON list of entries
published.Name = "Leaderboards"
local overrides: { [string]: { Entry } } = {} -- Studio-only test data (see watchStudioTest)

type Podium = {
	top: Vector3, -- where the avatar's feet go
	plaque: TextLabel,
	userId: number?, -- leader currently shown (nil = vacant)
	shown: boolean, -- false until the first update
	rig: Model?,
	seq: number,
}
local podiums: { [string]: Podium } = {}

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local item = Instance.new("Part")
	item.Name = name
	item.Size = size
	item.CFrame = cframe
	item.Color = color
	item.Material = material or Enum.Material.SmoothPlastic
	item.TopSurface, item.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	item.Anchored = true
	item.Parent = parent
	return item
end

local function floorAt(position: Vector3, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 8, 0), Vector3.new(0, -24, 0), params)
	return if hit then hit.Position.Y else 1
end

local function buildBoard(folder: Instance, board: Leaderboards.Board, x: number, z: number, ignore: { Instance })
	local floor = floorAt(Vector3.new(x, 0, z), ignore)
	local at = function(dx: number, y: number, dz: number): CFrame
		return CFrame.new(x + dx, floor + y, z + dz)
	end
	local model = Instance.new("Model")
	model.Name = "Board_" .. board.key
	model.Parent = folder

	-- Broad two-step foot.
	part(model, "Foot", Vector3.new(9.0, 0.5, 4.2), at(0, 0.25, 0.6), SLATE)
	part(model, "FootStep", Vector3.new(8.2, 0.5, 3.2), at(0, 0.75, 0.4), SLATE_LIGHT)
	-- Tall body with a raised frame around a recessed navy panel.
	local height = BOARD_HEIGHT - BASE_HEIGHT - TRIM_HEIGHT
	local bodyCenter = BASE_HEIGHT + height / 2
	part(model, "Body", Vector3.new(7.6, height, 1.0), at(0, bodyCenter, -0.2), SLATE)
	for _, side in { -1, 1 } do
		part(model, "FrameSide", Vector3.new(0.35, height, 0.3), at(side * 3.625, bodyCenter, 0.45), SLATE_LIGHT)
	end
	local topFrameHeight, bottomFrameHeight = 0.55, 0.6
	local bodyTop = BASE_HEIGHT + height
	part(
		model,
		"FrameTop",
		Vector3.new(7.6, topFrameHeight, 0.3),
		at(0, bodyTop - topFrameHeight / 2, 0.45),
		SLATE_LIGHT
	)
	part(
		model,
		"FrameBottom",
		Vector3.new(7.6, bottomFrameHeight, 0.3),
		at(0, BASE_HEIGHT + bottomFrameHeight / 2, 0.45),
		SLATE_LIGHT
	)
	local panelHeight = height - topFrameHeight - bottomFrameHeight
	local panel = part(
		model,
		"Panel",
		Vector3.new(6.9, panelHeight, 0.1),
		at(0, BASE_HEIGHT + bottomFrameHeight + panelHeight / 2, 0.35),
		NAVY
	)
	panel.CFrame = panel.CFrame * CFrame.Angles(0, math.pi, 0) -- Front face toward the walkway
	panel:SetAttribute("Leaderboard", board.key)
	-- The midpoint represents the whole banner gradient. Keep the spill close to the trim.
	local ledColor = board.header[1]:Lerp(board.header[2], 0.5)
	local neon = part(
		model,
		"Neon",
		Vector3.new(7.8, TRIM_HEIGHT, 1.5),
		at(0, BOARD_HEIGHT - TRIM_HEIGHT / 2, 0.05),
		ledColor,
		Enum.Material.Neon
	)
	local glow = Instance.new("PointLight")
	glow.Color = neon.Color
	glow.Range = 5
	glow.Brightness = 0.45
	glow.Parent = neon

	-- Podium to the right of the board, as seen from the front.
	local px = PODIUM_OFFSET
	part(model, "PodiumStep", Vector3.new(4.6, 0.5, 3.8), at(px, 0.25, 0.4), SLATE)
	part(model, "Podium", Vector3.new(4.0, 3.4, 3.2), at(px, 2.2, 0.4), SLATE_LIGHT)
	part(model, "PodiumCap", Vector3.new(4.3, 0.3, 3.5), at(px, 4.05, 0.4), SLATE)
	local plaquePart = part(model, "Plaque", Vector3.new(3.3, 0.85, 0.08), at(px, 2.3, 2.04), NAVY)
	plaquePart.CFrame = plaquePart.CFrame * CFrame.Angles(0, math.pi, 0)
	local plaqueGui = Instance.new("SurfaceGui")
	plaqueGui.Face = Enum.NormalId.Front
	plaqueGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	plaqueGui.PixelsPerStud = 60
	plaqueGui.LightInfluence = 0
	plaqueGui.MaxDistance = 60
	plaqueGui.Parent = plaquePart
	local plaque = Instance.new("TextLabel")
	plaque.Name = "Username"
	plaque.BackgroundTransparency = 1
	plaque.Position = UDim2.fromOffset(8, 6)
	plaque.Size = UDim2.new(1, -16, 1, -12)
	plaque.Font = Enum.Font.GothamBlack
	plaque.TextScaled = true
	plaque.TextColor3 = Color3.new(1, 1, 1)
	plaque.Text = ""
	plaque.Parent = plaqueGui
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 30
	limit.Parent = plaque

	podiums[board.key] = {
		top = Vector3.new(x + px, floor + 4.2, z + 0.4),
		plaque = plaque,
		userId = nil,
		shown = false,
		rig = nil,
		seq = 0,
	}
end

-- A stationary display rig: anchored, no collisions or scripts, no name or health bar.
local function settle(rig: Model, top: Vector3)
	for _, item in rig:GetDescendants() do
		if item:IsA("BaseScript") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		end
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.EvaluateStateMachine = false
	end
	-- Keep the avatar's loaded scale. Align its feet with the cap, ignoring accessory bounds.
	local root = rig:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		rig.PrimaryPart = root
	end
	rig:PivotTo(CFrame.lookAt(top + Vector3.new(0, 3, 0), top + Vector3.new(0, 3, 1)))
	local lowest = math.huge
	for _, name in { "LeftFoot", "RightFoot", "Left Leg", "Right Leg", "Leg" } do
		local foot = rig:FindFirstChild(name)
		if foot and foot:IsA("BasePart") then
			local cf, size = foot.CFrame, foot.Size
			local halfHeight = (
				math.abs(cf.RightVector.Y) * size.X
				+ math.abs(cf.UpVector.Y) * size.Y
				+ math.abs(cf.LookVector.Y) * size.Z
			) / 2
			lowest = math.min(lowest, foot.Position.Y - halfHeight)
		end
	end
	if lowest == math.huge then
		lowest = rig:GetBoundingBox().Position.Y - rig:GetExtentsSize().Y / 2
	end
	rig:PivotTo(rig:GetPivot() + Vector3.new(0, top.Y - lowest, 0))
end

-- Stands in for the leader when their avatar can't be loaded: a plain grey figure.
local function placeholder(): Model
	local rig = Instance.new("Model")
	rig.Name = "Placeholder"
	local grey = Color3.fromRGB(150, 156, 172)
	local function limb(name: string, size: Vector3, offset: Vector3, shape: Enum.PartType?)
		local item = Instance.new("Part")
		item.Name = name
		item.Shape = shape or Enum.PartType.Block
		item.Size = size
		item.CFrame = CFrame.new(offset)
		item.Color = grey
		item.Material = Enum.Material.SmoothPlastic
		item.Parent = rig
	end
	limb("Left Leg", Vector3.new(0.9, 2, 0.9), Vector3.new(-0.5, 1, 0))
	limb("Right Leg", Vector3.new(0.9, 2, 0.9), Vector3.new(0.5, 1, 0))
	limb("Torso", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0))
	limb("Left Arm", Vector3.new(0.9, 2, 0.9), Vector3.new(-1.45, 3, 0))
	limb("Right Arm", Vector3.new(0.9, 2, 0.9), Vector3.new(1.45, 3, 0))
	limb("Head", Vector3.new(1.3, 1.3, 1.3), Vector3.new(0, 4.65, 0), Enum.PartType.Ball)
	rig.PrimaryPart = rig:FindFirstChild("Torso") :: BasePart
	return rig
end

-- Shows (or clears) the #1 player on a board's podium. The avatar and plaque change
-- together; the rig is kept while the same player stays first.
local function showLeader(key: string, first: Entry?)
	local podium = podiums[key]
	if not podium then
		return
	end
	local userId = if first then first.userId else nil
	if podium.shown and userId == podium.userId then
		return
	end
	podium.shown = true
	podium.userId = userId
	podium.seq += 1
	local seq = podium.seq
	if not first then
		if podium.rig then
			podium.rig:Destroy()
			podium.rig = nil
		end
		podium.plaque.Text = "No leader yet" -- vacant podium
		podium.plaque.TextColor3 = Color3.fromRGB(150, 160, 190)
		return
	end
	task.spawn(function()
		local rig: Model
		local ok, loaded = false, nil
		if first.userId > 0 then
			ok, loaded = pcall(Players.CreateHumanoidModelFromUserIdAsync, Players, first.userId)
		end
		if ok and typeof(loaded) == "Instance" and loaded:IsA("Model") then
			rig = loaded
		else
			rig = placeholder()
		end
		if seq ~= podium.seq then -- first place changed again while loading
			rig:Destroy()
			return
		end
		rig.Name = "Leader"
		rig:SetAttribute("Board", key)
		rig:SetAttribute("UserId", first.userId) -- who this avatar shows
		settle(rig, podium.top)
		if podium.rig then
			podium.rig:Destroy()
		end
		podium.rig = rig
		rig.Parent = workspace:FindFirstChild("Leaderboards")
		podium.plaque.Text = "@" .. first.username
		podium.plaque.TextColor3 = Color3.new(1, 1, 1)
	end)
end

local function current(): { [string]: { Entry } }
	local live = Progression.GetRankings() :: any
	local merged = {}
	for _, board in Leaderboards.Boards do
		merged[board.key] = overrides[board.key] or live[board.key] or {}
	end
	return merged
end

local lastJson: { [string]: string } = {}
local function publish()
	for key, entries in current() do
		local list = {}
		for _, entry in entries do
			table.insert(list, {
				userId = entry.userId,
				name = entry.name,
				username = entry.username or entry.name,
				score = entry.score,
			})
		end
		local json = HttpService:JSONEncode(list)
		if json ~= lastJson[key] then
			lastJson[key] = json
			published:SetAttribute(key, json)
		end
		showLeader(key, list[1])
	end
end

-- Studio-only test hook: set an attribute named after a board key (e.g. "cash") on
-- ServerStorage.LeaderboardStudioTest to a JSON list of entries to replace that board's
-- ranking; clear it to go back to the live data. Ignored outside Studio.
local function watchStudioTest()
	if not RunService:IsStudio() then
		return
	end
	local ServerStorage = game:GetService("ServerStorage")
	local test = ServerStorage:FindFirstChild("LeaderboardStudioTest")
	if not test then
		test = Instance.new("Configuration")
		test.Name = "LeaderboardStudioTest"
		test.Parent = ServerStorage
	end
	local function read(key: string)
		local raw = test:GetAttribute(key)
		local ok, entries = pcall(HttpService.JSONDecode, HttpService, if type(raw) == "string" then raw else "")
		overrides[key] = if ok and type(entries) == "table" then entries else nil
		publish()
	end
	for _, board in Leaderboards.Boards do
		test:GetAttributeChangedSignal(board.key):Connect(function()
			read(board.key)
		end)
		read(board.key)
	end
end

function LeaderboardService.Start()
	local lobby = workspace:WaitForChild("Lobby", 10)
	local art = lobby and lobby:FindFirstChild("Lobby Art")
	local old = art and art:FindFirstChild("Rankings")
	local rowAnchor = old and old:FindFirstChild("RowAnchor")
	local start = if rowAnchor and rowAnchor:IsA("BasePart") then rowAnchor.Position else nil
	if old then
		-- The Studio kiosks; the floor inlay in front of them stays.
		for _, item in old:GetChildren() do
			if item.Name ~= "Promenade inlay" and item.Name ~= "RowAnchor" and item.Name ~= "PromptAnchor" then
				item:Destroy()
			end
		end
	end
	local folder = Instance.new("Model")
	folder.Name = "Leaderboards"
	folder.Parent = workspace
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for i, board in Leaderboards.Boards do
		local x = if start then start.X + (i - 1) * 14 else FIRST_BOARD_X + (i - 1) * STEP
		buildBoard(folder, board, x, if start then start.Z else ROW_Z, ignore)
	end
	published.Parent = ReplicatedStorage
	watchStudioTest()
	while true do
		publish()
		task.wait(2)
	end
end

return LeaderboardService
