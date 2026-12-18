--!strict
-- Card tables: shows a "Sit & Play" prompt on every free seat of each table, seats the
-- player who uses it, and tracks who is waiting at each table. When a table is full it
-- starts a match (MatchService); when someone stands up or leaves, it cancels it.
--
-- Tables are built in Studio: a Model tagged "GameTable" with one Seat part per chair
-- (named Seat1, Seat2, ...). Players can only sit through the prompt, not by walking
-- into a seat, and leave by jumping.

local CollectionService = game:GetService("CollectionService")
local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local MatchService = require(script.Parent.MatchService)
local Progression = require(script.Parent.ProgressionService)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ChairModels = require(ReplicatedStorage.Shared.ChairModels)
local LobbyCatalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local startAiMatch = ReplicatedStorage.Remotes.StartAiMatch :: RemoteEvent
local tutorialAction = ReplicatedStorage.Remotes.TutorialAction :: RemoteEvent
local matchUpdated = ReplicatedStorage.Remotes.MatchUpdated :: RemoteEvent

local TABLE_TAG = "GameTable"
-- Extra studs allowed on top of the prompt distance, for movement during network lag.
local DISTANCE_TOLERANCE = 4

local TableService = {}

local waitingAt: { [Player]: Model } = {}
local lastAiRequest: { [Player]: number } = {}

local lastPromptUse: { [Player]: number } = {}
local pendingTutorial: { [Player]: boolean } = {}
local lastTutorialRequest: { [Player]: number } = {}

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
	local seats = getSeats(tableModel)
	local count = #seats
	local occupancy = #seated
	for _, seat in seats do
		if seat:GetAttribute("PracticeBotReserved") == true then
			occupancy += 1
		end
	end
	tableModel:SetAttribute("TableSeats", count)
	tableModel:SetAttribute("TableOccupancy", occupancy)
	for _, player in seated do
		waitingAt[player] = tableModel
		player:SetAttribute("WaitingTable", tableModel.Name)
		player:SetAttribute("WaitingMode", mode)
		player:SetAttribute("TableSeats", count)
		player:SetAttribute("TableOccupancy", occupancy)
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
	local mode = tableModel:GetAttribute("Mode") or "Duel"
	if #seated == #getSeats(tableModel) then
		MatchService.StartMatch(tableModel, seated, mode :: string)
	end
end

local CHAIR_PART_NAMES = {
	["Wood chair seat"] = true,
	["Chair leg"] = true,
	["Chair back rail"] = true,
	["Back post"] = true,
}

-- Studio tables have individual wooden chair parts next to each invisible Seat.
local function getChairParts(tableModel: Model, seats: { Seat }): { [Seat]: { [BasePart]: number } }
	local parts: { [Seat]: { [BasePart]: number } } = {}
	for _, seat in seats do
		parts[seat] = { [seat] = seat.Transparency }
	end
	for _, child in tableModel:GetChildren() do
		if child:IsA("BasePart") and CHAIR_PART_NAMES[child.Name] then
			local nearest: Seat? = nil
			local distance = 3
			for _, seat in seats do
				local candidate = (seat.Position - child.Position).Magnitude
				if candidate < distance then
					nearest, distance = seat, candidate
				end
			end
			if nearest then
				parts[nearest][child] = child.Transparency
			end
		end
	end
	return parts
end

local function onStartAiMatch(player: Player)
	local now = os.clock()
	if now - (lastAiRequest[player] or -math.huge) < Config.TablePromptCooldown then
		return
	end
	lastAiRequest[player] = now
	local model = waitingAt[player]
	if not model or MatchService.IsActive(model) or #getSeats(model) ~= 2 then
		return
	end
	local seated = TableService.GetSeatedPlayers(model)
	if #seated == 1 and seated[1] == player then
		MatchService.StartMatch(model, seated, "Practice")
	end
end

local function freeTutorialSeat(player: Player): (Model?, Seat?)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil, nil
	end
	local bestModel: Model? = nil
	local bestSeat: Seat? = nil
	local bestDistance = math.huge
	for _, instance in CollectionService:GetTagged(TABLE_TAG) do
		if not instance:IsA("Model") or MatchService.IsActive(instance) then
			continue
		end
		local seats = getSeats(instance)
		if #seats ~= 2 or #TableService.GetSeatedPlayers(instance) > 0 then
			continue
		end
		if
			seats[1].Occupant
			or seats[2].Occupant
			or seats[1]:GetAttribute("PracticeBotReserved")
			or seats[2]:GetAttribute("PracticeBotReserved")
		then
			continue
		end
		local distance = (seats[1].Position - root.Position).Magnitude
		if distance < bestDistance then
			bestModel, bestSeat, bestDistance = instance, seats[1], distance
		end
	end
	return bestModel, bestSeat
end

