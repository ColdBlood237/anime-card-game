--!strict
-- Card tables: shows a "Sit & Play" prompt on every free seat of each table, seats the
-- player who uses it, and tracks who is waiting at each table. When a table is full it
-- starts a match (MatchService); when someone stands up or leaves, it cancels it.
--
-- Tables are built in Studio: a Model tagged "GameTable" with one Seat part per chair
-- (named Seat1, Seat2, ...). Players can only sit through the prompt, not by walking
-- into a seat, and leave by jumping.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local MatchService = require(script.Parent.MatchService)

local TABLE_TAG = "GameTable"
-- Extra studs allowed on top of the prompt distance, for movement during network lag.
local DISTANCE_TOLERANCE = 4

local TableService = {}

local lastPromptUse: { [Player]: number } = {}

local function getSeats(tableModel: Model): { Seat }
	local seats = {}
	for _, child in tableModel:GetChildren() do
		if child:IsA("Seat") then
			table.insert(seats, child)
		end
	end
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

local function onTableChanged(tableModel: Model)
	local seated = TableService.GetSeatedPlayers(tableModel)
	local seatCount = #getSeats(tableModel)
	local names = {}
	for _, player in seated do
		table.insert(names, player.Name)
	end
	print(`[TableService] {tableModel.Name}: {#seated}/{seatCount} seated ({table.concat(names, ", ")})`)

	if #seated == seatCount then
		MatchService.StartMatch(tableModel, seated)
	else
		-- Someone stood up or left: a match at this table can't go on.
		MatchService.CancelMatch(tableModel, "Your opponent left the match.")
	end
end

local function trySit(player: Player, seat: Seat)
	-- Rate limit: ignore a player who triggers prompts too quickly.
	local now = os.clock()
	if now - (lastPromptUse[player] or 0) < Config.TablePromptCooldown then
		return
	end
	lastPromptUse[player] = now

	if seat.Occupant then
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

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		prompt.Enabled = seat.Occupant == nil
		onTableChanged(tableModel)
	end)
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
	for _, seat in seats do
		setupSeat(seat, instance)
	end
end

function TableService.Init() end

function TableService.Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastPromptUse[player] = nil
	end)

	CollectionService:GetInstanceAddedSignal(TABLE_TAG):Connect(setupTable)
	for _, instance in CollectionService:GetTagged(TABLE_TAG) do
		setupTable(instance)
	end
end

return TableService
