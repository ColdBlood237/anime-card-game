--!strict
-- Resolve one clash per assigned attribute using server-owned stats.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Categories = require(ReplicatedStorage.Shared.ShowdownCategories)
local Cards = require(script.Parent.Parent.Data.Cards)
local Placement = require(script.Parent.Placement)

export type Entry = { card: Cards.PublicCard, value: number }
export type Clash = { categoryId: string, entries: { Entry }, winner: number? }
export type Result = { totals: { number }, winner: number? }

local Battle = {}

local Contestant = require(script.Parent.Contestant)
type Fighter = Contestant.Contestant

function Battle.Resolve(placement: Placement.Placement, facing: { Fighter }): ({ Clash }, Result)
	local lineups: { [number]: { [string]: Cards.Card } } = {}
	for side, player in facing do
		local lineup = {}
		for _, card in placement.hands[player] do
			lineup[placement.placements[player][card.id]] = card
		end
		lineups[side] = lineup
	end
	return Battle.ResolveLineups(lineups)
end

function Battle.ResolveLineups(lineups: { [number]: { [string]: Cards.Card } }): ({ Clash }, Result)
	local clashes: { Clash } = {}
	local totals = { 0, 0 }
	for _, category in Categories do
		local entries: { Entry } = {}
		for side, lineup in lineups do
			local card = lineup[category.id]
			local value = (card.stats :: any)[category.id] :: number
			entries[side] = { card = Cards.ToPublic(card), value = value }
			totals[side] += value
		end
		local left, right = entries[1].value, entries[2].value
		local winner = if left > right then 1 elseif right > left then 2 else nil
		table.insert(clashes, { categoryId = category.id, entries = entries, winner = winner })
	end
	local winner = if totals[1] > totals[2] then 1 elseif totals[2] > totals[1] then 2 else nil
	return clashes, { totals = totals, winner = winner }
end

function Battle.Total(placement: Placement.Placement, fighter: Fighter): number
	local value = 0
	for _, card in placement.hands[fighter] do
		value += (card.stats :: any)[placement.placements[fighter][card.id]]
	end
	return value
end

return Battle
