--!strict
-- The Practice Bot's decisions: what a card is worth, how to raise, where to place it.
-- Pure functions: no remotes and no waiting. The bot plays hard but fair. It knows the
-- stats of every card in the chosen universe, both teams and both budgets. It is never
-- given the deck, so it can't know which card comes next.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Cards = require(script.Parent.Parent.Data.Cards)

type Card = Cards.Card

export type Brain = {
	fill: { [string]: number }, -- expected value of a stat whose slot is still empty
	spread: number, -- typical difference in worth between two cards of this pool
}
export type Team = {
	won: { Card },
	slots: number, -- cards still needed
	budget: number,
	maxBid: number, -- highest legal bid
}

local BotBrain = {}

local INCREMENTS = table.clone(Config.BidIncrements)
table.sort(INCREMENTS)

local function statOf(card: Card, stat: string): number
	return (card.stats :: any)[stat]
end

-- Tries every way to give each card its own stat. Returns the highest total over `base`,
-- and the stat the first card takes there.
local function assign(cards: { Card }, stats: { string }, base: { [string]: number }?): (number, string?)
	local taken: { [string]: boolean } = {}
	local function try(index: number): (number, string?)
		local card = cards[index]
		if not card then
			return 0, nil
		end
		local best, choice = -math.huge, nil :: string?
		for _, stat in stats do
			if not taken[stat] then
				taken[stat] = true
				local total = statOf(card, stat) - (if base then base[stat] else 0) + try(index + 1)
				taken[stat] = nil
				if total > best then
					best, choice = total, stat
				end
			end
		end
		return best, choice
	end
	return try(1)
end

local allStats: { string } = {}
for _, category in Categories do
	table.insert(allStats, category.id)
end

local function percentile(sorted: { number }, fraction: number): number
	local position = 1 + (#sorted - 1) * fraction
	local low = math.floor(position)
	local high = math.min(low + 1, #sorted)
	return sorted[low] + (sorted[high] - sorted[low]) * (position - low)
end

-- How much `card` improves the best build `won` can still reach.
local function gain(brain: Brain, won: { Card }, card: Card): number
	local with = table.clone(won)
	table.insert(with, card)
	return (assign(with, allStats, brain.fill)) - (assign(won, allStats, brain.fill))
end

-- `pool` is every card of the match's universe, in any order.
function BotBrain.new(pool: { Card }): Brain
	local fill = {}
	for _, stat in allStats do
		local values = {}
		for _, card in pool do
			table.insert(values, statOf(card, stat))
		end
		table.sort(values)
		fill[stat] = percentile(values, Config.BotFillPercentile)
	end
	local brain: Brain = { fill = fill, spread = 1 }

	local gains, mean = {}, 0
	for _, card in pool do
		local value = gain(brain, {}, card)
		table.insert(gains, value)
		mean += value / #pool
	end
	local variance = 0
	for _, value in gains do
		variance += (value - mean) ^ 2 / #pool
	end
	if variance > 0 then
		brain.spread = math.sqrt(variance)
	end
	return brain
end

-- The most the bot will pay for the card on offer (below the next raise means pass).
function BotBrain.Limit(brain: Brain, card: Card, own: Team, rivals: { Team }): number
	if own.slots <= 0 then
		return 0
	end
	local denial, rivalMax = 0, 0
	for _, rival in rivals do
		if rival.slots > 0 then
			denial = math.max(denial, gain(brain, rival.won, card))
			rivalMax = math.max(rivalMax, rival.maxBid)
		end
	end
	local z = (gain(brain, own.won, card) + Config.BotDenialWeight * denial) / brain.spread

	local limit = own.budget / own.slots * (1 + Config.BotValueWeight * z)
	if own.slots > 1 then
		limit = math.min(limit, own.budget * Config.BotMaxBudgetShare)
	end
	limit = math.min(limit, rivalMax + 1) -- beyond this nobody can answer
	if z > Config.BotJunkScore then
		limit = math.max(limit, Config.BotMinimumOffer)
	end
	return math.floor(math.min(limit, own.maxBid))
end

-- The raise to make over `current`, or nil to pass.
function BotBrain.Raise(current: number, limit: number): number?
	local gap = limit - current
	if gap < INCREMENTS[1] then
		return nil
	end
	local raise = INCREMENTS[1]
	for _, increment in INCREMENTS do
		if increment <= gap * Config.BotRaiseShare then
			raise = increment
		end
	end
	return raise
end

-- Building: the free stat for `hand[1]` in the best assignment of the whole remaining hand.
function BotBrain.ChooseSlot(hand: { Card }, freeStats: { string }): string?
	local _, stat = assign(hand, freeStats)
	return stat
end

return BotBrain
