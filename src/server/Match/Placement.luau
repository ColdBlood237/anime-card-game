--!strict
-- Each reveal presents the next card from the auction hand. Both players assign
-- that card to a free category before advancing, or receive a random free category.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local Tools = require(ReplicatedStorage.Shared.MatchTools)
local Cards = require(script.Parent.Parent.Data.Cards)

local BotBrain = require(script.Parent.BotBrain)
local Contestant = require(script.Parent.Contestant)
type Entry = Contestant.Contestant
type Kind = Tools.PaidBuildKind

type SendToSpectators = (state: { [string]: any }) -> ()
type SendToPlayer = (player: Player, state: { [string]: any }) -> ()

export type Placement = {
	players: { Entry },
	hands: { [Entry]: { Cards.Card } },
	placements: { [Entry]: { [string]: string } },
	round: number,
	rollEndsAt: number,
	endsAt: number,
	mode: string,
	rollPool: { Cards.PublicCard },
	open: boolean,
	used: { [Entry]: { [string]: boolean } },
	stopped: boolean,
	rng: Random,
	brain: BotBrain.Brain?,
	sendToPlayer: SendToPlayer,
	sendToSpectators: SendToSpectators,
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
			card = if phase == "PlacementRolling" then nil else Cards.ToPublic(current),
			slots = slots,
			ready = assignments[current.id] ~= nil,
		}
	end
	return {
		phase = phase,
		round = placement.round,
		mode = placement.mode,
		rollEndsAt = placement.rollEndsAt,
		endsAt = placement.endsAt,
		sides = sides,
		rollPool = if phase == "PlacementRolling" and placement.round == 1 then placement.rollPool else nil,
	}
end

local function broadcast(placement: Placement, phase: string)
	local state = getState(placement, phase)
	placement.sendToSpectators(state)
	for _, player in placement.players do
		local human = Contestant.AsPlayer(player)
		if human then
			local snapshot = table.clone(state)
			local used = placement.used[player]
			snapshot.used = used
			if used and used.revealAll then
				local stats = {}
				local revealed = placement.round - (if phase == "PlacementRolling" then 1 else 0)
				for _, hand in placement.hands do
					for i = 1, revealed do
						local card = hand[i]
						stats[card.id] = card.stats
					end
				end
				snapshot.revealedStats = stats
			end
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

function Placement.GetRival(placement: Placement, player: Entry): Entry?
	local index = table.find(placement.players, player)
	return if index
		then placement.players[BuildRules.OpponentIndex(index, #placement.players, placement.round)]
		else nil
end

function Placement.CanUse(placement: Placement, player: Entry, kind: Kind, rival: Entry?): boolean
	local used = placement.used[player]
	if
		not placement.open
		or placement.stopped
		or workspace:GetServerTimeNow() >= placement.endsAt
		or not placement.hands[player]
		or (used and used[kind])
	then
		return false
	end
	return kind == "revealAll"
		or (
			rival ~= nil
			and Placement.GetRival(placement, player) == rival
			and #available(placement, rival) <= #Categories - 2
		)
end

function Placement.Use(placement: Placement, player: Entry, kind: Kind, rival: Entry?): boolean
	if not Placement.CanUse(placement, player, kind, rival) then
		return false
	end
	if kind == "shuffle" and rival then
		local slots = placement.placements[rival]
		local ids, categories = {}, {}
		for _, card in placement.hands[rival] do
			local category = slots[card.id]
			if category then
				table.insert(ids, card.id)
				table.insert(categories, category)
			end
		end
		local before = table.clone(categories)
		for i = #categories, 2, -1 do
			local j = placement.rng:NextInteger(1, i)
			categories[i], categories[j] = categories[j], categories[i]
		end
		if table.concat(before, "|") == table.concat(categories, "|") then
			categories[1], categories[2] = categories[2], categories[1]
		end
		for i, id in ids do
			slots[id] = categories[i]
		end
	end
	local used = placement.used[player] or {}
	used[kind] = true
	placement.used[player] = used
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
	brain: BotBrain.Brain?,
	mode: string,
	rollPool: { Cards.PublicCard },
	sendToPlayer: SendToPlayer,
	sendToSpectators: SendToSpectators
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
		rollEndsAt = 0,
		endsAt = 0,
		mode = mode,
		rollPool = rollPool,
		open = false,
		used = {},
		stopped = false,
		rng = rng,
		brain = brain,
		sendToPlayer = sendToPlayer,
		sendToSpectators = sendToSpectators,
	}
end

function Placement.Run(placement: Placement): boolean
	for round = 1, #Categories do
		placement.round = round
		placement.rollEndsAt = workspace:GetServerTimeNow() + Config.PlacementRollSeconds
		placement.endsAt = placement.rollEndsAt + Config.PlacementSeconds
		broadcast(placement, "PlacementRolling")
		while not placement.stopped and workspace:GetServerTimeNow() < placement.rollEndsAt do
			task.wait(0.05)
		end
		if placement.stopped then
			return false
		end
		placement.endsAt = workspace:GetServerTimeNow() + Config.PlacementSeconds
		placement.open = true
		broadcast(placement, "Placement")
		for _, player in placement.players do
			local brain = placement.brain
			if not Contestant.AsPlayer(player) and brain then
				task.delay(1.0, function()
					if placement.round ~= round or not placement.open or placement.stopped then
						return
					end
					-- Plan the whole remaining hand, again each round: SHUFFLE may have moved cards.
					local rest = table.move(placement.hands[player], round, #Categories, 1, {})
					local slot = BotBrain.ChooseSlot(brain, rest, available(placement, player))
					Placement.Place(placement, player, rest[1].id, slot)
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
