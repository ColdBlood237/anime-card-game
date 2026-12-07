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
--   4. Result: the result stays on screen for Config.RematchSeconds. If every player
--      presses Rematch, a new match starts at the same table; Leave (or the timer
--      running out) stands the player up so they return to the hub.
--
-- Clients receive the match state through MatchUpdated and send requests through
-- CastUniverseVote, PlaceBid, PassCard, PlaceCard, RequestRematch and LeaveTable. The
-- server decides everything; every request is validated and rate-limited.

local CollectionService = game:GetService("CollectionService")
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
local RequestRematch = Remotes:WaitForChild("RequestRematch") :: RemoteEvent
local LeaveTable = Remotes:WaitForChild("LeaveTable") :: RemoteEvent
local MatchUpdated = Remotes:WaitForChild("MatchUpdated") :: RemoteEvent

type Match = {
	tableModel: Model,
	players: { Player },
	phase: string,
	votes: { [Player]: string }, -- universe id per player
	endsAt: number, -- workspace:GetServerTimeNow() when the vote ends
	auction: Auction.Auction?,
	placement: Placement.Placement?,
	rematchVotes: { [Player]: boolean },
	resultEndsAt: number, -- workspace:GetServerTimeNow() when the result screen closes
	opponentLeft: boolean, -- someone left during the result: no rematch possible
	rematched: boolean,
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
			setJumpLocked(player, false)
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

	match.phase = "Result"
	match.resultEndsAt = workspace:GetServerTimeNow() + Config.RematchSeconds
	print(`[MatchService] {match.tableModel.Name}: battle over, winner side {result.winner or "none (draw)"}`)
	sendToMatch(match, { phase = "BattleResult", result = result, rematch = getRematchState(match) })
	task.delay(Config.RematchSeconds, closeResult, match)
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
		rematchVotes = {},
		resultEndsAt = 0,
		opponentLeft = false,
		rematched = false,
		ended = false,
	}
	matchesByTable[tableModel] = match
	for _, player in players do
		matchByPlayer[player] = match
		setJumpLocked(player, true)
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

	if match.phase == "Result" then
		-- The battle is over, so nothing is cancelled: whoever stayed keeps the result
		-- screen (without Rematch) until they leave or the timer closes it.
		match.opponentLeft = true
		print(`[MatchService] {tableModel.Name}: a player left the result screen`)
		for _, player in match.players do
			if getSeatAt(player, tableModel) then
				sendToPlayer(player, getRematchState(match))
			else
				sendToPlayer(player, { phase = "Closed" })
			end
		end
		return
	end

	local stayed, left = {}, {}
	for _, player in match.players do
		table.insert(if getSeatAt(player, tableModel) then stayed else left, player)
	end

	if #left > 0 and #stayed > 0 then
		-- Someone quit (Quit button, or left the game) mid-match: whoever stayed wins.
		-- They keep a winner screen until they leave or Config.RematchSeconds runs out.
		local names = {}
		for _, player in left do
			table.insert(names, player.DisplayName)
			sendToPlayer(player, { phase = "Closed" })
		end
		local quitter = table.concat(names, ", ")
		print(`[MatchService] {tableModel.Name}: {quitter} quit; win by forfeit`)
		match.phase = "Result"
		match.opponentLeft = true
		for _, player in stayed do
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
		if getSeatAt(player, tableModel) then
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
	MatchService.StartMatch(match.tableModel, match.players)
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

function MatchService.Init() end

function MatchService.Start()
	CastUniverseVote.OnServerEvent:Connect(onCastVote)
	PlaceBid.OnServerEvent:Connect(onPlaceBid)
	PassCard.OnServerEvent:Connect(onPassCard)
	PlaceCard.OnServerEvent:Connect(onPlaceCard)
	RequestRematch.OnServerEvent:Connect(onRequestRematch)
	LeaveTable.OnServerEvent:Connect(onLeaveTable)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequest[player] = nil
	end)
end

return MatchService
