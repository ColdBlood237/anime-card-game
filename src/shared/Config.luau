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
	-- TEMPORARY: cards drawn per match. The real number is an open question in game.md.
	AuctionCardCount = 6,
	CardPreviewSeconds = 10, -- how long the drawn cards stay on screen after the vote
}

return table.freeze(Config)
