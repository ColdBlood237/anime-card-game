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

type SendFn = (state: { [string]: any }) -> ()

export type Auction = {
	players: { Player },
	cards: { Cards.Card },
	budgets: { [Player]: number },
	won: { [Player]: { Cards.Card } },
	index: number, -- current card
	highestBid: number,
	highestBidder: Player?,
	passed: { [Player]: boolean },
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

local function isPlayer(auction: Auction, player: Player): boolean
	return table.find(auction.players, player) ~= nil
end

-- A player who has passed, or can't afford the smallest raise, is out for this card.
local function slotsLeft(auction: Auction, player: Player): number
	return Config.CardsPerPlayer - #auction.won[player]
end

local function maxBid(auction: Auction, player: Player): number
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

local function canStillBid(auction: Auction, player: Player): boolean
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
			cards = getPublicCards(auction.won[player]),
		})
	end
	return states
end

local function sendCardState(auction: Auction)
	local bidder = auction.highestBidder
	auction.send({
		phase = "Auction",
		cardIndex = auction.index,
		cardCount = #auction.cards,
		card = Cards.ToPublic(auction.cards[auction.index]),
		highestBid = auction.highestBid,
		highestBidderUserId = if bidder then bidder.UserId else nil,
		highestBidderName = if bidder then bidder.DisplayName else nil,
		endsAt = auction.endsAt,
		players = getPlayerStates(auction),
	})
end

function Auction.Bid(auction: Auction, player: Player, increment: unknown)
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
	auction.endsAt += Config.AuctionBidExtraSeconds
	sendCardState(auction)
end

function Auction.Pass(auction: Auction, player: Player)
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

function Auction.new(players: { Player }, cards: { Cards.Card }, send: SendFn): Auction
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
		highestBid = 0,
		highestBidder = nil,
		passed = {},
		endsAt = 0,
		open = false,
		stopped = false,
		send = send,
	}
end

-- Award once, then broadcast the ownership change to both players.
local function closeLot(auction: Auction, card: Cards.Card, buyer: Player?, price: number, automatic: boolean)
	if buyer then
		auction.budgets[buyer] -= price
		table.insert(auction.won[buyer], card)
	end
	auction.send({
		phase = "AuctionSold",
		cardIndex = auction.index,
		cardCount = #auction.cards,
		card = Cards.ToPublic(card),
		price = price,
		winnerUserId = if buyer then buyer.UserId else nil,
		winnerName = if buyer then buyer.DisplayName else nil,
		automatic = automatic,
		complete = complete(auction),
		players = getPlayerStates(auction),
	})
	task.wait(Config.AuctionSoldSeconds)
end

-- Returns false when the match is cancelled. Open bidding ends when both teams are full
-- or the pool has been offered once. Unsold cards then fill any remaining slots.
function Auction.Run(auction: Auction): boolean
	local unsold: { Cards.Card } = {}
	for index, card in auction.cards do
		if auction.stopped then
			return false
		end
		if complete(auction) then
			return true
		end
		auction.index = index
		auction.highestBid = 0
		auction.highestBidder = nil
		auction.passed = {}
		auction.endsAt = now() + Config.AuctionBidSeconds
		auction.open = true
		sendCardState(auction)

		while not auction.stopped and now() < auction.endsAt and not isDecided(auction) do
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