local function onTutorialAction(player: Player, action: unknown)
	if action ~= "Ready" and action ~= "Replay" then
		return
	end
	local at = os.clock()
	if at - (lastTutorialRequest[player] or -math.huge) < 0.5 then
		return
	end
	lastTutorialRequest[player] = at
	if action == "Replay" then
		pendingTutorial[player] = nil
		local model = waitingAt[player]
		if model and #getSeats(model) == 2 and not MatchService.IsActive(model) then
			local seated = TableService.GetSeatedPlayers(model)
			if #seated == 1 and seated[1] == player and not player:GetAttribute("InTower") then
				MatchService.StartMatch(model, seated, "Tutorial", true)
			end
		end
		return
	end
	if pendingTutorial[player] then
		return
	end
	pendingTutorial[player] = true
	task.spawn(function()
		while player.Parent == Players and pendingTutorial[player] do
			local status = Progression.GetTutorial(player)
			if status and status ~= "new" then
				break
			end
			if status == "new" and not (player:GetAttribute("TutorialJoinedLogged") == true) then
				player:SetAttribute("TutorialJoinedLogged", true)
				pcall(function()
					AnalyticsService:LogOnboardingFunnelStepEvent(player, 1, "Joined")
				end)
			end
			if status == "new" and not player:GetAttribute("InCardMatch") and not player:GetAttribute("InTower") then
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 and not humanoid.SeatPart then
					local model, seat = freeTutorialSeat(player)
					if model and seat then
						seat:Sit(humanoid)
						task.wait(0.25)
						local seated = TableService.GetSeatedPlayers(model)
						if
							seat.Occupant == humanoid
							and #seated == 1
							and seated[1] == player
							and not MatchService.IsActive(model)
						then
							MatchService.StartMatch(model, { player }, "Tutorial")
							if player:GetAttribute("InCardMatch") then
								break
							end
						end
					else
						matchUpdated:FireClient(
							player,
							{ phase = "TutorialWaiting", message = "Finding a table for your first match…" }
						)
					end
				end
			end
			task.wait(3)
		end
		pendingTutorial[player] = nil
	end)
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

	if
		seat.Occupant
		or seat:GetAttribute("PracticeBotReserved") == true
		or (seat.Parent and seat.Parent:IsA("Model") and MatchService.IsActive(seat.Parent))
	then
		return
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

local function setupSeat(seat: Seat, tableModel: Model, chairParts: { [BasePart]: number })
	-- Only the prompt seats players; walking into the seat does nothing.
	seat.CanTouch = false

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Config.TablePromptActionText
	prompt.ObjectText = tableModel.Name
	prompt.MaxActivationDistance = Config.TablePromptDistance
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	local function updatePrompt()
		prompt.Enabled = seat.Occupant == nil and seat:GetAttribute("PracticeBotReserved") ~= true
	end
	updatePrompt()
	prompt.Parent = seat
	seat:GetAttributeChangedSignal("PracticeBotReserved"):Connect(function()
		updatePrompt()
		refresh(tableModel)
	end)

	prompt.Triggered:Connect(function(player: Player)
		trySit(player, seat)
	end)

	local equippedChair: Model? = nil
	local revision = 0

	local function showChair(replacement: Model?)
		if equippedChair then
			equippedChair:Destroy()
		end
		equippedChair = replacement
		for part, transparency in chairParts do
			part.Transparency = if replacement then 1 else transparency
		end
		if replacement then
			replacement.Name = "EquippedChairSkin"
			replacement.Parent = seat
		end
	end

	local function updateChair()
		revision += 1
		local currentRevision = revision
		local player = getSeatedPlayer(seat)
		local id = player and player:GetAttribute("ChairSkin")
		if not player or type(id) ~= "string" or id == "classic" or not LobbyCatalog.GetSkin(id) then
			showChair(nil)
			return
		end

		local replacement = ChairModels.Create(id, seat.CFrame, true)
		-- A chair mesh may load after the player changes skins or leaves this seat.
		if
			currentRevision ~= revision
			or seat.Parent ~= tableModel
			or getSeatedPlayer(seat) ~= player
			or player:GetAttribute("ChairSkin") ~= id
		then
			replacement:Destroy()
			return
		end
		showChair(replacement)
	end

	local skinConnection: RBXScriptConnection? = nil
	local function occupantChanged()
		updatePrompt()
		if skinConnection then
			skinConnection:Disconnect()
			skinConnection = nil
		end
		local player = getSeatedPlayer(seat)
		if player then
			skinConnection = player:GetAttributeChangedSignal("ChairSkin"):Connect(updateChair)
		end
		task.spawn(updateChair)
	end

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		occupantChanged()
		onTableChanged(tableModel)
	end)
	seat.Destroying:Connect(function()
		revision += 1
		if skinConnection then
			skinConnection:Disconnect()
		end
		showChair(nil)
	end)
	if seat.Occupant then
		occupantChanged()
	end
end

-- Where the HUD hangs: an Attachment at the centre of the tabletop's top surface. A
-- designer can place one named "HudCenter" anywhere in the model; otherwise it is worked
-- out from the tabletop parts (or, failing that, the widest non-seat part), so an
-- off-centre pivot, the chairs or decorations can't pull the HUD sideways.
local function ensureTableCenter(model: Model)
	local placed = model:FindFirstChild("HudCenter", true)
	if placed and placed:IsA("Attachment") then
		return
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
end

local function setupTable(instance: Instance)
	if not instance:IsA("Model") then
		warn(`[TableService] {instance:GetFullName()} is tagged {TABLE_TAG} but is not a Model`)
		return
	end
	local seats = getSeats(instance)
	if #seats == 0 then
		warn(`[TableService] {instance:GetFullName()} has no Seat parts`)
		return
	end
	instance:SetAttribute("Mode", if #seats == 4 then "Party" else "Duel")
	ensureTableCenter(instance)
	refresh(instance)
	local chairParts = getChairParts(instance, seats)
	for _, seat in seats do
		setupSeat(seat, instance, chairParts[seat])
	end
end

function TableService.Init() end

function TableService.Start()
	startAiMatch.OnServerEvent:Connect(onStartAiMatch)
	tutorialAction.OnServerEvent:Connect(onTutorialAction)
	Players.PlayerRemoving:Connect(function(player: Player)
		pendingTutorial[player] = nil
		lastTutorialRequest[player] = nil
		lastPromptUse[player] = nil
		lastAiRequest[player] = nil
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
