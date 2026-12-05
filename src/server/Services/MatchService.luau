--!strict
-- Runs a match at a card table once it is full (TableService starts it).
-- For now only phase 0 is built, the universe vote (see game.md): players vote, the
-- server picks the universe, draws the match's cards at random and shows them (tier
-- only, no stats). The auction and later phases will continue from endVote.
--
-- Clients receive the match state through MatchUpdated and send votes through
-- CastUniverseVote. The server decides everything; votes are validated.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Data = script.Parent.Parent.Data
local Cards = require(Data.Cards)
local Universes = require(Data.Universes)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CastUniverseVote = Remotes:WaitForChild("CastUniverseVote") :: RemoteEvent
local MatchUpdated = Remotes:WaitForChild("MatchUpdated") :: RemoteEvent

type Match = {
	tableModel: Model,
	players: { Player },
	phase: string, -- "UniverseVote" for now
	votes: { [Player]: string }, -- universe id per player
	endsAt: number, -- workspace:GetServerTimeNow() when the vote ends
	ended: boolean,
}

local MatchService = {}

local matchesByTable: { [Model]: Match } = {}
local matchByPlayer: { [Player]: Match } = {}
local lastVote: { [Player]: number } = {}
local rng = Random.new()

local function sendToMatch(match: Match, state: { [string]: any })
	for _, player in match.players do
		if player.Parent then -- skip players who already left the game
			MatchUpdated:FireClient(player, state)
		end
	end
end

local function finish(match: Match)
	match.ended = true
	if matchesByTable[match.tableModel] == match then
		matchesByTable[match.tableModel] = nil
	end
	for _, player in match.players do
		if matchByPlayer[player] == match then
			matchByPlayer[player] = nil
		end
	end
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

local function endVote(match: Match)
	if match.ended or match.phase ~= "UniverseVote" then
		return
	end

	local universeId, wasTie = pickUniverse(match)
	local universe = Universes.Get(universeId)
	local universeName = if universe then universe.name else universeId
	print(`[MatchService] {match.tableModel.Name}: universe is {universeName}{if wasTie then " (tie)" else ""}`)

	-- Draw the match's cards. Clients only get the public info: stats stay hidden.
	local pool = Cards.GetUniverseCards(if universe then universe.anime else nil)
	local drawn = Cards.DrawRandom(pool, Config.AuctionCardCount, rng)
	local publicCards = {}
	for _, card in drawn do
		table.insert(publicCards, Cards.ToPublic(card))
	end

	sendToMatch(match, {
		phase = "UniverseResult",
		universeId = universeId,
		universeName = universeName,
		wasTie = wasTie,
		noVotes = next(match.votes) == nil,
		players = getPlayerVotes(match),
		cards = publicCards,
	})

	-- The auction is not built yet, so the match ends here for now.
	finish(match)
end

function MatchService.StartMatch(tableModel: Model, players: { Player })
	if matchesByTable[tableModel] then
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
	local now = os.clock()
	if now - (lastVote[player] or 0) < Config.VoteCooldown then
		return
	end
	lastVote[player] = now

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

function MatchService.Init() end

function MatchService.Start()
	CastUniverseVote.OnServerEvent:Connect(onCastVote)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastVote[player] = nil
	end)
end

return MatchService
