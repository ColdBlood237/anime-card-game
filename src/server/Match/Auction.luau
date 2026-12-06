--!strict
-- Phase 1, the auction (see game.md). The chosen universe's cards are shuffled into a
-- deck and offered one at a time until every player has Config.CardsPerPlayer cards.
--
-- On each card, players raise the highest bid by one of Config.BidIncrements or pass.
-- Each card has Config.AuctionBidSeconds; every bid adds Config.AuctionBidExtraSeconds.
-- The card is sold when the timer runs out, or as soon as every other player is out
-- (passed, can't afford a raise, or already has all their cards). The winner pays their
-- bid. A card nobody bids on is discarded for good.
--
-- The rest is dealt at random, for free, when only one player still needs cards, or when
-- the deck has only just enough cards left to complete everyone's hand.
--
-- All money is in millions of dollars. The server decides everything here; Bid and Pass
-- are requests from clients and are validated.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Cards = require(script.Parent.Parent.Data.Cards)

type SendFn = (state: { [string]: any }) -> ()

export type Auction = {
	players: { Player },
	deck: { Cards.Card }, -- cards not offered yet, in random order
	budgets: { [Player]: number },
	won: { [Player]: { Cards.Card } },
	dealt: { [Player]: number }, -- how many of a player's cards were dealt, not bought
	cardNumber: number, -- how many cards have been offered so far
	card: Cards.Card?, -- the card on offer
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

local function cardsNeeded(auction: Auction, player: Player): number
	return math.max(0, Config.CardsPerPlayer - #auction.won[player])
end

-- A player who has passed, can't afford the smallest raise, or already has all their
-- cards is out for this card.
local function canStillBid(auction: Auction, player: Player): boolean
	return not auction.passed[player]
		and player ~= auction.highestBidder
		and cardsNeeded(auction, player) > 0
		and auction.budgets[player] >= auction.highestBid + MIN_INCREMENT
end

-- True when nobody but the highest bidder can still bid: no need to wait for the timer.
local function isDecided(auction: Auction): boolean
	for _, player in auction.players do
		if canStillBid(auction, player) then
			return false
		end
	end
	return true
end

-- What happens next: "offer" another card, "deal" the rest at random, or "done".
local function getNextStep(auction: Auction): string
	local playersMissingCards = 0
	local totalNeeded = 0
	for _, player in auction.players do
		local needed = cardsNeeded(auction, player)
		if needed > 0 then
			playersMissingCards += 1
			totalNeeded += needed
		end
	end
	if totalNeeded == 0 then
		return "done"
	elseif playersMissingCards == 1 or #auction.deck <= totalNeeded then
		return "deal"
	end
	return "offer"
end

local function getPlayerStates(auction: Auction): { { [string]: any } }
	local states = {}
	for _, player in auction.players do
		table.insert(states, {
			userId = player.UserId,
			name = player.DisplayName,
			budget = auction.budgets[player],
			passed = auction.passed[player] == true,
			cardCount = #auction.won[player],
		})
	end
	return states
end

local function sendCardState(auction: Auction)
	local card = auction.card :: Cards.Card
	local bidder = auction.highestBidder
	auction.send({
		phase = "Auction",
		cardNumber = auction.cardNumber,
		deckLeft = #auction.deck,
		card = Cards.ToPublic(card),
		highestBid = auction.highestBid,
		highestBidderUserId = if bidder then bidder.UserId else nil,
		highestBidderName = if bidder then bidder.DisplayName else nil,
		endsAt = auction.endsAt,
		players = getPlayerStates(auction),
	})
end

-- Gives every player who is missing cards the cards they need, from the top of the
-- (already shuffled) deck, for free.
local function dealRemaining(auction: Auction)
	for _, player in auction.players do
		for _ = 1, cardsNeeded(auction, player) do
			local card = table.remove(auction.deck, 1)
			if not card then
				warn("[Auction] the deck ran out before every player had their cards")
				return
			end
			table.insert(auction.won[player], card)
			auction.dealt[player] += 1
		end
	end
end

function Auction.Bid(auction: Auction, player: Player, increment: unknown)
	if not auction.open or auction.stopped or now() >= auction.endsAt then
		return
	end
	if type(increment) ~= "number" or not table.find(Config.BidIncrements, increment) then
		return
	end
	if not isPlayer(auction, player) or auction.passed[player] or player == auction.highestBidder then
		return
	end
	if cardsNeeded(auction, player) == 0 then
		return
	end
	local newBid = auction.highestBid + increment
	if auction.budgets[player] < newBid then
		return
	end

	auction.highestBid = newBid
	auction.highestBidder = player
	auction.endsAt += Config.AuctionBidExtraSeconds
	sendCardState(auction)
end

function Auction.Pass(auction: Auction, player: Player)
	if not auction.open or auction.stopped then
		return
	end
	if not isPlayer(auction, player) or auction.passed[player] or player == auction.highestBidder then
		return
	end
	auction.passed[player] = true
	sendCardState(auction)
end

-- `deck` is the universe's cards in random order.
function Auction.new(players: { Player }, deck: { Cards.Card }, send: SendFn): Auction
	local budgets = {}
	local won = {}
	local dealt = {}
	for _, player in players do
		budgets[player] = Config.StartingBudget
		won[player] = {}
		dealt[player] = 0
	end
	return {
		players = table.clone(players),
		deck = table.clone(deck),
		budgets = budgets,
		won = won,
		dealt = dealt,
		cardNumber = 0,
		card = nil,
		highestBid = 0,
		highestBidder = nil,
		passed = {},
		endsAt = 0,
		open = false,
		stopped = false,
		send = send,
	}
end

-- Runs the whole auction; yields until every player has their cards.
-- Returns false if the auction was stopped (match cancelled).
function Auction.Run(auction: Auction): boolean
	while getNextStep(auction) == "offer" do
		local card = table.remove(auction.deck, 1) :: Cards.Card
		auction.cardNumber += 1
		auction.card = card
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
		if winner then
			auction.budgets[winner] -= auction.highestBid
			table.insert(auction.won[winner], card)
		end
		auction.send({
			phase = "AuctionSold",
			cardNumber = auction.cardNumber,
			card = Cards.ToPublic(card),
			price = auction.highestBid,
			winnerUserId = if winner then winner.UserId else nil,
			winnerName = if winner then winner.DisplayName else nil,
			players = getPlayerStates(auction),
			continues = getNextStep(auction) == "offer",
		})

		task.wait(Config.AuctionSoldSeconds)
		if auction.stopped then
			return false
		end
	end

	if getNextStep(auction) == "deal" then
		dealRemaining(auction)
	end
	return true
end

-- The end-of-auction summary: each player's budget left, the cards they own, and how
-- many of those were dealt for free.
function Auction.GetSummary(auction: Auction): { { [string]: any } }
	local summary = {}
	for _, player in auction.players do
		local cards = {}
		for _, card in auction.won[player] do
			table.insert(cards, Cards.ToPublic(card))
		end
		table.insert(summary, {
			userId = player.UserId,
			name = player.DisplayName,
			budget = auction.budgets[player],
			cards = cards,
			dealtCount = auction.dealt[player],
		})
	end
	return summary
end

return Auction
