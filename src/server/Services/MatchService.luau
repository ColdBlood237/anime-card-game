--!strict
-- Runs a match at a card table once it is full (TableService starts it).
-- Built so far (see game.md):
--   0. Universe vote: players vote, the server picks the universe.
--   1. Auction: the universe's cards are shuffled and auctioned one at a time until every
--      player has Config.CardsPerPlayer cards (Match/Auction.luau). Players see each
--      card's rarity, not its stats.
--   2. Placement: each player puts their cards into the five categories, one per
--      category (Match/Placement.luau). Unplaced cards go into empty ones at random.
--   3. Battle: the assigned stats resolve five animated clashes.
--   4. Result: the result stays on screen for Config.RematchSeconds. If every player
--      presses Rematch, a new match starts at the same table; Leave (or the timer
--      running out) stands the player up so they return to the hub.
--
-- Clients receive the match state through MatchUpdated and send requests through
-- CastUniverseVote, PlaceBid, PassCard, PlaceCard, RequestRematch and LeaveTable. The
-- server decides everything; every request is validated and rate-limited.

local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TableSpectate = require(ReplicatedStorage.Shared.TableSpectate)
local Data = script.Parent.Parent.Data
local Cards = require(Data.Cards)
local Universes = require(Data.Universes)
local Auction = require(script.Parent.Parent.Match.Auction)
local Placement = require(script.Parent.Parent.Match.Placement)
local Battle = require(script.Parent.Parent.Match.Battle)
local BotBrain = require(script.Parent.Parent.Match.BotBrain)
local Contestant = require(script.Parent.Parent.Match.Contestant)
local PracticeBot = require(script.Parent.Parent.Match.PracticeBot)
local TutorialMatch = require(script.Parent.Parent.Match.TutorialMatch)
local Progression = require(script.Parent.ProgressionService)
local Checkout = require(script.Parent.CheckoutService)
local Analytics = require(script.Parent.Parent.Analytics)
type Entry = Contestant.Contestant

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CastUniverseVote = Remotes:WaitForChild("CastUniverseVote") :: RemoteEvent
local PlaceBid = Remotes:WaitForChild("PlaceBid") :: RemoteEvent
local PassCard = Remotes:WaitForChild("PassCard") :: RemoteEvent
local PlaceCard = Remotes:WaitForChild("PlaceCard") :: RemoteEvent
local RequestRematch = Remotes:WaitForChild("RequestRematch") :: RemoteEvent
local LeaveTable = Remotes:WaitForChild("LeaveTable") :: RemoteEvent
local PaidBuildRequest = Remotes:WaitForChild("PaidBuildRequest") :: RemoteEvent
local MatchUpdated = Remotes:WaitForChild("MatchUpdated") :: RemoteEvent
local PaidAuctionRequest = Remotes:WaitForChild("PaidAuctionRequest") :: RemoteEvent
local PaidMatchResult = Remotes:WaitForChild("PaidMatchResult") :: RemoteEvent
local TutorialAction = Remotes:WaitForChild("TutorialAction") :: RemoteEvent

type Match = {
	tableModel: Model,
	players: { Player },
	contestants: { Entry },
	mode: string,
	phase: string,
	votes: { [Player]: string }, -- universe id per player
	endsAt: number, -- workspace:GetServerTimeNow() when the vote ends
	auction: Auction.Auction?,
	placement: Placement.Placement?,
	botSeat: Seat?,
	rematchVotes: { [Player]: boolean },
	resultEndsAt: number, -- workspace:GetServerTimeNow() when the result screen closes
	opponentLeft: boolean, -- someone left during the result: no rematch possible
	rematched: boolean,
	ended: boolean,
	tutorial: any?,
	firstTutorial: boolean,
	analyticsIds: { [Player]: string }, -- "Match" funnel session, new for every player and match
	botLevel: number?, -- Play With AI: the bot level this match was played at
	universeName: string?,
}

local MatchService = {}

local matchesByTable: { [Model]: Match } = {}
local matchByPlayer: { [Player]: Match } = {}
local lastRequest: { [Player]: number } = {}
local rng = Random.new()

local function funnel(player: Player, step: number)
	Analytics.Onboarding(player, step) -- the tutorial's onboarding funnel
end

-- Completed matches this visit, per player (logged as SessionMatches when they leave).
local sessionMatches: { [Player]: { count: number, mode: string } } = {}

local function matchInfo(match: Match): Analytics.MatchFields
	return { mode = match.mode, botLevel = match.botLevel, universe = match.universeName }
end

-- One "Match" funnel step for every human player (or just `only`). Not for the tutorial.
local function matchStep(match: Match, step: number, only: Player?)
	if match.mode == "Tutorial" then
		return
	end
	for _, player in match.players do
		local id = match.analyticsIds[player]
		if id and (only == nil or only == player) then
			Analytics.MatchStep(player, id, step, matchInfo(match))
		end
	end
