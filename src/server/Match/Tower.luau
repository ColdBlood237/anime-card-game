--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local ShowdownCategories = require(ReplicatedStorage.Shared.ShowdownCategories)
local Cards = require(script.Parent.Parent.Data.Cards)

export type Run = {
	floor: number,
	boss: Cards.Card,
	lineup: { [string]: Cards.Card },
	remaining: { Cards.Card },
	current: Cards.Card?,
	round: number,
	revision: number,
	endsAt: number,
	revealed: boolean, -- REVEAL ALL bought: rolled cards' stats go to this player for the floor
	best: string?, -- SEE BEST bought for the card at bestRevision: its best free slot
	bestRevision: number?,
}

local Tower = {}
local roster = Cards.GetUniverseCards(nil)
local bosses = table.clone(roster)

local function score(card: Cards.Card): number
	local total = 0
	for _, category in Categories do
		total += (card.stats :: any)[category.id]
	end
	return total
end

table.sort(bosses, function(a, b)
	local x, y = score(a), score(b)
	return if x == y then a.id < b.id else x < y
end)

assert(#bosses >= Config.TowerFloors, "Tower needs one unique boss per floor")

local function targetAverage(floor: number): number
	local curve = Config.TowerBossCurve
	for i = 2, #curve do
		local from, to = curve[i - 1], curve[i]
		if floor <= to[1] then
			return from[2] + (to[2] - from[2]) * (floor - from[1]) / (to[1] - from[1])
		end
	end
	return curve[#curve][2]
end

-- One boss per floor, chosen once: the first one after the previous floor's boss that
-- reaches the floor's target, keeping enough bosses for the floors above. The list is
-- sorted, so every boss is different and no floor is weaker than the one below it.
local floorBosses: { Cards.Card } = {}
do
	local rank = 0
	for floor = 1, Config.TowerFloors do
		local last = #bosses - (Config.TowerFloors - floor)
		local target = targetAverage(floor) * #Categories
		rank += 1
		while rank < last and score(bosses[rank]) < target do
			rank += 1
		end
		floorBosses[floor] = bosses[rank]
	end
end

function Tower.Boss(floor: number): Cards.Card
	return floorBosses[floor]
end

function Tower.PublicBoss(card: Cards.Card)
	return { card = Cards.ToPublic(card), stats = card.stats, average = score(card) / #Categories }
end

function Tower.new(floor: number, rng: Random): Run
	return {
		floor = floor,
		boss = Tower.Boss(floor),
		lineup = {},
		remaining = Cards.DrawRandom(roster, #Categories + Config.TowerRerollPool, rng),
		current = nil,
		round = 0,
		revision = 0,
		endsAt = 0,
		revealed = false,
		best = nil,
		bestRevision = nil,
	}
end

local function roll(run: Run)
	run.current = table.remove(run.remaining)
	run.revision += 1
end

function Tower.BeginRound(run: Run, now: number)
	run.round += 1
	run.endsAt = now + Config.TowerRoundSeconds
	roll(run)
end

-- A (paid) reroll is possible while the round runs and spare cards remain: the pool always
-- keeps one card for each round still to come.
function Tower.CanReroll(run: Run, revision: number, now: number): boolean
	return run.current ~= nil
		and run.revision == revision
		and now < run.endsAt
		and #run.remaining > #Categories - run.round
end

function Tower.Reroll(run: Run, revision: number, now: number): boolean
	if not Tower.CanReroll(run, revision, now) then
		return false
	end
	roll(run)
	return true
end

-- SEE BEST: the free slot where the current card's stat is highest (ties: showdown order).
function Tower.BestSlot(run: Run): string?
	local card = run.current
	if not card then
		return nil
	end
	local best, bestValue = nil, -math.huge
	for _, category in ShowdownCategories do
		local value = (card.stats :: any)[category.id]
		if not run.lineup[category.id] and value > bestValue then
			best, bestValue = category.id, value
		end
	end
	return best
end

-- REVEAL ALL: stats of the rolled cards only (current + placed), never the unused pool.
function Tower.RevealedStats(run: Run): { [string]: Cards.Stats }?
	if not run.revealed then
		return nil
	end
	local stats = {}
	if run.current then
		stats[run.current.id] = run.current.stats
	end
	for _, card in run.lineup do
		stats[card.id] = card.stats
	end
	return stats
end

-- ROLL ODDS: the share of each rarity in the unused pool (the next roll or reroll).
function Tower.Odds(run: Run): { [string]: number }
	local counts = { legendary = 0, epic = 0, rare = 0, common = 0 }
	for _, card in run.remaining do
		local rarity = Cards.GetRarity(card)
		counts[rarity] = (counts[rarity] or 0) + 1
	end
	local total = math.max(#run.remaining, 1)
	local odds = {}
	for rarity, count in counts do
		odds[rarity] = count / total
	end
	return odds
end

local function assign(run: Run, category: string)
	run.lineup[category] = run.current :: Cards.Card
	run.current = nil
end

function Tower.Place(run: Run, cardId: string, categoryId: string, revision: number, now: number): boolean
	if not run.current or run.current.id ~= cardId or run.revision ~= revision or now >= run.endsAt then
		return false
	end
	for _, category in Categories do
		if category.id == categoryId and not run.lineup[categoryId] then
			assign(run, categoryId)
			return true
		end
	end
	return false
end

function Tower.AutoPlace(run: Run, rng: Random)
	if not run.current then
		return
	end
	local options = {}
	for _, category in Categories do
		if not run.lineup[category.id] then
			table.insert(options, category.id)
		end
	end
	assign(run, options[rng:NextInteger(1, #options)])
end

function Tower.PublicLineup(lineup: { [string]: Cards.Card }): { [string]: Cards.PublicCard }
	local result = {}
	for id, card in lineup do
		result[id] = Cards.ToPublic(card)
	end
	return result
end

return Tower
