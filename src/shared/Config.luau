--!strict
-- Game-wide tuning values, readable from both server and client.
-- Put numbers here instead of hard-coding them in scripts.

local Config = {
	GameTitle = "BID & BUILD THE STRONGEST!", -- shown on the loading screen
	OwnerCashReset = 400, -- one-time balance reset for the main experience's owner
	-- Lobby
	ReminderMessageId = "173f5dc7-f456-4741-ae97-22e9d30486d1",
	ReminderDelaySeconds = 86400,
	ReminderPromptCooldown = 10,
	ComeBackDelaySeconds = 0.8,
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
	CardRarityMinTotals = { legendary = 425, epic = 325, rare = 250 }, -- lower totals are Common

	-- Auction (all money in millions of dollars: 250 = $250M)
	CardsPerPlayer = 5, -- every player ends the auction with exactly this many cards
	AuctionFillPrice = 1, -- price for an automatic assignment
	StartingBudget = 250, -- each player's budget at the start of a match
	BidIncrements = { 1, 5, 10, 25, 50 }, -- the raises a player can bid
	AuctionBidSeconds = 10, -- bidding time per card
	TutorialBidSeconds = 8,
	TutorialSoldSeconds = 1.2, -- SOLD pause in the tutorial
	TutorialSettleSeconds = 1.0, -- after the player leads a lot the bot won't contest
	TutorialBotHoldSeconds = 2.0, -- after the bot leads a weak lot, before it sells if the player does nothing
	TutorialNudgeSeconds = 4.0, -- unbid strong lot: when the bid hint appears
	TutorialAutoFillSeconds = 0.5, -- each card the bot gets after the player's team is full
	TutorialPlaceSeconds = 12,
	AuctionBidExtraSeconds = 3, -- added to the timer on every bid, up to AuctionBidSeconds left
	AuctionSoldSeconds = 2.5, -- pause on "Sold!" before the next card
	AuctionSummarySeconds = 6, -- how long the end-of-auction summary shows before placement
	SpectatorAuctionPublishInterval = 0.2,
	BidCooldown = 0.2, -- seconds a player must wait between two bids or passes
	PaidMatchRequestCooldown = 1, -- seconds between paid match requests

	-- Practice Bot levels, unlocked by wins against the bot.
	-- noise is the spread in stat points of its mistaken card estimates.
	BotLevels = {
		{
			wins = 0,
			noise = 40,
			valueWeight = 0.2,
			denialWeight = 0,
			fillPercentile = 0.50,
			maxBudgetShare = 0.30,
			misplace = 0.70,
		},
		{
			wins = 1,
			noise = 30,
			valueWeight = 0.3,
			denialWeight = 0,
			fillPercentile = 0.55,
			maxBudgetShare = 0.35,
			misplace = 0.50,
		},
		{
			wins = 3,
			noise = 22,
			valueWeight = 0.55,
			denialWeight = 0,
			fillPercentile = 0.64,
			maxBudgetShare = 0.50,
			misplace = 0.30,
		},
		{
			wins = 5,
			noise = 15,
			valueWeight = 0.75,
			denialWeight = 0.05,
			fillPercentile = 0.70,
			maxBudgetShare = 0.60,
			misplace = 0.15,
		},
		{
			wins = 8,
			noise = 10,
			valueWeight = 0.9,
			denialWeight = 0.15,
			fillPercentile = 0.76,
			maxBudgetShare = 0.70,
			misplace = 0.07,
		},
		{
			wins = 12,
			noise = 5,
			valueWeight = 1.0,
			denialWeight = 0.25,
			fillPercentile = 0.80,
			maxBudgetShare = 0.80,
			misplace = 0.02,
		},
		{
			wins = 17,
			noise = 0,
			valueWeight = 1.1,
			denialWeight = 0.3,
			fillPercentile = 0.82,
			maxBudgetShare = 0.85,
			misplace = 0,
		},
	},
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

function Config.BotLevel(botWins: number): number
	local level = 1
	for index, settings in Config.BotLevels do
		if botWins < settings.wins then
			break
		end
		level = index
	end
	return level
end

return table.freeze(Config)
