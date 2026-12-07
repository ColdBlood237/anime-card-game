--!strict
-- Runs a match at a card table once it is full (TableService starts it).
-- Built so far (see game.md):
--   0. Universe vote: players vote, the server picks the universe.
--   1. Auction: the universe's cards are shuffled and auctioned one at a time until every
--      player has Config.CardsPerPlayer cards (Match/Auction.luau). Players see each
--      card's tier, not its stats.
--   2. Placement: each player puts their cards into the five categories, one per
--      category (Match/Placement.luau). Unplaced cards go into empty ones at random.
--   3. Battle: the assigned stats resolve five animated clashes.
--
-- Clients receive the match state through MatchUpdated and send requests through
-- CastUniverseVote, PlaceBid, PassCard, and PlaceCard. The server
-- decides everything; every request is validated and rate-limited.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Data = script.Parent.Parent.Data
local Cards = require(Data.Cards)
local Universes = require(Data.Universes)
local Auction = require(script.Parent.Parent.Match.Auction)
local Placement = require(script.Parent.Parent.Match.Placement)
local Battle = require(script.Parent.Parent.Match.Battle)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CastUniverseVote = Remotes:WaitForChild("CastUniverseVote") :: RemoteEvent
local PlaceBid = Remotes:WaitForChild("PlaceBid") :: RemoteEvent
local PassCard = Remotes:WaitForChild("PassCard") :: RemoteEvent
local PlaceCard = Remotes:WaitForChild("PlaceCard") :: RemoteEvent
local MatchUpdated = Remotes:WaitForChild("MatchUpdated") :: RemoteEvent

type Match = {
	tableModel: Model,
	players: { Player },
	phase: string,
	votes: { [Player]: string }, -- universe id per player
	endsAt: number, -- workspace:GetServerTimeNow() when the vote ends
	auction: Auction.Auction?,
	placement: Placement.Placement?,
	ended: boolean,
}

local MatchService = {}

local matchesByTable: { [Model]: Match } = {}
local matchByPlayer: { [Player]: Match } = {}
local lastRequest: { [Player]: number } = {}
local rng = Random.new()

local function sendToMatch(match: Match, state: { [string]: any })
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

local function finish(match: Match)
	match.ended = true
	if match.auction then
		match.auction.stopped = true
	end
	if match.placement then
		match.placement.stopped = true
	end
	if matchesByTable[match.tableModel] == match then
		matchesByTable[match.tableModel] = nil
	end
	for _, player in match.players do
		if matchByPlayer[player] == match then
			matchByPlayer[player] = nil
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

