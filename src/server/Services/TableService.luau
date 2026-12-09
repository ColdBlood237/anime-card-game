--!strict
-- Card tables: shows a "Sit & Play" prompt on every free seat of each table, seats the
-- player who uses it, and tracks who is waiting at each table. When a table is full it
-- starts a match (MatchService); when someone stands up or leaves, it cancels it.
--
-- Tables are built in Studio: a Model tagged "GameTable" with one Seat part per chair
-- (named Seat1, Seat2, ...). Players can only sit through the prompt, not by walking
-- into a seat, and leave by jumping.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local MatchService = require(script.Parent.MatchService)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ChairModels = require(ReplicatedStorage.Shared.ChairModels)
local LobbyCatalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local request = ReplicatedStorage.Remotes.TableAction :: RemoteEvent

local TABLE_TAG = "GameTable"
-- Mostly world-sized (studs) so a near table's HUD is big and a far one small, like the
-- reference, plus a pixel part so far tables stay readable on small screens.
local HUD_SIZE = UDim2.new(4.4, 70, 2.3, 36)
local HUD_HEIGHT = 2.6 -- studs above the tabletop surface to the middle of the stack
local LIVE_HEIGHT = 40
-- Extra studs allowed on top of the prompt distance, for movement during network lag.
local DISTANCE_TOLERANCE = 4

local TableService = {}

local chairAccents: { [Seat]: Model } = {}
-- The floating HUD over each table: an idle stack (mode, seats, win reward) while the
-- table waits for players, and the live match line while a match runs.
type Board = { idle: Frame, mode: TextLabel, seats: TextLabel, reward: TextLabel, live: TextLabel }
local boards: { [Model]: Board } = {}
local waitingAt: { [Player]: Model } = {}
local lastAction: { [Player]: number } = {}

local lastPromptUse: { [Player]: number } = {}

local function getSeats(tableModel: Model): { Seat }
	local seats = {}
	for _, child in tableModel:GetChildren() do
		if child:IsA("Seat") then
			table.insert(seats, child)
		end
	end
	table.sort(seats, function(a, b)
		return a.Name < b.Name
	end)
	return seats
end

local function getSeatedPlayer(seat: Seat): Player?
	local occupant = seat.Occupant
	if not occupant then
		return nil
	end
	local character = occupant.Parent
	if character and character:IsA("Model") then
		return Players:GetPlayerFromCharacter(character)
	end
	return nil
end

-- Returns the players seated at a table.
function TableService.GetSeatedPlayers(tableModel: Model): { Player }
	local seated = {}
	for _, seat in getSeats(tableModel) do
		local player = getSeatedPlayer(seat)
		if player then
			table.insert(seated, player)
		end
	end
	return seated
end

