--!strict
-- Game-wide tuning values, readable from both server and client.
-- Put numbers here instead of hard-coding them in scripts.

local Config = {
	StartingCoins = 0,

	-- Card tables (TableService)
	TablePromptActionText = "Sit & Play",
	TablePromptDistance = 8, -- studs from the seat at which the prompt appears
	TablePromptCooldown = 0.5, -- seconds a player must wait between two prompt uses

	-- Match: universe vote (MatchService)
	UniverseVoteSeconds = 15, -- time players have to vote
	MatchMessageSeconds = 4, -- how long the vote result or a "cancelled" message stays on screen
	VoteCooldown = 0.25, -- seconds a player must wait between two votes

	-- Cards
	CardTierMinTotals = { S = 285, A = 258, B = 233 }, -- stat total needed per tier; below B is C

	-- Auction (all money in millions of dollars: 250 = $250M)
	-- TEMPORARY: cards drawn per match. The real number is an open question in game.md.
	AuctionCardCount = 6,
	StartingBudget = 250, -- each player's budget at the start of a match
	BidIncrements = { 1, 2, 5, 10, 25, 100 }, -- the raises a player can bid
	AuctionBidSeconds = 10, -- bidding time per card
	AuctionBidExtraSeconds = 1, -- added to the timer on every bid
	AuctionSoldSeconds = 2.5, -- pause on "Sold!" before the next card
	AuctionSummarySeconds = 10, -- how long the end-of-auction summary stays on screen
	BidCooldown = 0.2, -- seconds a player must wait between two bids or passes
}

return table.freeze(Config)
