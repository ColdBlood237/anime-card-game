--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Categories = require(ReplicatedStorage.Shared.Categories)
local Config = require(ReplicatedStorage.Shared.Config)
local Cards = require(script.Parent.Parent.Data.Cards)
local Battle = require(script.Parent.Parent.Match.Battle)
local Tower = require(script.Parent.Parent.Match.Tower)
local Progression = require(script.Parent.ProgressionService)
local Analytics = require(script.Parent.Parent.Analytics)
local Checkout = require(script.Parent.CheckoutService)
local Tools = require(ReplicatedStorage.Shared.MatchTools)

local request = ReplicatedStorage.Remotes.TowerAction :: RemoteEvent
local updated = ReplicatedStorage.Remotes.TowerUpdated :: RemoteEvent
local rng = Random.new()
local Service = {}

type Session = {
	portal: Model,
	phase: string,
	humanoid: Humanoid,
	root: BasePart,
	anchored: boolean,
	speed: number,
	autoRotate: boolean,
	displayDistance: Enum.HumanoidDisplayDistanceType,
	collision: { [BasePart]: { collide: boolean, touch: boolean } },
	streamFocus: BasePart?,
	run: Tower.Run?,
}
local sessions: { [Player]: Session } = {}
local requests: { [Player]: number } = {}
local prompts: { [Model]: ProximityPrompt } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function send(player: Player, state: { [string]: any })
	if player.Parent == Players then
		updated:FireClient(player, state)
	end
end

