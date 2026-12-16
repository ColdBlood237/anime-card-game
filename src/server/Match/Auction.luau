--!strict
-- Phase 1, the auction (see game.md). Cards are offered one at a time. Players raise the
-- highest bid by one of Config.BidIncrements or pass. Each card has
-- Config.AuctionBidSeconds; every bid adds Config.AuctionBidExtraSeconds. The card is
-- sold when the timer runs out, or as soon as every other player has passed (or can't
-- afford a raise). The winner pays their bid from their budget.
--
-- All money is in millions of dollars. The server decides everything here; Bid and Pass
-- are requests from clients and are validated.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Cards = require(script.Parent.Parent.Data.Cards)

local BotBrain = require(script.Parent.BotBrain)
local Contestant = require(script.Parent.Contestant)
type Entry = Contestant.Contestant

type SendFn = (state: { [string]: any }) -> ()

export type Auction = {
	players: { Entry },
	cards: { Cards.Card },
	budgets: { [Entry]: number },
	won: { [Entry]: { Cards.Card } },
	index: number, -- current position in the deck, used to identify an open offer
	lot: number, -- displayed lot, advances only when a player receives a card
	highestBid: number,
	highestBidder: Entry?,
	used: { [Entry]: { [string]: boolean } },
	passed: { [Entry]: boolean },
	teamChanges: number, -- SWAPs and STEALs so far: the bot reprices the card after one
	endsAt: number, -- workspace:GetServerTimeNow() when bidding on the current card ends
	open: boolean, -- bidding on the current card is open
	stopped: boolean, -- the match was cancelled
	send: SendFn,
}

local Auction = {}

local MIN_INCREMENT = math.min(table.unpack(Config.BidIncrements))

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isPlayer(auction: Auction, player: Entry): boolean
	return table.find(auction.players, player) ~= nil
end

-- A player who has passed, or can't afford the smallest raise, is out for this card.
local function slotsLeft(auction: Auction, player: Entry): number
	return Config.CardsPerPlayer - #auction.won[player]
end

local function maxBid(auction: Auction, player: Entry): number
	local slots = slotsLeft(auction, player)
	if slots <= 0 then
		return 0
	end
	return auction.budgets[player] - (slots - 1) * Config.AuctionFillPrice
end

local function complete(auction: Auction): boolean
	for _, player in auction.players do
		if slotsLeft(auction, player) > 0 then
			return false
		end
	end
	return true
end

local function soleRemainingPlayer(auction: Auction): Entry?
	local remaining: Entry? = nil
	for _, player in auction.players do
		if slotsLeft(auction, player) > 0 then
			if remaining then
				return nil
			end
			remaining = player
		end
	end
	return remaining
end

local function canStillBid(auction: Auction, player: Entry): boolean
	return not auction.passed[player]
		and player ~= auction.highestBidder
		and maxBid(auction, player) >= auction.highestBid + MIN_INCREMENT
end

-- True when nobody but the highest bidder can still bid: no need to wait for the timer.
local function isDecided(auction: Auction): boolean
	for _, player in auction.players do
		if player ~= auction.highestBidder and canStillBid(auction, player) then
			return false
		end
	end
	return true
end

