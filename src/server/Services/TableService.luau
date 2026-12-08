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
local request = ReplicatedStorage.Remotes.TableAction :: RemoteEvent

local TABLE_TAG = "GameTable"
-- Extra studs allowed on top of the prompt distance, for movement during network lag.
local DISTANCE_TOLERANCE = 4

local TableService = {}

local chairAccents: { [Seat]: Model } = {}
local boards: { [Model]: TextLabel } = {}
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
	local label = boards[tableModel]
	local event = tableModel:GetAttribute("PublicMatch")
	if label then
		label.Text = if type(event) == "string" then event else string.format("%s  ·  %d/%d", mode, #seated, count)
		label.TextColor3 = if type(event) == "string"
			then Color3.fromHex("FFD21F")
			elseif #seated > 0 then Color3.fromHex("BDE7FF")
			else Color3.new(1, 1, 1)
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
	frame.Position = UDim2.new(0, 0, 1, 1)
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
	billboard.Adornee = seats[1]
	billboard.StudsOffsetWorldSpace = instance:GetPivot().Position - seats[1].Position + Vector3.new(0, 4.3, 0)
	billboard.Size = UDim2.fromOffset(226, 40)
	billboard.MaxDistance = 35
	billboard.AlwaysOnTop = true
	billboard:AddTag("ArenaBillboard")
	billboard.Parent = instance
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -8, 1, -6)
	label.Position = UDim2.fromOffset(4, 3)
	label.BackgroundColor3 = Color3.fromHex("0B1640")
	label.BackgroundTransparency = 0.1
	label.BorderSizePixel = 0
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.15
	label.Parent = billboard
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromHex("4FA3FF")
	stroke.Thickness = 2
	stroke.Parent = label
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	inset.Parent = label
	boards[instance] = label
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
