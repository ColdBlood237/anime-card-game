--!strict
-- Game-wide tuning values, readable from both server and client.
-- Put numbers here instead of hard-coding them in scripts.

local Config = {
	-- Lobby
	LobbyOfferRotateSeconds = 4, -- how long each featured offer stays in the right rail's bottom slot
	FeedbackPromptRetrySeconds = 1, -- ignore repeated activation just after a native prompt finishes
	-- Rewards popup (FREE tile / Daily Rewards pill)
	GroupId = 0, -- Roblox group for the GROUP tab reward; 0 = "Coming soon"
	RewardProductsEnabled = false, -- show the Robux Skip Day / Claim All / Skip All buttons

	-- Card tables (TableService)
	TablePromptActionText = "Sit & Play",
	TablePromptDistance = 8, -- studs from the seat at which the prompt appears
	TablePromptCooldown = 0.5, -- seconds a player must wait between two prompt uses

	-- Match: universe vote (MatchService)
	UniverseVoteSeconds = 15, -- time players have to vote
	MatchMessageSeconds = 4, -- how long the vote result or a "cancelled" message stays on screen
	VoteCooldown = 0.25, -- seconds a player must wait between two votes
	VoteStationScale = 1.4, -- size of the lobby Challenger Vote station (1 = as authored)

	-- Cards
	CardTierMinTotals = { S = 285, A = 258, B = 233 }, -- stat total needed per tier; below B is C

	-- Auction (all money in millions of dollars: 250 = $250M)
	CardsPerPlayer = 5, -- every player ends the auction with exactly this many cards
	AuctionFillPrice = 1, -- price for an automatic assignment
	StartingBudget = 250, -- each player's budget at the start of a match
	BidIncrements = { 1, 5, 10, 25, 50 }, -- the raises a player can bid
	AuctionBidSeconds = 10, -- bidding time per card
	AuctionBidExtraSeconds = 1, -- added to the timer on every bid
	AuctionSoldSeconds = 2.5, -- pause on "Sold!" before the next card
	AuctionSummarySeconds = 6, -- how long the end-of-auction summary shows before placement
	BidCooldown = 0.2, -- seconds a player must wait between two bids or passes

	-- Placement
	PlacementSeconds = 15, -- time to assign each revealed card
	PlacementRevealSeconds = 0.65, -- pause on the assigned cards before the next reveal
	PlacementResultSeconds = 2, -- how long the final lineup stays on screen
	PlaceCooldown = 0.15, -- seconds a player must wait between two placement requests

	-- Battle Tower
	TowerFloors = 100,
	TowerFirstBossRank = 12,
	TowerRoundSeconds = 20,
	TowerReadySeconds = 3,
	TowerGoSeconds = 0.35,
	TowerRollRevealSeconds = 0.5,
	TowerAssignPauseSeconds = 0.45,
	TowerRerolls = 3,
	TowerBaseReward = 100,
	TowerRewardStep = 10,
	TowerActionCooldown = 0.18,
	TowerPortalDistance = 10,

	-- Battle
	BattleIntroSeconds = 2.5, -- showdown screen before the first clash
	BattleClashSeconds = 2.4, -- time per clash
	BattleEliminationSeconds = 1.6, -- loser drops out before the winner screen
	GradeMinAverages = { S = 85, A = 75, B = 65 }, -- average needed per build grade; below B is C

	-- Result screen
	RematchSeconds = 30, -- time to press Rematch; after it, players are stood up
	ResultCooldown = 0.5, -- seconds a player must wait between two Rematch / Leave presses
}

function Config.TowerReward(floor: number): number
	return Config.TowerBaseReward + (floor - 1) * Config.TowerRewardStep
end

function Config.BuildGrade(average: number): string
	local mins = Config.GradeMinAverages
	if average >= mins.S then
		return "S"
	elseif average >= mins.A then
		return "A"
	elseif average >= mins.B then
		return "B"
	end
	return "C"
end

return table.freeze(Config)
