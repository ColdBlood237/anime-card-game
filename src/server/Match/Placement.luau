--!strict
-- Phase 2, placement (see game.md). Each player puts each of their cards into one of the
-- five categories, one card per category, within Config.PlacementSeconds. Players place
-- at the same time and only see their own lineup (the opponent's progress, not their
-- choices). A player can lock in once every card is placed; when everyone has locked in,
-- the phase ends early. When time runs out, unplaced cards go into the empty categories
-- at random.
--
-- The server decides everything here; Place and LockIn are requests from clients and are
-- validated. Stats stay hidden: clients get public cards only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Cards = require(script.Parent.Parent.Data.Cards)

type SendToPlayer = (player: Player, state: { [string]: any }) -> ()

export type Placement = {
	players: { Player },
	hands: { [Player]: { Cards.Card } },
	placements: { [Player]: { [string]: string } }, -- card id -> category id
	autoPlaced: { [Player]: { string } }, -- card ids placed at random when time ran out
	lockedIn: { [Player]: boolean },
	endsAt: number, -- workspace:GetServerTimeNow() when placement ends
	open: boolean,
	stopped: boolean, -- the match was cancelled
	rng: Random,
	sendToPlayer: SendToPlayer,
}

local Placement = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isCategory(id: string): boolean
	for _, category in Categories do
		if category.id == id then
			return true
		end
	end
	return false
end

local function ownsCard(placement: Placement, player: Player, cardId: string): boolean
	for _, card in placement.hands[player] do
		if card.id == cardId then
			return true
		end
	end
	return false
end

local function countPlaced(placement: Placement, player: Player): number
	local count = 0
	for _ in placement.placements[player] do
		count += 1
	end
	return count
end

local function getPublicHand(placement: Placement, player: Player): { Cards.PublicCard }
	local cards = {}
	for _, card in placement.hands[player] do
		table.insert(cards, Cards.ToPublic(card))
	end
	return cards
end

-- Everyone's progress, without revealing which card went where.
local function getProgress(placement: Placement): { { [string]: any } }
	local progress = {}
	for _, player in placement.players do
		table.insert(progress, {
			userId = player.UserId,
			name = player.DisplayName,
			placedCount = countPlaced(placement, player),
			cardCount = #placement.hands[player],
			lockedIn = placement.lockedIn[player] == true,
		})
	end
	return progress
end

local function sendState(placement: Placement)
	for _, player in placement.players do
		placement.sendToPlayer(player, {
			phase = "Placement",
			endsAt = placement.endsAt,
			cards = getPublicHand(placement, player),
			placements = placement.placements[player],
			lockedIn = placement.lockedIn[player] == true,
			players = getProgress(placement),
		})
	end
end

local function canChange(placement: Placement, player: Player): boolean
	return placement.open
		and not placement.stopped
		and now() < placement.endsAt
		and table.find(placement.players, player) ~= nil
		and not placement.lockedIn[player]
end

-- Puts a card into a category. If another card is already there, the two swap places
-- (or the other card goes back to the hand if the moved card came from the hand).
function Placement.Place(placement: Placement, player: Player, cardId: unknown, categoryId: unknown)
	if type(cardId) ~= "string" or type(categoryId) ~= "string" then
		return
	end
	if not canChange(placement, player) or not ownsCard(placement, player, cardId) or not isCategory(categoryId) then
		return
	end

	local placements = placement.placements[player]
	local from = placements[cardId]
	if from == categoryId then
		return
	end
	for otherId, otherCategory in placements do
		if otherCategory == categoryId then
			placements[otherId] = from -- swap, or back to the hand when `from` is nil
			break
		end
	end
	placements[cardId] = categoryId
	sendState(placement)
end

-- Locks in a player's lineup. Only allowed once every card is placed; final.
function Placement.LockIn(placement: Placement, player: Player)
	if not canChange(placement, player) then
		return
	end
	if countPlaced(placement, player) < #placement.hands[player] then
		return
	end
	placement.lockedIn[player] = true
	sendState(placement)
end

local function allLockedIn(placement: Placement): boolean
	for _, player in placement.players do
		if not placement.lockedIn[player] then
			return false
		end
	end
	return true
end

-- Puts every unplaced card into a random empty category.
local function placeRemainingAtRandom(placement: Placement, player: Player)
	local placements = placement.placements[player]
	local used = {}
	for _, categoryId in placements do
		used[categoryId] = true
	end
	local empty = {}
	for _, category in Categories do
		if not used[category.id] then
			table.insert(empty, category.id)
		end
	end
	for _, card in placement.hands[player] do
		if not placements[card.id] and #empty > 0 then
			local categoryId = table.remove(empty, placement.rng:NextInteger(1, #empty)) :: string
			placements[card.id] = categoryId
			table.insert(placement.autoPlaced[player], card.id)
		end
	end
end

function Placement.new(
	players: { Player },
	hands: { [Player]: { Cards.Card } },
	rng: Random,
	sendToPlayer: SendToPlayer
): Placement
	local placements = {}
	local autoPlaced = {}
	for _, player in players do
		placements[player] = {}
		autoPlaced[player] = {}
	end
	return {
		players = table.clone(players),
		hands = hands,
		placements = placements,
		autoPlaced = autoPlaced,
		lockedIn = {},
		endsAt = 0,
		open = false,
		stopped = false,
		rng = rng,
		sendToPlayer = sendToPlayer,
	}
end

-- Runs placement; yields until time runs out or everyone has locked in.
-- Returns false if it was stopped (match cancelled).
function Placement.Run(placement: Placement): boolean
	placement.endsAt = now() + Config.PlacementSeconds
	placement.open = true
	sendState(placement)

	while not placement.stopped and now() < placement.endsAt and not allLockedIn(placement) do
		task.wait(0.1)
	end
	placement.open = false
	if placement.stopped then
		return false
	end

	for _, player in placement.players do
		placeRemainingAtRandom(placement, player)
	end
	return true
end

-- A player's final lineup, for the end-of-placement screen.
function Placement.GetResult(placement: Placement, player: Player): { [string]: any }
	return {
		phase = "PlacementDone",
		cards = getPublicHand(placement, player),
		placements = placement.placements[player],
		autoPlaced = placement.autoPlaced[player],
	}
end

return Placement
