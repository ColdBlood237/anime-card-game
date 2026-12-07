--!strict
-- Each reveal presents the next card from the auction hand. Both players assign
-- that card to a free category before advancing, or receive a random free category.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Cards = require(script.Parent.Parent.Data.Cards)

type SendToPlayer = (player: Player, state: { [string]: any }) -> ()

export type Placement = {
	players: { Player },
	hands: { [Player]: { Cards.Card } },
	placements: { [Player]: { [string]: string } },
	round: number,
	endsAt: number,
	open: boolean,
	stopped: boolean,
	rng: Random,
	sendToPlayer: SendToPlayer,
}

local Placement = {}

local function available(placement: Placement, player: Player): { string }
	local used = {}
	for _, id in placement.placements[player] do
		used[id] = true
	end
	local options = {}
	for _, category in Categories do
		if not used[category.id] then
			table.insert(options, category.id)
		end
	end
	return options
end

local function getState(placement: Placement, phase: string): { [string]: any }
	local sides = {}
	for side, player in placement.players do
		local slots = {}
		local current = placement.hands[player][placement.round]
		local assignments = placement.placements[player]
		for _, card in placement.hands[player] do
			local categoryId = assignments[card.id]
			if categoryId then
				slots[categoryId] = Cards.ToPublic(card)
			end
		end
		sides[side] = {
			userId = player.UserId,
			name = player.DisplayName,
			card = Cards.ToPublic(current),
			slots = slots,
			ready = assignments[current.id] ~= nil,
		}
	end
	return { phase = phase, round = placement.round, endsAt = placement.endsAt, sides = sides }
end

local function broadcast(placement: Placement, phase: string)
	local state = getState(placement, phase)
	for _, player in placement.players do
		placement.sendToPlayer(player, state)
	end
end

function Placement.Place(placement: Placement, player: Player, cardId: unknown, categoryId: unknown)
	if type(cardId) ~= "string" or type(categoryId) ~= "string" then
		return
	end
	if not placement.open or placement.stopped or workspace:GetServerTimeNow() >= placement.endsAt then
		return
	end
	local hand = placement.hands[player]
	local card = if hand then hand[placement.round] else nil
	if not card or card.id ~= cardId or placement.placements[player][cardId] then
		return
	end
	if not table.find(available(placement, player), categoryId) then
		return
	end

	placement.placements[player][cardId] = categoryId
	broadcast(placement, "Placement")
end

local function allAssigned(placement: Placement): boolean
	for _, player in placement.players do
		local card = placement.hands[player][placement.round]
		if not placement.placements[player][card.id] then
			return false
		end
	end
	return true
end

function Placement.new(
	players: { Player },
	hands: { [Player]: { Cards.Card } },
	rng: Random,
	sendToPlayer: SendToPlayer
): Placement
	local placements = {}
	for _, player in players do
		placements[player] = {}
	end
	return {
		players = table.clone(players),
		hands = hands,
		placements = placements,
		round = 0,
		endsAt = 0,
		open = false,
		stopped = false,
		rng = rng,
		sendToPlayer = sendToPlayer,
	}
end

function Placement.Run(placement: Placement): boolean
	for round = 1, #Categories do
		placement.round = round
		placement.endsAt = workspace:GetServerTimeNow() + Config.PlacementSeconds
		placement.open = true
		broadcast(placement, "Placement")

		while
			not placement.stopped
			and workspace:GetServerTimeNow() < placement.endsAt
			and not allAssigned(placement)
		do
			task.wait(0.1)
		end
		placement.open = false
		if placement.stopped then
			return false
		end

		for _, player in placement.players do
			local card = placement.hands[player][round]
			local slots = placement.placements[player]
			if not slots[card.id] then
				local options = available(placement, player)
				slots[card.id] = options[placement.rng:NextInteger(1, #options)]
			end
		end
		broadcast(placement, if round == #Categories then "PlacementDone" else "PlacementReveal")
		if round < #Categories then
			task.wait(Config.PlacementRevealSeconds)
			if placement.stopped then
				return false
			end
		end
	end
	return true
end

return Placement
