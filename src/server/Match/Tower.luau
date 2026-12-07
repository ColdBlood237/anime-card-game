--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Cards = require(script.Parent.Parent.Data.Cards)

export type Run = {
	floor: number,
	boss: Cards.Card,
	lineup: { [string]: Cards.Card },
	remaining: { Cards.Card },
	current: Cards.Card?,
	round: number,
	revision: number,
	rerolls: number,
	endsAt: number,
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

function Tower.Boss(floor: number): Cards.Card
	local first = math.clamp(Config.TowerFirstBossRank, 1, #bosses - Config.TowerFloors + 1)
	local progress = (floor - 1) / (Config.TowerFloors - 1)
	return bosses[first + math.floor(progress * (#bosses - first))]
end

function Tower.PublicBoss(card: Cards.Card)
	return { card = Cards.ToPublic(card), stats = card.stats, average = score(card) / #Categories }
end

function Tower.new(floor: number, rng: Random): Run
	return {
		floor = floor,
		boss = Tower.Boss(floor),
		lineup = {},
		remaining = Cards.DrawRandom(roster, #Categories + Config.TowerRerolls, rng),
		current = nil,
		round = 0,
		revision = 0,
		rerolls = Config.TowerRerolls,
		endsAt = 0,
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

function Tower.Reroll(run: Run, revision: number, now: number): boolean
	if not run.current or run.revision ~= revision or run.rerolls <= 0 or now >= run.endsAt then
		return false
	end
	run.rerolls -= 1
	roll(run)
	return true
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