local function getPublicCards(cards: { Cards.Card }): { Cards.PublicCard }
	local public = table.create(#cards)
	for index, card in cards do
		public[index] = Cards.ToPublic(card)
	end
	return public
end

local function getPlayerStates(auction: Auction): { { [string]: any } }
	local states = {}
	for _, player in auction.players do
		table.insert(states, {
			userId = player.UserId,
			name = player.DisplayName,
			budget = auction.budgets[player],
			maxBid = maxBid(auction, player),
			passed = auction.passed[player] == true,
			cardCount = #auction.won[player],
			used = auction.used[player],
			cards = getPublicCards(auction.won[player]),
		})
	end
	return states
end

function Auction.StealTooLate(auction: Auction): boolean
	local needed = 0
	for _, player in auction.players do
		needed += slotsLeft(auction, player)
	end
	-- The open lot still counts, and the transfer preserves the total number of vacancies.
	return #auction.cards - auction.index + 1 < needed
end

local function sendCardState(auction: Auction, paidAction: { [string]: any }?)
	local bidder = auction.highestBidder
	auction.send({
		phase = "Auction",
		cardIndex = auction.lot,
		cardCount = #auction.players * Config.CardsPerPlayer,
		card = Cards.ToPublic(auction.cards[auction.index]),
		highestBid = auction.highestBid,
		highestBidderUserId = if bidder then bidder.UserId else nil,
		highestBidderName = if bidder then bidder.DisplayName else nil,
		endsAt = auction.endsAt,
		players = getPlayerStates(auction),
		stealTooLate = Auction.StealTooLate(auction),
		paidAction = paidAction,
	})
end

function Auction.Bid(auction: Auction, player: Entry, increment: unknown)
	if not auction.open or auction.stopped or now() >= auction.endsAt then
		return
	end
	if type(increment) ~= "number" or not table.find(Config.BidIncrements, increment) then
		return
	end
	if
		not isPlayer(auction, player)
		or slotsLeft(auction, player) <= 0
		or auction.passed[player]
		or player == auction.highestBidder
	then
		return
	end
	local newBid = auction.highestBid + increment
	if maxBid(auction, player) < newBid then
		return
	end

	auction.highestBid = newBid
	auction.highestBidder = player
	-- A bid adds time, but never leaves more than a fresh card's full countdown.
	auction.endsAt = math.min(auction.endsAt + Config.AuctionBidExtraSeconds, now() + Config.AuctionBidSeconds)
	sendCardState(auction)
end

function Auction.Pass(auction: Auction, player: Entry)
	if not auction.open or auction.stopped or now() >= auction.endsAt then
		return
	end
	if
		not isPlayer(auction, player)
		or slotsLeft(auction, player) <= 0
		or auction.passed[player]
		or player == auction.highestBidder
	then
		return
	end
	auction.passed[player] = true
	sendCardState(auction)
end

local function findCard(team: { Cards.Card }, id: string): number?
	for index, card in team do
		if card.id == id then
			return index
		end
	end
	return nil
end

local function swapSlots(auction: Auction, player: Entry, rival: Entry, give: string, get: string): (number?, number?)
	if
		not auction.open
		or auction.stopped
		or now() >= auction.endsAt
		or player == rival
		or give == get
		or not isPlayer(auction, player)
		or not isPlayer(auction, rival)
		or (auction.used[player] and auction.used[player].Swap)
	then
		return nil, nil
	end
	return findCard(auction.won[player], give), findCard(auction.won[rival], get)
end

function Auction.CanSwap(auction: Auction, player: Entry, rival: Entry, give: string, get: string): boolean
	local from, to = swapSlots(auction, player, rival, give, get)
	return from ~= nil and to ~= nil
end

function Auction.SwapCards(auction: Auction, player: Entry, rival: Entry, give: string, get: string): boolean
	local from, to = swapSlots(auction, player, rival, give, get)
	if not from or not to then
		return false
	end
	local yours, theirs = auction.won[player], auction.won[rival]
	local given, received = yours[from], theirs[to]
	yours[from], theirs[to] = received, given
	auction.teamChanges += 1
	local used = auction.used[player] or {}
	used.Swap = true
	auction.used[player] = used
	sendCardState(auction, {
		kind = "swap",
		buyer = player.UserId,
		rival = rival.UserId,
		buyerName = player.DisplayName,
		give = Cards.ToPublic(given),
		get = Cards.ToPublic(received),
	})
	return true
end

local function stealSlot(auction: Auction, player: Entry, rival: Entry, get: string): number?
	if
		not auction.open
		or auction.stopped
		or now() >= auction.endsAt
		or player == rival
		or not isPlayer(auction, player)
		or not isPlayer(auction, rival)
		or slotsLeft(auction, player) <= 0
		or (auction.used[player] and auction.used[player].Steal)
		or Auction.StealTooLate(auction)
	then
		return nil
	end
	return findCard(auction.won[rival], get)
end

function Auction.CanSteal(auction: Auction, player: Entry, rival: Entry, get: string): boolean
	return stealSlot(auction, player, rival, get) ~= nil
end

function Auction.Steal(auction: Auction, player: Entry, rival: Entry, get: string): boolean
	local slot = stealSlot(auction, player, rival, get)
	if not slot then
		return false
	end
	local card = auction.won[rival][slot]
	table.remove(auction.won[rival], slot)
	table.insert(auction.won[player], card)
	auction.teamChanges += 1
	local used = auction.used[player] or {}
	used.Steal = true
	auction.used[player] = used
	if auction.highestBidder == player and slotsLeft(auction, player) == 0 then
		auction.highestBidder, auction.highestBid = nil, 0
	end
	sendCardState(auction, {
		kind = "steal",
		buyer = player.UserId,
		rival = rival.UserId,
		get = Cards.ToPublic(card),
	})
	return true
end

function Auction.new(players: { Entry }, cards: { Cards.Card }, send: SendFn): Auction
	local budgets = {}
	local won = {}
	for _, player in players do
		budgets[player] = Config.StartingBudget
		won[player] = {}
	end
	return {
		players = table.clone(players),
		cards = cards,
		budgets = budgets,
		won = won,
		index = 0,
		lot = 1,
		highestBid = 0,
		highestBidder = nil,
		passed = {},
		used = {},
		teamChanges = 0,
		endsAt = 0,
		open = false,
		stopped = false,
		send = send,
	}
end

-- Award once, then broadcast the ownership change to both players.
local function closeLot(auction: Auction, card: Cards.Card, buyer: Entry?, price: number, automatic: boolean)
	if buyer then
		local budget = math.max(0, auction.budgets[buyer])
		price = math.clamp(price, 0, budget)
		auction.budgets[buyer] = budget - price
		table.insert(auction.won[buyer], card)
	end
	auction.send({
		phase = "AuctionSold",
		cardIndex = auction.lot,
		cardCount = #auction.players * Config.CardsPerPlayer,
		card = Cards.ToPublic(card),
		price = price,
		winnerUserId = if buyer then buyer.UserId else nil,
		winnerName = if buyer then buyer.DisplayName else nil,
		automatic = automatic,
		complete = complete(auction),
		players = getPlayerStates(auction),
	})
	if buyer then
		auction.lot += 1
	end
	task.wait(Config.AuctionSoldSeconds)
end

local function team(auction: Auction, player: Entry): BotBrain.Team
	return {
		won = auction.won[player],
		slots = slotsLeft(auction, player),
		budget = auction.budgets[player],
		maxBid = maxBid(auction, player),
	}
end

-- The brain sees the card on offer and both teams, never the deck.
local function botLimit(auction: Auction, brain: BotBrain.Brain, bot: Entry, card: Cards.Card): number
	local rivals = {}
	for _, player in auction.players do
		if player ~= bot then
			table.insert(rivals, team(auction, player))
		end
	end
	return BotBrain.Limit(brain, card, team(auction, bot), rivals)
end

-- With only one team left to fill, award the next cards in deck order. If the deck runs
-- out first, use set-aside cards so every team still reaches its full size.
-- `brain` plays for the Practice Bot.
function Auction.Run(auction: Auction, brain: BotBrain.Brain?): boolean
	local unsold: { Cards.Card } = {}
	for index, card in auction.cards do
		if auction.stopped then
			return false
		end
		if complete(auction) then
			return true
		end
		auction.index = index
		local remaining = soleRemainingPlayer(auction)
		if remaining then
			closeLot(auction, card, remaining, Config.AuctionFillPrice, true)
			continue
		end

		auction.highestBid = 0
		auction.highestBidder = nil
		auction.passed = {}
		auction.endsAt = now() + Config.AuctionBidSeconds
		auction.open = true
		sendCardState(auction)

		local botNext = now() + 1
		local limit, pricedAt = 0, -1
		while not auction.stopped and now() < auction.endsAt and not isDecided(auction) do
			if brain and now() >= botNext then
				botNext = now() + 1.2
				for _, player in auction.players do
					if not Contestant.AsPlayer(player) and canStillBid(auction, player) then
						if pricedAt ~= auction.teamChanges then
							limit, pricedAt = botLimit(auction, brain, player, card), auction.teamChanges
						end
						local raise = BotBrain.Raise(auction.highestBid, limit)
						if raise then
							Auction.Bid(auction, player, raise)
						else
							Auction.Pass(auction, player)
						end
					end
				end
			end
			task.wait(0.1)
		end
		auction.open = false
		if auction.stopped then
			return false
		end

		local winner = auction.highestBidder
		if not winner then
			table.insert(unsold, card)
		end
		closeLot(auction, card, winner, auction.highestBid, false)
	end

	local cursor = Random.new():NextInteger(1, #auction.players)
	for _, card in unsold do
		if auction.stopped then
			return false
		end
		if complete(auction) then
			return true
		end
		while slotsLeft(auction, auction.players[cursor]) <= 0 do
			cursor = cursor % #auction.players + 1
		end
		closeLot(auction, card, auction.players[cursor], Config.AuctionFillPrice, true)
		cursor = cursor % #auction.players + 1
	end
	return not auction.stopped and complete(auction)
end

-- The end-of-auction summary: each player's budget left and the cards they won.
function Auction.GetSummary(auction: Auction): { { [string]: any } }
	local summary = {}
	for _, player in auction.players do
		table.insert(summary, {
			userId = player.UserId,
			name = player.DisplayName,
			budget = auction.budgets[player],
			cards = getPublicCards(auction.won[player]),
		})
	end
	return summary
end

return Auction
