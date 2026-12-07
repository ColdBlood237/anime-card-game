--!strict
-- Resolve one clash per assigned attribute using server-owned stats.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Categories = require(ReplicatedStorage.Shared.Categories)
local Cards = require(script.Parent.Parent.Data.Cards)
local Placement = require(script.Parent.Placement)

export type Entry = { card: Cards.PublicCard, value: number }
export type Clash = { categoryId: string, entries: { Entry }, winner: number? }
export type Result = { totals: { number }, winner: number? }

local Battle = {}

function Battle.Resolve(placement: Placement.Placement): ({ Clash }, Result)
	local lineups: { [number]: { [string]: Cards.Card } } = {}
	for index, player in placement.players do
		local lineup = {}
		for _, card in placement.hands[player] do
			lineup[placement.placements[player][card.id]] = card
		end
		lineups[index] = lineup
	end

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

return Battle
