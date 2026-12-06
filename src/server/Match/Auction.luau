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
local function canStillBid(auction: Auction, player: Player): boolean
	return not auction.passed[player]
		and player ~= auction.highestBidder
		and auction.budgets[player] >= auction.highestBid + MIN_INCREMENT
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
	if not isPlayer(auction, player) or auction.passed[player] or player == auction.highestBidder then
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

-- Runs the whole auction; yields until every card is sold or skipped.
-- Returns false if the auction was stopped (match cancelled).
function Auction.Run(auction: Auction): boolean
	for index, card in auction.cards do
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
		if winner then
			auction.budgets[winner] -= auction.highestBid
			table.insert(auction.won[winner], card)
		end
		auction.send({
			phase = "AuctionSold",
			cardIndex = index,
			cardCount = #auction.cards,
			card = Cards.ToPublic(card),
			price = auction.highestBid,
			winnerUserId = if winner then winner.UserId else nil,
			winnerName = if winner then winner.DisplayName else nil,
			players = getPlayerStates(auction),
		})

		task.wait(Config.AuctionSoldSeconds)
		if auction.stopped then
			return false
		end
	end
	return true
end

-- The end-of-auction summary: each player's budget left and the cards they won.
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
		})
	end
	return summary
end

return Auction