local function close(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	local humanoid = session.humanoid
	if humanoid.Parent then
		humanoid.WalkSpeed = session.speed
		humanoid.AutoRotate = session.autoRotate
		humanoid.DisplayDistanceType = session.displayDistance
	end
	if session.root.Parent then
		session.root.Anchored = session.anchored
	end
	for part, previous in session.collision do
		if part.Parent then
			part.CanCollide, part.CanTouch = previous.collide, previous.touch
		end
	end
	if session.streamFocus then
		local focus = session.streamFocus
		task.delay(Config.TowerArenaFadeOut, function()
			local current = sessions[player]
			if player.Parent == Players and (not current or current.streamFocus ~= focus) then
				player:RemoveReplicationFocus(focus)
			end
		end)
	end
	player:SetAttribute("InTower", false)
	send(player, { phase = "Closed" })
end

local function preview(player: Player, session: Session)
	local floor = Progression.GetTower(player)
	if floor == nil then
		close(player)
		send(player, { phase = "Unavailable", message = "Progress is unavailable. Rejoin to try again." })
		return
	end
	local complete = floor >= Config.TowerFloors
	session.phase = "Preview"
	session.run = nil
	send(player, {
		phase = "Preview",
		floor = math.min(floor + 1, Config.TowerFloors),
		completed = floor,
		boss = if complete then nil else Tower.PublicBoss(Tower.Boss(floor + 1)),
		complete = complete,
	})
end

local function open(player: Player, portal: Model, prompt: ProximityPrompt)
	if
		sessions[player]
		or player.Parent ~= Players
		or player:GetAttribute("WaitingTable")
		or player:GetAttribute("InCardMatch")
	then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not character
		or not humanoid
		or humanoid.Health <= 0
		or humanoid.SeatPart
		or not root
		or not root:IsA("BasePart")
	then
		return
	end
	local source = prompt.Parent
	local position = if source and source:IsA("BasePart") then source.Position else portal:GetPivot().Position
	if (position - root.Position).Magnitude > Config.TowerPortalDistance + 2 then
		return
	end
	if Progression.GetTower(player) == nil then
		send(player, { phase = "Unavailable", message = "Your progress is loading. Try the portal again in a moment." })
		return
	end
	local arena = workspace:FindFirstChild("TowerArena")
	local anchor = arena and arena:FindFirstChild("TowerArenaAnchor")
	local scenery = arena and arena:FindFirstChild("Scenery")
	if not (anchor and anchor:IsA("BasePart") and scenery and scenery:IsA("Model")) then
		send(player, { phase = "Unavailable", message = "The Tower arena is unavailable. Try again later." })
		return
	end
	local session: Session = {
		portal = portal,
		phase = "Loading",
		humanoid = humanoid,
		root = root,
		anchored = root.Anchored,
		speed = humanoid.WalkSpeed,
		autoRotate = humanoid.AutoRotate,
		displayDistance = humanoid.DisplayDistanceType,
		collision = {},
		streamFocus = if workspace.StreamingEnabled then anchor else nil,
		run = nil,
	}
	sessions[player] = session
	player:SetAttribute("InTower", true)
	root.Anchored = true
	humanoid.WalkSpeed = 0
	humanoid.AutoRotate = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			session.collision[part] = { collide = part.CanCollide, touch = part.CanTouch }
			part.CanCollide, part.CanTouch = false, false
		end
	end
	if session.streamFocus then
		player:AddReplicationFocus(session.streamFocus)
		pcall(player.RequestStreamAroundAsync, player, anchor.Position, Config.TowerArenaStreamTimeout)
	end
	if sessions[player] ~= session then
		return
	end
	if humanoid.Health <= 0 or root.Parent ~= character then
		close(player)
		return
	end
	preview(player, session)
end

local function sendRoll(player: Player, run: Tower.Run)
	local current = run.current
	send(player, {
		phase = "Build",
		round = run.round,
		revision = run.revision,
		endsAt = run.endsAt,
		card = if current then Cards.ToPublic(current) else nil,
		slots = Tower.PublicLineup(run.lineup),
		-- Paid tools. Stats only after REVEAL ALL and only for rolled cards; this goes to
		-- this player alone.
		canReroll = Tower.CanReroll(run, run.revision, now()),
		revealed = run.revealed,
		stats = Tower.RevealedStats(run),
		best = if run.bestRevision == run.revision and current then run.best else nil,
		odds = Tower.Odds(run),
	})
end

local function finishWin(player: Player, session: Session, run: Tower.Run): boolean
	if Progression.ClearTowerFloor(player, run.floor) then
		return true
	end
	if sessions[player] == session then
		send(
			player,
			{ phase = "SaveFailed", message = "Your clear could not be confirmed. Retry saving before continuing." }
		)
	end
	return false
end

local function playFloor(player: Player, session: Session, run: Tower.Run)
	task.wait(Config.TowerReadySeconds + Config.TowerGoSeconds)
	if sessions[player] ~= session then
		return
	end
	session.phase = "Build"

	for _ = 1, #Categories do
		Tower.BeginRound(run, now())
		sendRoll(player, run)
		while sessions[player] == session and run.current and now() < run.endsAt do
			task.wait(0.1)
		end
		if sessions[player] ~= session then
			return
		end
		Tower.AutoPlace(run, rng)
		sendRoll(player, run)
		task.wait(Config.TowerAssignPauseSeconds)
		if sessions[player] ~= session then
			return
		end
	end

	session.phase = "Battle"
	local bossLineup = {}
	for _, category in Categories do
		bossLineup[category.id] = run.boss
	end
	local clashes, result = Battle.ResolveLineups({ run.lineup, bossLineup })
	local fightAt = workspace:GetServerTimeNow() + Config.BattleIntroSeconds
	send(player, {
		phase = "BattleIntro",
		fightAt = fightAt,
		fighters = {
			{ userId = player.UserId, name = player.DisplayName, cards = Tower.PublicLineup(run.lineup) },
			{
				userId = 0,
				name = run.boss.name,
				cards = Tower.PublicLineup(bossLineup),
				portrait = Cards.ToPublic(run.boss),
				boss = true, -- the showdown shows its name in red
			},
		},
	})
	task.wait(math.max(0, fightAt + Config.BattleOpeningSeconds - workspace:GetServerTimeNow()))
	for index, clash in clashes do
		if sessions[player] ~= session then
			return
		end
		send(player, { phase = "Clash", index = index, clash = clash })
		task.wait(Config.BattleClashSeconds)
	end
	if sessions[player] ~= session then
		return
	end

	local won = result.winner == 1
	Analytics.TowerFloor(player, run.floor, if won then "Clear" else "Loss") -- a tie counts as a loss
	session.phase = if won then "Saving" else "Results"
	local saved = not won or finishWin(player, session, run)
	if sessions[player] ~= session then
		return
	end
	session.phase = if saved then "Results" else "SaveFailed"
	local complete = won and run.floor == Config.TowerFloors
	send(player, {
		phase = "Result",
		result = result,
		tower = {
			floor = run.floor,
			won = won,
			complete = complete,
			saved = saved,
			reward = if won then Config.TowerReward(run.floor) else 0,
			nextReward = if run.floor < Config.TowerFloors then Config.TowerReward(run.floor + 1) else nil,
		},
	})
end

local function startFloor(player: Player, session: Session)
	local floor = Progression.GetTower(player)
	if floor == nil or floor >= Config.TowerFloors then
		return
	end
	local run = Tower.new(floor + 1, rng)
	session.run = run
	session.phase = "Ready"
	send(player, {
		phase = "Ready",
		floor = run.floor,
		completed = floor,
		boss = Tower.PublicBoss(run.boss),
		endsAt = now() + Config.TowerReadySeconds,
	})
	task.spawn(playFloor, player, session, run)
end

-- Paid build tools go through the shared paid-action checkout: one prompt at a time,
-- idempotent receipts, `valid` re-checked when the receipt arrives, and a saved free
-- retry of the same tool if it no longer applies (e.g. the round ended during the prompt).
local function buyTool(player: Player, session: Session, run: Tower.Run, action: string, revision: number)
	local function live(): boolean
		return sessions[player] == session and session.run == run and session.phase == "Build"
	end
	local kind: Tools.PaidTowerKind, valid: () -> boolean, apply: () -> ()
	if action == "BuyReroll" then
		kind = "towerReroll"
		valid = function()
			return live() and Tower.CanReroll(run, revision, now())
		end
		apply = function()
			Tower.Reroll(run, revision, now())
		end
	elseif action == "BuyReveal" then
		kind = "towerReveal" -- once per floor
		valid = function()
			return live() and not run.revealed
		end
		apply = function()
			run.revealed = true
		end
	else
		kind = "towerSeeBest" -- per rolled card
		valid = function()
			return live()
				and run.current ~= nil
				and run.revision == revision
				and now() < run.endsAt
				and run.bestRevision ~= revision
		end
		apply = function()
			run.best, run.bestRevision = Tower.BestSlot(run), revision
		end
	end
	if not valid() then
		return
	end
	Checkout.PromptPaidMatchAction(player, kind, valid, function(): boolean
		if not valid() then
			return false
		end
		apply()
		sendRoll(player, run)
		return true
	end)
end

local function onAction(player: Player, action: unknown, revision: unknown, cardId: unknown, categoryId: unknown)
	if type(action) ~= "string" or now() - (requests[player] or 0) < Config.TowerActionCooldown then
		return
	end
	requests[player] = now()
	local session = sessions[player]
	if not session then
		return
	end
	if action == "Leave" then
		close(player)
	elseif action == "Enter" and (session.phase == "Preview" or session.phase == "Results") then
		-- From Results this is RETRY / NEXT FLOOR: straight into the ready countdown.
		startFloor(player, session)
	elseif action == "Gate" and (session.phase == "Results" or session.phase == "SaveFailed") then
		preview(player, session) -- results LEAVE: back to the gate with the floor updated
	elseif action == "Skip" and session.phase == "Preview" then
		local floor, skips = Progression.GetTower(player)
		if not floor or revision ~= floor + 1 or skips == 0 or floor + 1 >= Config.TowerFloors then
			return
		end
		session.phase = "Skipping"
		local used = Progression.UseTowerSkip(player, floor + 1)
		if used then
			Analytics.TowerFloor(player, floor + 1, "Skip")
		end
		if sessions[player] == session then
			preview(player, session)
			send(player, {
				phase = "Notice",
				message = if used
					then ("Floor skipped · +$%d cash"):format(Config.TowerReward(floor + 1))
					else "Could not confirm the skip. Try again.",
			})
		end
	elseif action == "RetrySave" and session.phase == "SaveFailed" and session.run then
		session.phase = "Saving"
		local saved = finishWin(player, session, session.run)
		if sessions[player] == session then
			session.phase = if saved then "Results" else "SaveFailed"
			if saved then
				preview(player, session)
			end
		end
	elseif session.phase == "Build" and session.run and type(revision) == "number" then
		local run = session.run
		if action == "BuyReroll" or action == "BuyReveal" or action == "BuySeeBest" then
			buyTool(player, session, run, action, revision)
		elseif action == "Place" and type(cardId) == "string" and type(categoryId) == "string" then
			if Tower.Place(run, cardId, categoryId, revision, now()) then
				sendRoll(player, run)
			end
		end
	end
end

local function setupPortal(instance: Instance)
	if not instance:IsA("Model") or prompts[instance] then
		return
	end
	local contact = instance.PrimaryPart
	if not contact then
		warn("[Tower] TowerPortal must have a PrimaryPart:", instance:GetFullName())
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EnterTower"
	prompt.ActionText = "Open Tower"
	prompt.ObjectText = "Battle Tower"
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = Config.TowerPortalDistance
	prompt.Parent = contact
	prompts[instance] = prompt
	prompt.Triggered:Connect(function(player)
		open(player, instance, prompt)
	end)
end

local function watch(player: Player)
	player.CharacterRemoving:Connect(function()
		close(player)
	end)
end

function Service.Start()
	request.OnServerEvent:Connect(onAction)
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		close(player)
		requests[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	CollectionService:GetInstanceAddedSignal("TowerPortal"):Connect(setupPortal)
	CollectionService:GetInstanceRemovedSignal("TowerPortal"):Connect(function(instance)
		if not instance:IsA("Model") then
			return
		end
		local prompt = prompts[instance]
		if prompt then
			prompt:Destroy()
		end
		prompts[instance] = nil
		for player, session in sessions do
			if session.portal == instance then
				close(player)
			end
		end
	end)
	for _, portal in CollectionService:GetTagged("TowerPortal") do
		setupPortal(portal)
	end
end

return Service
