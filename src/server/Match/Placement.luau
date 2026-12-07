--!strict
-- Each reveal presents the next card from the auction hand. Both players assign
-- that card to a free category before advancing, or receive a random free category.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Cards = require(script.Parent.Parent.Data.Cards)

local Contestant = require(script.Parent.Contestant)
type Entry = Contestant.Contestant

type SendToPlayer = (player: Player, state: { [string]: any }) -> ()

export type Placement = {
	players: { Entry },
	hands: { [Entry]: { Cards.Card } },
	placements: { [Entry]: { [string]: string } },
	round: number,
	endsAt: number,
	open: boolean,
	used: { [Entry]: { [string]: boolean } },
	notes: { [Entry]: string },
	stopped: boolean,
	rng: Random,
	sendToPlayer: SendToPlayer,
}

local Placement = {}

local function available(placement: Placement, player: Entry): { string }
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
		local human = Contestant.AsPlayer(player)
		if human then
			local snapshot = table.clone(state)
			snapshot.toolNote = placement.notes[player]
			snapshot.used = placement.used[player]
			placement.sendToPlayer(human, snapshot)
		end
	end
end

function Placement.Place(placement: Placement, player: Entry, cardId: unknown, categoryId: unknown)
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

function Placement.Use(placement: Placement, player: Entry, action: string): boolean
	if not placement.open or placement.stopped or workspace:GetServerTimeNow() >= placement.endsAt then
		return false
	end
	local hand = placement.hands[player]
	local used = placement.used[player] or {}
	if not hand or used[action] or placement.placements[player][hand[placement.round].id] then
		return false
	end
	local index = placement.round
	local card = hand[index]
	local options = available(placement, player)
	if action == "Scan" then
		local values = {}
		for _, category in Categories do
			table.insert(values, category.short .. " " .. tostring((card.stats :: any)[category.id]))
		end
		placement.notes[player] = table.concat(values, "  /  ")
	elseif action == "Hint" then
		table.sort(options, function(a, b)
			return (card.stats :: any)[a] > (card.stats :: any)[b]
		end)
		placement.notes[player] = "Best open attribute: " .. options[1]
	elseif action == "Odds" then
		local counts = {}
		for i = index, #hand do
			local tier = Cards.GetTier(hand[i])
			counts[tier] = (counts[tier] or 0) + 1
		end
		placement.notes[player] = string.format(
			"Unassigned tier mix: S %d / A %d / B %d / C %d",
			counts.S or 0,
			counts.A or 0,
			counts.B or 0,
			counts.C or 0
		)
	elseif action == "Cycle" or action == "Reverse" then
		if index == #hand then
			return false
		end
		if action == "Cycle" then
			table.insert(hand, table.remove(hand, index) :: Cards.Card)
		else
			for i = index, math.floor((index + #hand - 1) / 2) do
				local j = #hand - (i - index)
				hand[i], hand[j] = hand[j], hand[i]
			end
		end
		placement.notes[player] = "Your remaining cards changed order."
	elseif action == "Exchange" then
		local target: Entry? = nil
		for _, candidate in placement.players do
			if candidate ~= player and not placement.placements[candidate][placement.hands[candidate][index].id] then
				target = candidate
				break
			end
		end
		if not target then
			return false
		end
		hand[index], placement.hands[target][index] = placement.hands[target][index], card
		placement.notes[player] = "Current cards exchanged."
		placement.notes[target] = "Your current card was exchanged."
	else
		return false
	end
	if action ~= "Odds" then
		used[action] = true
		placement.used[player] = used
	end
	broadcast(placement, "Placement")
	return true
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
	players: { Entry },
	hands: { [Entry]: { Cards.Card } },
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
		used = {},
		notes = {},
		stopped = false,
		rng = rng,
		sendToPlayer = sendToPlayer,
	}
end

function Placement.Run(placement: Placement): boolean
	for round = 1, #Categories do
		placement.round = round
		table.clear(placement.notes)
		placement.endsAt = workspace:GetServerTimeNow() + Config.PlacementSeconds
		placement.open = true
		broadcast(placement, "Placement")
		for _, player in placement.players do
			if not Contestant.AsPlayer(player) then
				task.delay(1.0, function()
					if placement.round ~= round or not placement.open or placement.stopped then
						return
					end
					local card = placement.hands[player][round]
					local options = available(placement, player)
					table.sort(options, function(a, b)
						return (card.stats :: any)[a] > (card.stats :: any)[b]
					end)
					Placement.Place(placement, player, card.id, options[1])
				end)
			end
		end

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