end

local function setSpectate(match: Match, phase: string, board: TableSpectate.Board?)
	local public = board or { phase = phase, mode = TableSpectate.Mode(match.mode) }
	local raw = HttpService:JSONEncode(public)
	match.tableModel:SetAttribute("Spectate", if #raw <= TableSpectate.MaxBytes then raw else nil)
end

local function sendToMatch(match: Match, state: { [string]: any })
	if state.phase == "UniverseVote" then
		setSpectate(match, "UniverseVote")
		match.tableModel:SetAttribute("PublicMatch", match.mode .. " · Universe voting")
	elseif state.phase == "UniverseResult" then
		setSpectate(match, "UniverseResult")
	end
	for _, player in match.players do
		if player.Parent then -- skip players who already left the game
			MatchUpdated:FireClient(player, state)
		end
	end
end

local function sendToPlayer(player: Player, state: { [string]: any })
	if player.Parent then
		MatchUpdated:FireClient(player, state)
	end
end

-- While in a match a player can't jump: jumping off the seat would cancel the match for
-- both players (and Roblox hides the phone jump button when jumping is off). They quit
-- with the Quit button instead. The original values are kept on the Humanoid.
local function setJumpLocked(player: Player, locked: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if locked then
		if humanoid:GetAttribute("SavedJumpHeight") == nil then
			humanoid:SetAttribute("SavedJumpHeight", humanoid.JumpHeight)
			humanoid:SetAttribute("SavedJumpPower", humanoid.JumpPower)
		end
		humanoid.JumpHeight = 0
		humanoid.JumpPower = 0
	else
		local height = humanoid:GetAttribute("SavedJumpHeight")
		local power = humanoid:GetAttribute("SavedJumpPower")
		if type(height) == "number" and type(power) == "number" then
			humanoid.JumpHeight = height
			humanoid.JumpPower = power
		end
		humanoid:SetAttribute("SavedJumpHeight", nil)
		humanoid:SetAttribute("SavedJumpPower", nil)
	end
end

local function finish(match: Match)
	match.ended = true
	if match.tutorial then
		match.tutorial.stopped = true
	end
	match.tableModel:SetAttribute("PublicMatch", nil)
	match.tableModel:SetAttribute("Spectate", nil)
	if match.auction then
		match.auction.stopped = true
	end
	if match.placement then
		match.placement.stopped = true
	end
	if matchesByTable[match.tableModel] == match then
		matchesByTable[match.tableModel] = nil
	end
	if match.botSeat then
		PracticeBot.Release(match.botSeat)
		match.botSeat = nil
	end
	for _, player in match.players do
		if matchByPlayer[player] == match then
			matchByPlayer[player] = nil
			setJumpLocked(player, false)
			player:SetAttribute("InCardMatch", false)
		end
	end
end

-- The seat the player sits on, if it belongs to this table.
local function getSeatAt(player: Player, tableModel: Model): Seat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat:IsA("Seat") and seat:IsDescendantOf(tableModel) then
		return seat
	end
	return nil
end

-- Stands a player up from a card table seat (TableService then sees the seat free up).
local function standUp(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local tableModel = seat and seat.Parent
	if not humanoid or not seat or not seat:IsA("Seat") or not tableModel then
		return
	end
	if not CollectionService:HasTag(tableModel, "GameTable") then
		return -- only card table seats
	end
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	humanoid.Sit = false
end

local function getRematchState(match: Match): { [string]: any }
	local voted = {}
	for _, player in match.players do
		if match.rematchVotes[player] then
			table.insert(voted, player.UserId)
		end
	end
	return {
		phase = "RematchUpdated",
		voted = voted,
		needed = #match.players,
		endsAt = match.resultEndsAt,
		opponentLeft = match.opponentLeft,
	}
end

-- The result screen is over: everyone not already in a new match goes back to the hub.
local function closeResult(match: Match)
	if match.rematched then
		return
	end
	finish(match)
	for _, player in match.players do
		-- Only players still at this table and not in a new match: someone who already
		-- left may be sitting at another table by now.
		if player.Parent and not matchByPlayer[player] and getSeatAt(player, match.tableModel) then
			sendToPlayer(player, { phase = "Closed" })
			standUp(player)
		end
	end
end

-- Rate limit shared by all match requests: true if the player must wait.
local function isTooSoon(player: Player, cooldown: number): boolean
	local now = os.clock()
	if now - (lastRequest[player] or 0) < cooldown then
		return true
	end
	lastRequest[player] = now
	return false
end

local function getPlayerVotes(match: Match): { { [string]: any } }
	local playerVotes = {}
	for _, player in match.players do
		table.insert(playerVotes, {
			userId = player.UserId,
			name = player.DisplayName,
			vote = match.votes[player],
		})
	end
	return playerVotes
end

local function getVoteOptions(match: Match): { Universes.Universe }
	local options = {}
	for _, universe in Universes.List do
		if universe.cardCount >= #match.contestants * Config.CardsPerPlayer then
			table.insert(options, universe)
		end
	end
	return options
end

local function getVoteState(match: Match): { [string]: any }
	return {
		phase = "UniverseVote",
		tableName = match.tableModel.Name,
		options = getVoteOptions(match),
		defaultUniverseId = Universes.MultiverseId,
		endsAt = match.endsAt,
		players = getPlayerVotes(match),
	}
end

-- Most votes wins; a tie is broken at random; no votes at all gives Multiverse.
local function pickUniverse(match: Match): (string, boolean)
	local counts: { [string]: number } = {}
	for _, universeId in match.votes do
		counts[universeId] = (counts[universeId] or 0) + 1
	end

	local best = 0
	local leaders: { string } = {}
	for universeId, count in counts do
		if count > best then
			best = count
			leaders = { universeId }
		elseif count == best then
			table.insert(leaders, universeId)
		end
	end

	if #leaders == 0 then
		return Universes.MultiverseId, false
	end
	return leaders[rng:NextInteger(1, #leaders)], #leaders > 1
end

-- Everything after the vote: show the result, then run the auction.
local function runMatch(match: Match, universe: Universes.Universe?, auctionStartsAt: number)
	task.wait(math.max(0, auctionStartsAt - workspace:GetServerTimeNow()))
	if match.ended then
		return
	end

	-- The whole universe, shuffled, is the auction deck.
	local pool = Universes.GetCards(universe)
	if #pool < #match.contestants * Config.CardsPerPlayer then
		MatchService.CancelMatch(match.tableModel, "this universe has too few characters")
		return
	end
	local deck = Cards.DrawRandom(pool, if #match.contestants > 2 then math.min(#pool, 26) else #pool, rng)
	local auctionSpectateOpen = true
	local lastPublish = -math.huge
	local publishQueued = false
	local pendingBoard: TableSpectate.Auction? = nil
	local pendingLine: string? = nil
	local spectatorMode = TableSpectate.Mode(match.mode)
	local function publishAuction()
		publishQueued = false
		if not auctionSpectateOpen or match.ended or not pendingLine then
			return
		end
		lastPublish = os.clock()
		setSpectate(match, "Auction", pendingBoard)
		match.tableModel:SetAttribute("PublicMatch", pendingLine)
		pendingBoard, pendingLine = nil, nil
	end

	local function sendAuctionState(state: { [string]: any })
		state.universeId = if universe then universe.id else Universes.MultiverseId
		state.universeName = if universe then universe.name else "Multiverse"
		if state.phase == "Auction" or state.phase == "AuctionSold" then
			local sold = state.phase == "AuctionSold"
			local at = workspace:GetServerTimeNow()
			local bid = if sold then state.price else state.highestBid
			local seats = {}
			for index, seat in state.players do
				seats[index] = { userId = seat.userId, name = seat.name, budget = seat.budget, won = seat.cardCount }
			end
			if match.botSeat then
				if sold and state.winnerUserId == 0 then
					PracticeBot.SetFace(match.botSeat, "happy")
				elseif not sold then
					PracticeBot.SetFace(match.botSeat, "focused")
				end
			end
			pendingBoard = TableSpectate.Auction(spectatorMode, {
				lot = state.cardIndex,
				lots = state.cardCount,
				card = state.card,
				bid = bid,
				leader = if sold
					then nil
					else if state.highestBidderUserId == 0 then "BOT" else state.highestBidderName,
				endsAt = if sold then at + Config.AuctionSoldSeconds else state.endsAt,
				seats = seats,
				sale = if sold then { at = at, buyerId = state.winnerUserId, automatic = state.automatic } else nil,
			})
			pendingLine = string.format("%s  ·  Lot %d  ·  $%dM", match.mode, state.cardIndex, bid)
			if not publishQueued then
				local remaining = Config.SpectatorAuctionPublishInterval - (os.clock() - lastPublish)
				if remaining <= 0 then
					publishAuction()
				else
					publishQueued = true
					task.delay(remaining, publishAuction)
				end
			end
		elseif state.phase == "AuctionDone" then
			PracticeBot.SetFace(match.botSeat, "focused")
			auctionSpectateOpen = false
			pendingBoard, pendingLine = nil, nil
			local sides = {}
			for index, seat in state.players do
				sides[index] = { userId = seat.userId, name = seat.name, slots = {} }
			end
			match.tableModel:SetAttribute("PublicMatch", match.mode .. " · Building fighters")
			setSpectate(match, "Build", TableSpectate.Build(spectatorMode, 1, false, sides))
		end
		sendToMatch(match, state)
	end
	local auction = Auction.new(match.contestants, deck, sendAuctionState)
	match.phase = "Auction"
	matchStep(match, 2)
	PracticeBot.SetFace(match.botSeat, "focused")
	match.auction = auction
	print(`[MatchService] {match.tableModel.Name}: auction started, deck of {#deck} cards`)

	-- The bot knows the universe's characters, not the order of the deck.
	local brain: BotBrain.Brain? = nil
	if match.mode == "Practice" then
		local level = Config.BotLevel(Progression.GetBotWins(match.players[1]) or 0)
		brain = BotBrain.new(pool, level)
	end
	if not Auction.Run(auction, brain) or match.ended then
		return
	end

	local summary = Auction.GetSummary(auction)
	for _, entry in summary do
		print(`[MatchService] {match.tableModel.Name}: {entry.name} has {#entry.cards} cards, ${entry.budget}M left`)
	end
	sendAuctionState({
		phase = "AuctionDone",
		players = summary,
		mode = match.mode,
		buildStartsAt = workspace:GetServerTimeNow() + Config.AuctionSummarySeconds,
	})

	task.wait(Config.AuctionSummarySeconds)
	if match.ended then
		return
	end
	local rollPool = {}
	for i, card in Cards.DrawRandom(pool, 24, Random.new()) do
		rollPool[i] = Cards.ToPublic(card)
	end
	local publicBuild: TableSpectate.Build? = nil
	local placement = Placement.new(
		match.contestants,
		auction.won,
		rng,
		brain,
		match.mode,
		rollPool,
		function(player, state)
			sendToPlayer(player, state)
		end,
		function(state)
			local mode = TableSpectate.Mode(match.mode)
			publicBuild = TableSpectate.Build(mode, state.round, state.phase == "PlacementRolling", state.sides)
			setSpectate(match, "Build", publicBuild)
		end
	)
	match.phase = "Placement"
	matchStep(match, 3)
	match.tableModel:SetAttribute("PublicMatch", match.mode .. " · Building fighters")
	match.placement = placement
	print(`[MatchService] {match.tableModel.Name}: placement started`)
	if not Placement.Run(placement) or match.ended then
		return
	end

	task.wait(Config.PlacementResultSeconds)
	if match.ended then
		return
	end

	match.phase = "Battle"
	matchStep(match, 4)
	PracticeBot.SetFace(match.botSeat, "neutral")
	match.tableModel:SetAttribute("PublicMatch", match.mode .. " · Showdown")
	local presentation = {}
	local fightAt = workspace:GetServerTimeNow() + Config.BattleIntroSeconds
	local build = publicBuild
	local firstClashAt = fightAt + Config.BattleOpeningSeconds
	setSpectate(
		match,
		"Fight",
		if build
			then {
				phase = "Fight",
				mode = build.mode,
				sides = build.sides,
				fightAt = fightAt,
				endsAt = firstClashAt + Config.CardsPerPlayer * Config.BattleClashSeconds,
			}
			else nil
	)
	for _, player in match.players do
		local facing: { Entry }
		if match.mode == "Party" then
			local best: Entry? = nil
			local bestTotal = -1
			for _, other in match.contestants do
				if other ~= player then
					local total = Battle.Total(placement, other)
					if total > bestTotal then
						best, bestTotal = other, total
					end
				end
			end
			facing = { player, best :: Entry }
		else
			facing = { match.contestants[1], match.contestants[2] }
		end
		local clashes, result = Battle.Resolve(placement, facing)
		local fighters = {}
		local mySide = 1
		for side, fighter in facing do
			local cards = {}
			for _, clash in clashes do
				cards[clash.categoryId] = clash.entries[side].card
			end
			if fighter == player then
				mySide = side
			end
			fighters[side] = { userId = fighter.UserId, name = fighter.DisplayName, cards = cards }
		end
		presentation[player] = { clashes = clashes, result = result, mySide = mySide }
		sendToPlayer(player, { phase = "BattleIntro", fighters = fighters, fightAt = fightAt })
	end
	task.wait(math.max(0, firstClashAt - workspace:GetServerTimeNow()))
	for index = 1, Config.CardsPerPlayer do
		if match.ended then
			return
		end
		for player, view in presentation do
			sendToPlayer(player, { phase = "BattleClash", index = index, clash = view.clashes[index] })
		end
		task.wait(Config.BattleClashSeconds)
	end
	if match.ended then
		return
	end

	match.phase = "Result"
	match.tableModel:SetAttribute("PublicMatch", match.mode .. " · Results")
	match.resultEndsAt = workspace:GetServerTimeNow() + Config.BattleEliminationSeconds + Config.RematchSeconds
	local tableResult = presentation[match.players[1]].result
	if match.botSeat and tableResult.winner then
		PracticeBot.SetFace(match.botSeat, if tableResult.winner == 2 then "victory" else "sad")
	end
	setSpectate(
		match,
		"Result",
		if build
			then {
				phase = "Result",
				mode = build.mode,
				sides = build.sides,
				winner = if tableResult.winner then build.sides[tableResult.winner].name else nil,
				winnerSide = tableResult.winner,
				endsAt = match.resultEndsAt,
			}
			else nil
	)
	for player, view in presentation do
		local won = if view.result.winner then view.result.winner == view.mySide else nil
		local collected = {}
		for _, card in auction.won[player] do
			table.insert(collected, card.id)
		end
		local revealed: { Progression.RevealedCard } = {}
		for _, clash in view.clashes do
			local entry = clash.entries[view.mySide]
			table.insert(revealed, { id = entry.card.id, category = clash.categoryId, value = entry.value })
		end
		Progression.RecordMatch(player, won, collected, match.mode, true, revealed)
		sendToPlayer(player, { phase = "BattleResult", result = view.result, rematch = getRematchState(match) })
		-- Analytics: the same average as the result screen, then the funnel's last step for
		-- whoever is still at the table.
		local average = view.result.totals[view.mySide] / Config.CardsPerPlayer
		Analytics.MatchResult(
			player,
			average,
			matchInfo(match),
			if won == true then "Win" elseif won == false then "Loss" else "Tie"
		)
		if getSeatAt(player, match.tableModel) then
			matchStep(match, 5, player)
			local visit = sessionMatches[player] or { count = 0, mode = match.mode }
			visit.count += 1
			visit.mode = match.mode
			sessionMatches[player] = visit
		end
	end
	task.delay(math.max(0, match.resultEndsAt - workspace:GetServerTimeNow()), closeResult, match)
end

local function runTutorial(match: Match)
	local player = match.players[1]
	while not match.ended do
		local session = TutorialMatch.new(player, match.contestants[2], function(state)
			match.phase = if state.phase == "Auction" or state.phase == "AuctionSold"
				then "Auction"
				elseif string.sub(state.phase, 1, 9) == "Placement" then "Placement"
				elseif state.phase == "BattleIntro" or state.phase == "BattleClash" then "Battle"
				else state.phase
			sendToPlayer(player, state)
		end, function()
			return not match.ended and matchByPlayer[player] == match and getSeatAt(player, match.tableModel) ~= nil
		end, function(step)
			if match.firstTutorial then
				funnel(player, step)
			end
		end, function()
			if match.firstTutorial and Progression.CompleteTutorial(player) then
				funnel(player, 7)
			end
		end, match.firstTutorial)
		match.tutorial = session
		local won = TutorialMatch.Run(session)
		if match.ended or won == nil then
			return
		end
		if won then
			finish(match)
			sendToPlayer(player, { phase = "Closed" })
			standUp(player)
			if match.firstTutorial then
				funnel(player, 8)
			end
			Progression.TutorialLobbyNotice(player)
			return
		end
	end
end

local function endVote(match: Match)
	if match.ended or match.phase ~= "UniverseVote" then
		return
	end
	match.phase = "UniverseResult"

	local universeId, wasTie = pickUniverse(match)
	local universe = Universes.Get(universeId)
	local universeName = if universe then universe.name else universeId
	match.universeName = universeName
	local auctionStartsAt = workspace:GetServerTimeNow() + Config.UniverseRevealSeconds
	print(`[MatchService] {match.tableModel.Name}: universe is {universeName}{if wasTie then " (tie)" else ""}`)

	sendToMatch(match, {
		phase = "UniverseResult",
		options = getVoteOptions(match),
		universeId = universeId,
		universeName = universeName,
		auctionStartsAt = auctionStartsAt,
		wasTie = wasTie,
		noVotes = next(match.votes) == nil,
		players = getPlayerVotes(match),
	})

	task.spawn(runMatch, match, universe, auctionStartsAt)
end

function MatchService.StartMatch(tableModel: Model, players: { Player }, mode: string?, replay: boolean?)
	mode = mode or "Duel"
	if mode ~= "Duel" and mode ~= "Party" and mode ~= "Practice" and mode ~= "Tutorial" then
		return
	end
	local count = if mode == "Party" then 4 elseif mode == "Practice" or mode == "Tutorial" then 1 else 2
	if #players ~= count or matchesByTable[tableModel] then
		return
	end
	for _, player in players do
		if matchByPlayer[player] or player:GetAttribute("InTower") then
			return
		end
	end

	local contestants: { Entry } = {}
	for _, player in players do
		table.insert(contestants, player)
	end
	if count == 1 then
		table.insert(contestants, Contestant.NewBot("Practice Bot", 0))
	end
	local match: Match = {
		tableModel = tableModel,
		players = table.clone(players),
		contestants = contestants,
		mode = mode,
		phase = "UniverseVote",
		votes = {},
		endsAt = workspace:GetServerTimeNow() + Config.UniverseVoteSeconds,
		auction = nil,
		placement = nil,
		rematchVotes = {},
		resultEndsAt = 0,
		opponentLeft = false,
		rematched = false,
		ended = false,
		tutorial = nil,
		firstTutorial = mode == "Tutorial" and replay ~= true and Progression.GetTutorial(players[1]) == "new",
		analyticsIds = {},
		botLevel = if mode == "Practice" then Config.BotLevel(Progression.GetBotWins(players[1]) or 0) else nil,
		universeName = nil,
	}
	matchesByTable[tableModel] = match
	for _, player in players do
		matchByPlayer[player] = match
		setJumpLocked(player, true)
		player:SetAttribute("InCardMatch", true)
	end
	if mode == "Practice" or mode == "Tutorial" then
		local seat = PracticeBot.Reserve(tableModel)
		if seat then
			match.botSeat = seat
			PracticeBot.SetFace(seat, "neutral")
			task.spawn(PracticeBot.Spawn, seat, function()
				return matchesByTable[tableModel] == match and not match.ended
			end)
		end
	end

	if mode == "Tutorial" then
		match.phase = "UniverseResult"
		match.tableModel:SetAttribute("PublicMatch", "Tutorial · First match")
		if match.firstTutorial then
			funnel(players[1], 2)
		end
		task.spawn(runTutorial, match)
		return
	end
	for _, player in players do
		match.analyticsIds[player] = HttpService:GenerateGUID(false)
	end
	matchStep(match, 1)
	print(`[MatchService] {tableModel.Name}: match started, universe vote open`)
	sendToMatch(match, getVoteState(match))
	task.delay(Config.UniverseVoteSeconds, endVote, match)
end

function MatchService.CancelMatch(tableModel: Model, reason: string, departed: Player?)
	local match = matchesByTable[tableModel]
	if not match or match.ended then
		return
	end
	finish(match)

	if match.phase == "Result" then
		-- The battle is over, so nothing is cancelled: whoever stayed keeps the result
		-- screen (without Rematch) until they leave or the timer closes it.
		match.opponentLeft = true
		print(`[MatchService] {tableModel.Name}: a player left the result screen`)
		for _, player in match.players do
			if player ~= departed and getSeatAt(player, tableModel) then
				sendToPlayer(player, getRematchState(match))
			else
				sendToPlayer(player, { phase = "Closed" })
			end
		end
		return
	end

	local stayed, left = {}, {}
	for _, player in match.players do
		table.insert(if player ~= departed and getSeatAt(player, tableModel) then stayed else left, player)
	end

	if match.mode == "Duel" and #left > 0 and #stayed > 0 then
		-- Someone quit (Quit button, or left the game) mid-match: whoever stayed wins.
		-- They keep a winner screen until they leave or Config.RematchSeconds runs out.
		local names = {}
		for _, player in left do
			table.insert(names, player.DisplayName)
			sendToPlayer(player, { phase = "Closed" })
		end
		local quitter = table.concat(names, ", ")
		print(`[MatchService] {tableModel.Name}: {quitter} quit; win by forfeit`)
		local rewardEarned = match.phase == "Battle" or match.phase == "Placement"
		match.phase = "Result"
		match.opponentLeft = true
		for _, player in stayed do
			if rewardEarned then
				local collected = {}
				if match.auction then
					for _, card in match.auction.won[player] do
						table.insert(collected, card.id)
					end
				end
				Progression.RecordMatch(player, true, collected, match.mode, false)
			end
			Analytics.MatchResult(player, 0, matchInfo(match), "ForfeitWin")
			sendToPlayer(player, {
				phase = "ForfeitWin",
				opponentName = quitter,
				endsAt = workspace:GetServerTimeNow() + Config.RematchSeconds,
			})
		end
		task.delay(Config.RematchSeconds, closeResult, match)
		return
	end

	print(`[MatchService] {tableModel.Name}: match cancelled ({reason})`)
	for _, player in match.players do
		if player ~= departed and getSeatAt(player, tableModel) then
			sendToPlayer(player, { phase = "Cancelled", reason = reason })
		else
			sendToPlayer(player, { phase = "Closed" })
		end
	end
end

local function onCastVote(player: Player, universeId: unknown)
	if isTooSoon(player, Config.VoteCooldown) then
		return
	end
	if type(universeId) ~= "string" or not Universes.Get(universeId) then
		return
	end
	local match = matchByPlayer[player]
	if not match or match.ended or match.phase ~= "UniverseVote" then
		return
	end
	local universe = Universes.Get(universeId)
	if
		not universe
		or universe.cardCount < #match.contestants * Config.CardsPerPlayer
		or workspace:GetServerTimeNow() > match.endsAt
	then
		return
	end

	match.votes[player] = universeId
	sendToMatch(match, getVoteState(match))

	-- Everyone has voted: no need to wait for the timer.
	for _, other in match.players do
		if not match.votes[other] then
			return
		end
	end
	endVote(match)
end

local function getAuction(player: Player): Auction.Auction?
	local match = matchByPlayer[player]
	if not match or match.ended or match.phase ~= "Auction" then
		return nil
	end
	return match.auction
end

local paidRequestedAt: { [Player]: number } = {}
local function onPaidAuctionRequest(player: Player, request: unknown)
	local tutorial = matchByPlayer[player]
	if tutorial and tutorial.mode == "Tutorial" then
		return
	end
	if type(request) ~= "table" then
		return
	end
	local kind = request.kind
	if kind ~= "swap" and kind ~= "steal" then
		return
	end
	local function reject(message: string)
		PaidMatchResult:FireClient(player, kind, "Rejected", message)
	end
	local now = os.clock()
	if now - (paidRequestedAt[player] or -math.huge) < Config.PaidMatchRequestCooldown then
		reject("Wait a moment before trying again.")
		return
	end
	paidRequestedAt[player] = now
	local give, get, rivalId = request.give, request.get, request.rival
	if
		(kind == "swap" and (type(give) ~= "string" or #give == 0 or #give > 100))
		or type(get) ~= "string"
		or #get == 0
		or #get > 100
		or type(rivalId) ~= "number"
		or rivalId % 1 ~= 0
		or rivalId == player.UserId
	then
		reject("That selection is unavailable.")
		return
	end
	local auction = getAuction(player)
	local opponent: Entry? = nil
	if auction then
		for _, contestant in auction.players do
			if contestant.UserId == rivalId then
				opponent = contestant
				break
			end
		end
	end
	if not auction or not opponent then
		reject("That opponent is no longer available.")
		return
	end
	local rival = opponent
	local lot = auction.index
	local function valid(): boolean
		local otherPlayer = Contestant.AsPlayer(rival)
		return player.Parent == Players
			and getAuction(player) == auction
			and (not otherPlayer or (otherPlayer.Parent == Players and getAuction(otherPlayer) == auction))
			and auction.index == lot
			and (
				if kind == "swap"
					then Auction.CanSwap(auction, player, rival, give, get)
					else Auction.CanSteal(auction, player, rival, get)
			)
	end
	if not valid() then
		reject(
			if kind == "steal" and Auction.StealTooLate(auction)
				then "Too late to steal this round."
				else "That selection is no longer available."
		)
		return
	end
	Checkout.PromptPaidMatchAction(player, kind, valid, function()
		local givenName, receivedName = give, get
		if kind == "swap" then
			for _, card in auction.won[player] do
				if card.id == give then
					givenName = card.name
				end
			end
		end
		for _, card in auction.won[rival] do
			if card.id == get then
				receivedName = card.name
			end
		end
		local applied = if kind == "swap"
			then Auction.SwapCards(auction, player, rival, give, get)
			else Auction.Steal(auction, player, rival, get)
		if not applied then
			return false
		end
		local recipient = Contestant.AsPlayer(rival)
		if recipient then
			Checkout.Notify(
				recipient,
				if kind == "swap"
					then string.format("%s swapped %s for %s!", player.DisplayName, givenName, receivedName)
					else string.format("%s stole %s!", player.DisplayName, receivedName)
			)
		end
		return true
	end)
end

local function onPlaceBid(player: Player, increment: unknown)
	if isTooSoon(player, Config.BidCooldown) then
		return
	end
	local auction = getAuction(player)
	local match = matchByPlayer[player]
	if match and match.mode == "Tutorial" and match.tutorial then
		TutorialMatch.Bid(match.tutorial, increment)
		return
	end
	if auction then
		Auction.Bid(auction, player, increment)
	end
end

local function onPassCard(player: Player)
	if isTooSoon(player, Config.BidCooldown) then
		return
	end
	local auction = getAuction(player)
	local match = matchByPlayer[player]
	if match and match.mode == "Tutorial" and match.tutorial then
		TutorialMatch.Pass(match.tutorial)
		return
	end
	if auction then
		Auction.Pass(auction, player)
	end
end

local function getPlacement(player: Player): Placement.Placement?
	local match = matchByPlayer[player]
	if not match or match.ended or match.phase ~= "Placement" then
		return nil
	end
	return match.placement
end

local function onPlaceCard(player: Player, cardId: unknown, categoryId: unknown)
	if isTooSoon(player, Config.PlaceCooldown) then
		return
	end
	local placement = getPlacement(player)
	local match = matchByPlayer[player]
	if match and match.mode == "Tutorial" and match.tutorial then
		TutorialMatch.Place(match.tutorial, cardId, categoryId)
		return
	end
	if placement then
		Placement.Place(placement, player, cardId, categoryId)
	end
end

local function onRequestRematch(player: Player)
	if isTooSoon(player, Config.ResultCooldown) then
		return
	end
	local match = matchByPlayer[player]
	if not match or match.ended or match.phase ~= "Result" or match.rematchVotes[player] then
		return
	end
	if workspace:GetServerTimeNow() > match.resultEndsAt then
		return
	end

	match.rematchVotes[player] = true
	matchStep(match, 6, player)
	for _, other in match.players do
		if not match.rematchVotes[other] then
			sendToMatch(match, getRematchState(match))
			return
		end
	end

	-- Everyone wants a rematch: start a new match at the same table.
	print(`[MatchService] {match.tableModel.Name}: rematch`)
	match.rematched = true
	finish(match)
	MatchService.StartMatch(match.tableModel, match.players, match.mode)
end

-- The Quit button (during a match) and the Leave button (result screen). Standing up
-- frees the seat; TableService then cancels the match, or ends the result screen.
local function onLeaveTable(player: Player)
	if isTooSoon(player, Config.ResultCooldown) then
		return
	end
	sendToPlayer(player, { phase = "Closed" })
	standUp(player)
end

function MatchService.IsActive(tableModel: Model): boolean
	return matchesByTable[tableModel] ~= nil
end

local function onBuildRequest(player: Player, kind: unknown, rivalId: unknown)
	local tutorial = matchByPlayer[player]
	if tutorial and tutorial.mode == "Tutorial" then
		return
	end
	if kind ~= "revealAll" and kind ~= "shuffle" then
		return
	end
	local now = os.clock()
	if now - (paidRequestedAt[player] or -math.huge) < Config.PaidMatchRequestCooldown then
		PaidMatchResult:FireClient(player, kind, "Rejected", "Wait a moment before trying again.")
		return
	end
	paidRequestedAt[player] = now
	local placement = getPlacement(player)
	if not placement then
		PaidMatchResult:FireClient(player, kind, "Rejected", "The build is no longer available.")
		return
	end
	local rival = if kind == "shuffle" then Placement.GetRival(placement, player) else nil
	if kind == "shuffle" and (not rival or rival.UserId ~= rivalId) then
		PaidMatchResult:FireClient(player, kind, "Rejected", "The displayed rival has changed.")
		return
	end
	local round = placement.round
	local function valid(): boolean
		local opponent = if rival then Contestant.AsPlayer(rival) else nil
		return player.Parent == Players
			and getPlacement(player) == placement
			and (not opponent or getPlacement(opponent) == placement)
			and (kind == "revealAll" or placement.round == round)
			and Placement.CanUse(placement, player, kind, rival)
	end
	if not valid() then
		PaidMatchResult:FireClient(player, kind, "Rejected", "This build action is unavailable.")
		return
	end
	local function apply(): boolean
		if not Placement.Use(placement, player, kind, rival) then
			return false
		end
		local victim = if rival then Contestant.AsPlayer(rival) else nil
		if victim then
			Checkout.Notify(victim, player.DisplayName .. " shuffled your build!")
		end
		return true
	end
	-- Spends a saved free retry of this action if there is one, else opens the Robux prompt.
	Checkout.PromptPaidMatchAction(player, kind, valid, apply)
end

function MatchService.Init() end

function MatchService.Start()
	task.defer(PracticeBot.Preload)
	CastUniverseVote.OnServerEvent:Connect(onCastVote)
	PlaceBid.OnServerEvent:Connect(onPlaceBid)
	PaidBuildRequest.OnServerEvent:Connect(onBuildRequest)
	PaidAuctionRequest.OnServerEvent:Connect(onPaidAuctionRequest)
	PassCard.OnServerEvent:Connect(onPassCard)
	PlaceCard.OnServerEvent:Connect(onPlaceCard)
	RequestRematch.OnServerEvent:Connect(onRequestRematch)
	LeaveTable.OnServerEvent:Connect(onLeaveTable)
	TutorialAction.OnServerEvent:Connect(function(player: Player, action: unknown)
		if action ~= "Next" and action ~= "Skip" then
			return
		end
		if isTooSoon(player, 0.1) then
			return
		end
		local match = matchByPlayer[player]
		if action == "Skip" then
			if match and match.mode == "Tutorial" then
				local step = if match.tutorial then match.tutorial.step else 0
				if match.firstTutorial then
					Progression.SkipTutorial(player)
					Analytics.TutorialSkipped(player, step)
				end
				finish(match)
				sendToPlayer(player, { phase = "Closed" })
				standUp(player)
			elseif Progression.GetTutorial(player) == "new" then
				Progression.SkipTutorial(player)
				Analytics.TutorialSkipped(player, 0)
				sendToPlayer(player, { phase = "Closed" })
			end
		elseif match and match.mode == "Tutorial" and match.tutorial then
			TutorialMatch.Next(match.tutorial)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local visit = sessionMatches[player]
		if visit then
			Analytics.SessionMatches(player, visit.count, visit.mode)
		end
		sessionMatches[player] = nil
		lastRequest[player] = nil
		paidRequestedAt[player] = nil
	end)
end

return MatchService