local function refresh(tableModel: Model)
	local seated = TableService.GetSeatedPlayers(tableModel)
	local mode = tableModel:GetAttribute("Mode") or "Duel"
	local count = #getSeats(tableModel)
	local board = boards[tableModel]
	local event = tableModel:GetAttribute("PublicMatch") -- set by MatchService while a match runs
	if board then
		local inMatch = type(event) == "string"
		board.idle.Visible = not inMatch
		board.live.Visible = inMatch
		board.live.Text = if inMatch then event :: string else ""
		board.mode.Text = (mode :: string) .. " Mode"
		board.seats.Text = string.format("%d/%d", #seated, count)
		-- Practice pays nothing (ProgressionService.RecordMatch); the others pay the win cash.
		board.reward.Visible = mode ~= "Practice"
		board.reward.Text = "WIN +$" .. LobbyCatalog.Settings.winCash
	end
	for _, player in seated do
		waitingAt[player] = tableModel
		player:SetAttribute("WaitingTable", tableModel.Name)
		player:SetAttribute("WaitingMode", mode)
		player:SetAttribute("TableSeats", count)
		player:SetAttribute("TableOccupancy", #seated)
	end
end

local function onTableChanged(tableModel: Model)
	for player, tableAt in waitingAt do
		if tableAt == tableModel and not table.find(TableService.GetSeatedPlayers(tableModel), player) then
			waitingAt[player] = nil
			player:SetAttribute("WaitingTable", nil)
			MatchService.CancelMatch(tableModel, "A player left the table.")
		end
	end
	refresh(tableModel)
	local seated = TableService.GetSeatedPlayers(tableModel)
	if #seated == 0 then
		local original = tableModel:GetAttribute("DefaultArenaMode")
		if original then
			tableModel:SetAttribute("Mode", original)
			refresh(tableModel)
		end
	end
	local mode = tableModel:GetAttribute("Mode") or "Duel"
	if mode ~= "Practice" and #seated == #getSeats(tableModel) then
		MatchService.StartMatch(tableModel, seated, mode :: string)
	end
end

local function updateAccent(seat: Seat)
	local existing = chairAccents[seat]
	if existing then
		existing:Destroy()
	end
	chairAccents[seat] = nil
	local player = getSeatedPlayer(seat)
	local id = player and player:GetAttribute("ChairSkin")
	if type(id) == "string" and id ~= "classic" then
		local accent = ChairModels.Create(id, seat.CFrame, true)
		accent.Name = "EquippedChairSkin"
		accent.Parent = seat
		chairAccents[seat] = accent
	end
end

local function onAction(player: Player, action: unknown)
	if type(action) ~= "string" or os.clock() - (lastAction[player] or -1) < Config.TablePromptCooldown then
		return
	end
	lastAction[player] = os.clock()
	local model = waitingAt[player]
	if not model or MatchService.IsActive(model) then
		return
	end
	local seated = TableService.GetSeatedPlayers(model)
	if #seated ~= 1 or seated[1] ~= player then
		return
	end
	local capacity = #getSeats(model)
	if action == "Mode" then
		local modes = if capacity == 4 then { "Party" } else { "Duel", "Practice" }
		local current = table.find(modes, model:GetAttribute("Mode") or "Duel") or 0
		model:SetAttribute("Mode", modes[current % #modes + 1])
		refresh(model)
	elseif capacity == 2 and action == "Bot" then
		MatchService.StartMatch(model, seated, "Practice")
	end
end

local function trySit(player: Player, seat: Seat)
	if player:GetAttribute("InTower") then
		return
	end
	-- Rate limit: ignore a player who triggers prompts too quickly.
	local now = os.clock()
	if now - (lastPromptUse[player] or 0) < Config.TablePromptCooldown then
		return
	end
	lastPromptUse[player] = now

	if seat.Occupant or (seat.Parent and seat.Parent:IsA("Model") and MatchService.IsActive(seat.Parent)) then
		return
	end

	local model = seat.Parent
	if model and model:IsA("Model") then
		local mode = model:GetAttribute("Mode")
		if mode == "Practice" and #TableService.GetSeatedPlayers(model) > 0 then
			return
		end
	end

	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return -- dead, or already sitting somewhere
	end
	if not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - seat.Position).Magnitude > Config.TablePromptDistance + DISTANCE_TOLERANCE then
		return
	end

	seat:Sit(humanoid)
end

local function setupSeat(seat: Seat, tableModel: Model)
	-- Only the prompt seats players; walking into the seat does nothing.
	seat.CanTouch = false

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Config.TablePromptActionText
	prompt.ObjectText = tableModel.Name
	prompt.MaxActivationDistance = Config.TablePromptDistance
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Enabled = seat.Occupant == nil
	prompt.Parent = seat

	prompt.Triggered:Connect(function(player: Player)
		trySit(player, seat)
	end)

	local skinConnection: RBXScriptConnection? = nil
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		prompt.Enabled = seat.Occupant == nil
		if skinConnection then
			skinConnection:Disconnect()
			skinConnection = nil
		end
		local player = getSeatedPlayer(seat)
		if player then
			skinConnection = player:GetAttributeChangedSignal("ChairSkin"):Connect(function()
				updateAccent(seat)
			end)
		end
		updateAccent(seat)
		onTableChanged(tableModel)
	end)
	seat.Destroying:Connect(function()
		if skinConnection then
			skinConnection:Disconnect()
		end
		chairAccents[seat] = nil
	end)
end

local function showSpectatorCards(model: Model, parent: BillboardGui)
	local old = parent:FindFirstChild("Roster")
	if old then
		old:Destroy()
	end
	local raw = model:GetAttribute("SpectatorCards")
	if type(raw) ~= "string" then
		return
	end
	local data = HttpService:JSONDecode(raw)
	local frame = Instance.new("Frame")
	frame.Name = "Roster"
	frame.Position = UDim2.fromOffset(0, LIVE_HEIGHT + 2) -- under the live match line
	frame.Size = UDim2.new(1, 0, 0, #data * 22)
	frame.BackgroundTransparency = 1
	frame.Parent = parent
	for side, entry in data do
		local line = Instance.new("TextLabel")
		line.TextColor3 = Color3.new(1, 1, 1)
		line.TextStrokeTransparency = 0.2
		line.TextSize = 11
		line.Font = Enum.Font.GothamBlack
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.BackgroundTransparency = 1
		line.TextTruncate = Enum.TextTruncate.AtEnd
		line.Text = entry.name
		line.Size = UDim2.fromOffset(78, 20)
		line.Position = UDim2.fromOffset(2, (side - 1) * 22)
		line.Parent = frame
		for i, card in entry.cards do
			local portrait = Instance.new("ImageLabel")
			portrait.Name = card.id
			portrait.BackgroundTransparency = 0.15
			portrait.BackgroundColor3 = Color3.fromRGB(11, 22, 64)
			portrait.Image = if card.image == "PLACEHOLDER" then "" else card.image
			portrait.Size = UDim2.fromOffset(20, 20)
			portrait.Position = UDim2.fromOffset(80 + (i - 1) * 22, (side - 1) * 22)
			if card.imageRect then
				portrait.ImageRectOffset = Vector2.new(card.imageRect.x, card.imageRect.y)
				portrait.ImageRectSize = Vector2.new(card.imageRect.size, card.imageRect.size)
			end
			portrait.Parent = frame
		end
	end
end

-- Where the HUD hangs: an Attachment at the centre of the tabletop's top surface. A
-- designer can place one named "HudCenter" anywhere in the model; otherwise it is worked
-- out from the tabletop parts (or, failing that, the widest non-seat part), so an
-- off-centre pivot, the chairs or decorations can't pull the HUD sideways.
local function tableCenter(model: Model): Attachment
	local placed = model:FindFirstChild("HudCenter", true)
	if placed and placed:IsA("Attachment") then
		return placed
	end
	local top: { BasePart } = {}
	local widest: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and not part:IsA("Seat") then
			if string.find(string.lower(part.Name), "tabletop", 1, true) then
				table.insert(top, part)
			end
			local area = part.Size.X * part.Size.Z
			if
				not string.find(string.lower(part.Name), "chair", 1, true)
				and (not widest or area > widest.Size.X * widest.Size.Z)
			then
				widest = part
			end
		end
	end
	if #top == 0 and widest then
		top = { widest }
	end
	assert(#top > 0, `{model:GetFullName()} has no parts to place its HUD on`)
	-- Bounds of the tabletop in its own orientation (works for any table rotation).
	local frame = top[1].CFrame.Rotation
	local low = Vector3.new(math.huge, math.huge, math.huge)
	local high = -low
	for _, part in top do
		local half = part.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local corner = part.CFrame:PointToWorldSpace(half * Vector3.new(sx, sy, sz))
					local here = frame:PointToObjectSpace(corner)
					low = low:Min(here)
					high = high:Max(here)
				end
			end
		end
	end
	local middle = (low + high) / 2
	local centre = frame:PointToWorldSpace(middle)
	local surface = -math.huge
	for _, part in top do -- the top face, in world height
		surface = math.max(surface, part.Position.Y + part.Size.Y / 2)
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "HudCenter"
	attachment.Parent = top[1]
	attachment.WorldPosition = Vector3.new(centre.X, surface, centre.Z)
	return attachment
end

-- Text with a thick dark outline (like the reference's floating table labels).
local function hudText(
	parent: Instance,
	name: string,
	y: number,
	height: number,
	color: Color3,
	outlineThickness: number
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, y)
	label.Size = UDim2.fromScale(1, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Center
	local outline = Instance.new("UIStroke")
	outline.Color = Color3.fromHex("0B1640")
	outline.Thickness = outlineThickness
	outline.LineJoinMode = Enum.LineJoinMode.Round
	outline.Parent = label
	label.Parent = parent
	return label
end

local function buildBoard(billboard: BillboardGui): Board
	-- Idle stack: mode (small), seats (oversized), reward (green). No background.
	local idle = Instance.new("Frame")
	idle.Name = "Idle"
	idle.BackgroundTransparency = 1
	idle.Size = UDim2.fromScale(1, 1)
	idle.Parent = billboard
	-- Lines share one centre axis and overlap slightly for tight spacing (fractions of
	-- the billboard height).
	local mode = hudText(idle, "Mode", 0, 0.22, Color3.new(1, 1, 1), 3)
	local seats = hudText(idle, "Seats", 0.18, 0.56, Color3.new(1, 1, 1), 4)
	local reward = hudText(idle, "Reward", 0.71, 0.27, Color3.fromHex("8CFF3C"), 3)
	-- Live match line (in-match overlay; the spectator roster hangs under it).
	local live = Instance.new("TextLabel")
	live.Name = "Live"
	live.AnchorPoint = Vector2.new(0.5, 0)
	live.Position = UDim2.fromScale(0.5, 0)
	live.Size = UDim2.new(1, -8, 0, LIVE_HEIGHT)
	live.BackgroundColor3 = Color3.fromHex("0B1640")
	live.BackgroundTransparency = 0.1
	live.BorderSizePixel = 0
	live.TextScaled = true
	live.Font = Enum.Font.FredokaOne
	live.TextColor3 = Color3.fromHex("FFD21F")
	live.TextStrokeTransparency = 0.15
	live.Visible = false
	live.Parent = billboard
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = live
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromHex("4FA3FF")
	stroke.Thickness = 2
	stroke.Parent = live
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	inset.Parent = live
	return { idle = idle, mode = mode, seats = seats, reward = reward, live = live }
end

local function setupTable(instance: Instance)
	if not instance:IsA("Model") then
		warn(`[TableService] {instance:GetFullName()} is tagged {TABLE_TAG} but is not a Model`)
		return
	end
	local mode = instance:GetAttribute("Mode")
	if mode == nil or mode == "Pairs" or mode == "Tower" then
		mode = if instance.Name == "Table 02" or #getSeats(instance) == 4 then "Party" else "Duel"
		instance:SetAttribute("Mode", mode)
	end
	instance:SetAttribute("DefaultArenaMode", mode)
	local seats = getSeats(instance)
	if #seats == 2 and mode == "Party" then
		local center = instance:GetPivot().Position
		for i, offset in { -4.7, 4.7 } do
			local at = center + Vector3.new(offset, -0.36, 0)
			local seat = Instance.new("Seat")
			seat.Name = "Seat" .. (i + 2)
			seat.Anchored = true
			seat.Size = Vector3.new(2.1, 0.5, 2.1)
			seat.Color = Color3.fromRGB(66, 104, 198)
			seat.CFrame = CFrame.lookAt(at, Vector3.new(center.X, at.Y, center.Z))
			seat.Parent = instance
		end
		seats = getSeats(instance)
	end
	if #seats == 0 then
		warn(`[TableService] {instance:GetFullName()} has no Seat parts`)
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TableStatus"
	billboard.Adornee = tableCenter(instance)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, HUD_HEIGHT, 0)
	billboard.Size = HUD_SIZE
	billboard.MaxDistance = 45
	billboard.AlwaysOnTop = false -- floats in the room: walls and pillars hide it like the table
	billboard:AddTag("ArenaBillboard")
	billboard.Parent = instance
	boards[instance] = buildBoard(billboard)
	instance:GetAttributeChangedSignal("SpectatorCards"):Connect(function()
		showSpectatorCards(instance, billboard)
	end)
	instance:GetAttributeChangedSignal("PublicMatch"):Connect(function()
		refresh(instance)
	end)
	refresh(instance)
	for _, seat in seats do
		setupSeat(seat, instance)
	end
end

function TableService.Init() end

function TableService.Start()
	request.OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastPromptUse[player] = nil
		lastAction[player] = nil
		local tableModel = waitingAt[player]
		waitingAt[player] = nil
		if tableModel then
			MatchService.CancelMatch(tableModel, "A player disconnected.", player)
		end
	end)

	CollectionService:GetInstanceAddedSignal(TABLE_TAG):Connect(setupTable)
	for _, instance in CollectionService:GetTagged(TABLE_TAG) do
		setupTable(instance)
	end
end

return TableService
