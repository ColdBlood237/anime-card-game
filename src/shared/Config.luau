--!strict
-- Game-wide tuning values, readable from both server and client.
-- Put numbers here instead of hard-coding them in scripts.

local Config = {
	GameTitle = "BID & BUILD THE STRONGEST!", -- shown on the loading screen
	StudioOwnerCash = 1000000, -- the owner's cash in Studio playtests (in-memory profile only)
	-- Lobby
	LobbyOfferRotateSeconds = 4, -- how long each featured offer stays in the right rail's bottom slot
	FeedbackPromptRetrySeconds = 1, -- ignore repeated activation just after a native prompt finishes
	ChallengerVotingEnabled = false,
	-- Rewards popup (FREE tile / Daily Rewards pill)
	GroupId = 0, -- Roblox group for the GROUP tab reward; 0 = "Coming soon"
	RewardProductsEnabled = true, -- show the Robux Skip Day / Claim All / Skip All buttons

	-- Card tables (TableService)
	TablePromptActionText = "Sit & Play",
	TablePromptDistance = 8, -- studs from the seat at which the prompt appears
	TablePromptCooldown = 0.5, -- seconds a player must wait between two prompt uses
	PracticeBotIdleRange = 70, -- studs from the viewing camera
	PracticeBotIdlePeriod = 3.2,
	PracticeBotHeadBob = 0.045, -- studs
	PracticeBotHeadTilt = 0.025, -- radians
	PracticeBotAntennaPulse = 0.09, -- fraction of normal size

	-- Match: universe vote (MatchService)
	UniverseVoteSeconds = 15, -- time players have to vote
	UniverseRevealSeconds = 3, -- how long the winning universe is revealed before the auction
	MatchMessageSeconds = 4, -- how long a "cancelled" message stays on screen
	VoteCooldown = 0.25, -- seconds a player must wait between two votes
	VoteStationScale = 1.4, -- size of the lobby Challenger Vote station (1 = as authored)

	-- Cards
	CardRarityMinTotals = { legendary = 340, epic = 260, rare = 200 }, -- lower totals are Common

	-- Auction (all money in millions of dollars: 250 = $250M)
	CardsPerPlayer = 5, -- every player ends the auction with exactly this many cards
	AuctionFillPrice = 1, -- price for an automatic assignment
	StartingBudget = 250, -- each player's budget at the start of a match
	BidIncrements = { 1, 5, 10, 25, 50 }, -- the raises a player can bid
	AuctionBidSeconds = 10, -- bidding time per card
	AuctionBidExtraSeconds = 3, -- added to the timer on every bid, up to AuctionBidSeconds left
	AuctionSoldSeconds = 2.5, -- pause on "Sold!" before the next card
	AuctionSummarySeconds = 6, -- how long the end-of-auction summary shows before placement
	SpectatorAuctionPublishInterval = 0.2,
	BidCooldown = 0.2, -- seconds a player must wait between two bids or passes
	PaidMatchRequestCooldown = 1, -- seconds between paid match requests

	-- Practice Bot (Match/BotBrain.luau): an expert, so beating it takes a real plan
	BotFillPercentile = 0.82, -- strength it expects from a slot that is still empty
	BotDenialWeight = 0.3, -- how much it values keeping a card from its rival
	BotValueWeight = 1.1, -- how far a card's worth moves its price from budget / empty slots
	BotMaxBudgetShare = 0.85, -- most of its budget it spends on one card before its last
	BotJunkScore = -1.2, -- cards worth less than this are left to the rival
	BotMinimumOffer = 2, -- what it pays for any other card
	BotRaiseShare = 0.2, -- largest raise, as a share of what it can still add

	-- Placement
	PlacementRollSeconds = 4, -- cosmetic roll before each choosing window
	PlacementSeconds = 15, -- time to assign each revealed card
	PlacementRevealSeconds = 0.65, -- pause on the assigned cards before the next reveal
	PlacementResultSeconds = 2, -- how long the final lineup stays on screen
	PlaceCooldown = 0.15, -- seconds a player must wait between two placement requests

	-- Battle Tower
	TowerFloors = 100,
	TowerBossCurve = { -- { floor, target boss average }, linear in between
		{ 1, 54 },
		{ 10, 61 },
		{ 25, 67 },
		{ 50, 74 },
		{ 75, 79 },
		{ 90, 82 },
		{ 100, 85 },
	},
	TowerRoundSeconds = 20,
	TowerReadySeconds = 3,
	TowerGoSeconds = 0.35,
	TowerRollRevealSeconds = 0.5,
	TowerAssignPauseSeconds = 0.45,
	TowerRerollPool = 15, -- spare cards per floor for paid rerolls (there are no free rerolls)
	TowerBaseReward = 25,
	TowerRewardStep = 2,
	TowerActionCooldown = 0.18,
	TowerPortalDistance = 10,
	TowerArenaStreamTimeout = 5,
	TowerArenaFadeOut = 0.20,
	TowerArenaFadeIn = 0.25,
	TowerArenaFieldOfView = 43,
	TowerGateReadyBlur = 18,
	TowerGateTransitionSeconds = 0.20,
	TowerCountdownPopSeconds = 0.25,

	-- Battle
	BattleIntroSeconds = 5, -- showdown screen before the first clash
	BattleOpeningSeconds = 1.13, -- time from FIGHT! to the first attribute's wind-up
	BattleClashSeconds = 0.93, -- time per attribute clash
	BattleEliminationSeconds = 2.5, -- loser drops out before the winner screen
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