local function getVoteState(match: Match): { [string]: any }
	local options = {}
	for _, universe in Universes.List do
		table.insert(options, { id = universe.id, name = universe.name, cardCount = universe.cardCount })
	end
	return {
		phase = "UniverseVote",
		tableName = match.tableModel.Name,
		options = options,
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
local function runMatch(match: Match, universe: Universes.Universe?)
	task.wait(Config.MatchMessageSeconds)
	if match.ended then
		return
	end

	-- The whole universe, shuffled, is the auction deck.
	local pool = Cards.GetUniverseCards(if universe then universe.anime else nil)
	if #pool < #match.players * Config.CardsPerPlayer then
		MatchService.CancelMatch(match.tableModel, "this universe has too few characters")
		return
	end
	local deck = Cards.DrawRandom(pool, #pool, rng)
	local auction = Auction.new(match.players, deck, function(state)
		sendToMatch(match, state)
	end)
	match.phase = "Auction"
	match.auction = auction
	print(`[MatchService] {match.tableModel.Name}: auction started, deck of {#deck} cards`)

	if not Auction.Run(auction) or match.ended then
		return
	end

	local summary = Auction.GetSummary(auction)
	for _, entry in summary do
		print(`[MatchService] {match.tableModel.Name}: {entry.name} has {#entry.cards} cards, ${entry.budget}M left`)
	end
	sendToMatch(match, { phase = "AuctionDone", players = summary })

	task.wait(Config.AuctionSummarySeconds)
	if match.ended then
		return
	end
	local placement = Placement.new(match.players, auction.won, rng, sendToPlayer)
	match.phase = "Placement"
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
	local clashes, result = Battle.Resolve(placement)
	local fighters = {}
	for side, player in match.players do
		local cards = {}
		for _, clash in clashes do
			cards[clash.categoryId] = clash.entries[side].card
		end
		fighters[side] = { userId = player.UserId, name = player.DisplayName, cards = cards }
	end

	sendToMatch(match, { phase = "BattleIntro", fighters = fighters })
	task.wait(Config.BattleIntroSeconds)
	for index, clash in clashes do
		if match.ended then
			return
		end
		sendToMatch(match, { phase = "BattleClash", index = index, clash = clash })
		task.wait(Config.BattleClashSeconds)
	end
	if match.ended then
		return
	end
	sendToMatch(match, { phase = "BattleResult", result = result })
	finish(match)
end

local function endVote(match: Match)
	if match.ended or match.phase ~= "UniverseVote" then
		return
	end
	match.phase = "UniverseResult"

	local universeId, wasTie = pickUniverse(match)
	local universe = Universes.Get(universeId)
	local universeName = if universe then universe.name else universeId
	print(`[MatchService] {match.tableModel.Name}: universe is {universeName}{if wasTie then " (tie)" else ""}`)

	sendToMatch(match, {
		phase = "UniverseResult",
		universeId = universeId,
		universeName = universeName,
		wasTie = wasTie,
		noVotes = next(match.votes) == nil,
		players = getPlayerVotes(match),
	})

	task.spawn(runMatch, match, universe)
end

function MatchService.StartMatch(tableModel: Model, players: { Player })
	if #players ~= 2 or matchesByTable[tableModel] then
		return
	end
	for _, player in players do
		if matchByPlayer[player] then
			return
		end
	end

	local match: Match = {
		tableModel = tableModel,
		players = table.clone(players),
		phase = "UniverseVote",
		votes = {},
		endsAt = workspace:GetServerTimeNow() + Config.UniverseVoteSeconds,
		auction = nil,
		placement = nil,
		ended = false,
	}
	matchesByTable[tableModel] = match
	for _, player in players do
		matchByPlayer[player] = match
	end

	print(`[MatchService] {tableModel.Name}: match started, universe vote open`)
	sendToMatch(match, getVoteState(match))
	task.delay(Config.UniverseVoteSeconds, endVote, match)
end

function MatchService.CancelMatch(tableModel: Model, reason: string)
	local match = matchesByTable[tableModel]
	if not match or match.ended then
		return
	end
	finish(match)
	print(`[MatchService] {tableModel.Name}: match cancelled ({reason})`)
	sendToMatch(match, { phase = "Cancelled", reason = reason })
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
	if workspace:GetServerTimeNow() > match.endsAt then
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

local function onPlaceBid(player: Player, increment: unknown)
	if isTooSoon(player, Config.BidCooldown) then
		return
	end
	local auction = getAuction(player)
	if auction then
		Auction.Bid(auction, player, increment)
	end
end

local function onPassCard(player: Player)
	if isTooSoon(player, Config.BidCooldown) then
		return
	end
	local auction = getAuction(player)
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
	if placement then
		Placement.Place(placement, player, cardId, categoryId)
	end
end

function MatchService.Init() end

function MatchService.Start()
	CastUniverseVote.OnServerEvent:Connect(onCastVote)
	PlaceBid.OnServerEvent:Connect(onPlaceBid)
	PassCard.OnServerEvent:Connect(onPassCard)
	PlaceCard.OnServerEvent:Connect(onPlaceCard)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequest[player] = nil
	end)
end

return MatchService
