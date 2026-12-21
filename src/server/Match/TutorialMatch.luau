--!strict
-- A server-owned first match. Ordinary Auction and Placement are left untouched.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Cards = require(script.Parent.Parent.Data.Cards)
local Universes = require(script.Parent.Parent.Data.Universes)
local Battle = require(script.Parent.Battle)

local TutorialMatch = {}
local STEPS = {
	[1] = { text = "Welcome! Build the strongest anime fighter and beat the bot.", target = "none", waitFor = "next" },
	[2] = {
		text = "Each match uses one anime universe. Today: Multiverse, everyone!",
		target = "none",
		waitFor = "next",
	},
	[3] = {
		text = "A fighter is up for auction. You have $250M to build a team of 5.",
		target = "budget",
		waitFor = "next",
	},
	[4] = { text = "Tap +$10M to bid!", target = "bid:10", waitFor = "bid:10" },
	[5] = { text = "SOLD! It joins your team.", target = "team", waitFor = "next" },
	[7] = { text = "The bot outbid you! Tap +$5M to take it back.", target = "bid:5", waitFor = "bid:5" },
	[8] = {
		text = "Grey frame = Common, weak stats. Tap PASS and let the bot have it.",
		target = "pass",
		waitFor = "pass",
	},
	[9] = {
		text = "Now fill your team! Bid on strong cards, PASS on grey ones. 5 fighters each.",
		target = "card",
		waitFor = "next",
	},
	[11] = {
		text = "Each fighter fights in one stat. Put this one where it's strongest.",
		target = "slot:best",
		waitFor = "place:best",
	},
	[12] = { text = "Your turn: pick the best slot.", target = "slot:any", waitFor = "place:any" },
	[13] = { text = "In real matches stats are hidden. Learn your fighters!", target = "none", waitFor = "" },
	[14] = { text = "Showdown! Stats clash one by one. Highest average wins.", target = "none", waitFor = "next" },
	-- Non-blocking hint on an unbid strong card: pointer and outline, no dimming or pause.
	[16] = { text = "Strong fighter! Bid to grab it.", target = "bid:10", waitFor = "" },
}
local NUDGE_STEP = 16

local function now(): number
	return workspace:GetServerTimeNow()
end

local function total(card: Cards.Card): number
	local value = 0
	for _, category in Categories do
		value += (card.stats :: any)[category.id] :: number
	end
	return value
end

local function deckForLesson(rng: Random): ({ Cards.Card }, { [string]: boolean })
	local pool = table.clone(Universes.GetCards(Universes.Get(Universes.MultiverseId)))
	table.sort(pool, function(a, b)
		return total(a) < total(b)
	end)
	local band = math.max(8, math.floor(#pool * 0.15))
	local weak = Cards.DrawRandom(table.move(pool, 1, band, 1, {}), 8, rng)
	local strong = Cards.DrawRandom(table.move(pool, #pool - band + 1, #pool, 1, {}), 8, rng)
	local deck = { strong[1], strong[2], weak[1] }
	local strongIds = {}
	for _, card in strong do
		strongIds[card.id] = true
	end
	local si, wi = 3, 2
	while si <= #strong or wi <= #weak do
		if si <= #strong then
			table.insert(deck, strong[si])
			si += 1
		end
		if wi <= #weak then
			table.insert(deck, weak[wi])
			wi += 1
		end
	end
	return deck, strongIds
end

local function public(cards: { Cards.Card }): { Cards.PublicCard }
	local result = {}
	for _, card in cards do
		table.insert(result, Cards.ToPublic(card))
	end
	return result
end

function TutorialMatch.new(
	player: Player,
	bot: any,
	send: ({ [string]: any }) -> (),
	active: () -> boolean,
	milestone: (number) -> (),
	complete: () -> (),
	reward: boolean
)
	return {
		player = player,
		bot = bot,
		send = send,
		active = active,
		milestone = milestone,
		complete = complete,
		reward = reward,
		rng = Random.new(),
		step = 0,
		waitFor = "",
		action = "",
		lot = 0,
		card = nil,
		strong = {},
		hands = { {}, {} },
		budgets = { Config.StartingBudget, Config.StartingBudget },
		highestBid = 0,
		leader = 0,
		passed = false,
		endsAt = 0,
		phase = "",
		round = 0,
		placements = { {}, {} },
		rollPool = {},
		bestSlot = "",
		stopped = false,
	}
end

local function lesson(session: any): { [string]: any }
	local step = STEPS[session.step]
	return {
		step = session.step,
		text = if step then step.text else "",
		target = if step then step.target else "none",
		waitFor = session.waitFor,
		bestSlot = session.bestSlot,
		reward = session.reward,
	}
end

local function emit(session: any, state: { [string]: any })
	if session.active() and not session.stopped then
		state.tutorial = lesson(session)
		session.send(state)
	end
end

local function participants(session: any): { { [string]: any } }
	local sides = {}
	for side, entry in { session.player, session.bot } do
		local hand = session.hands[side]
		sides[side] = {
			userId = entry.UserId,
			name = entry.DisplayName,
			budget = session.budgets[side],
			maxBid = session.budgets[side] - (Config.CardsPerPlayer - #hand - 1) * Config.AuctionFillPrice,
			passed = side == 1 and session.passed,
			cardCount = #hand,
			cards = public(hand),
		}
	end
	return sides
end

local function auctionState(session: any, phase: string, extra: { [string]: any }?)
	local state = {
		phase = phase,
		mode = "Tutorial",
		universeId = Universes.MultiverseId,
		universeName = "Multiverse",
		cardIndex = session.lot, -- cards sold so far + 1
		cardCount = 2 * Config.CardsPerPlayer, -- only the two teams' cards are ever sold
		card = Cards.ToPublic(session.card),
		highestBid = session.highestBid,
		highestBidderUserId = if session.leader == 0
			then nil
			else if session.leader == 1 then session.player.UserId else 0,
		highestBidderName = if session.leader == 0
			then nil
			else if session.leader == 1 then session.player.DisplayName else session.bot.DisplayName,
		endsAt = session.endsAt,
		players = participants(session),
		stealTooLate = true,
	}
	if extra then
		for key, value in extra do
			state[key] = value
		end
	end
	emit(session, state)
end

local function setStep(session: any, step: number, waitFor: string, update: () -> ())
	session.step, session.waitFor, session.action = step, waitFor, ""
	update()
end

local function waitAction(session: any, action: string): boolean
	while session.active() and not session.stopped and session.action ~= action do
		task.wait(0.05)
	end
	return session.active() and not session.stopped
end

function TutorialMatch.Next(session: any)
	if session.waitFor == "next" or session.waitFor == "continue" or session.waitFor == "retry" then
		session.action = session.waitFor
	end
end

function TutorialMatch.Bid(session: any, increment: unknown)
	if session.phase ~= "Auction" or type(increment) ~= "number" or not table.find(Config.BidIncrements, increment) then
		return
	end
	if session.waitFor == "" and now() >= session.endsAt then
		return
	end
	if session.waitFor ~= "" and session.waitFor ~= "bid:" .. increment then
		return
	end
	if session.passed or session.leader == 1 or #session.hands[1] >= Config.CardsPerPlayer then
		return
	end
	local price = session.highestBid + increment
	if price > session.budgets[1] - (Config.CardsPerPlayer - #session.hands[1] - 1) then
		return
	end
	session.highestBid, session.leader = price, 1
	if session.waitFor ~= "" then
		session.action = session.waitFor
	else
		-- Free lots: the bot never answers the player, so the lot is settled. Sell it after
		-- a short beat; another bid in that beat restarts it.
		session.endsAt = now() + Config.TutorialSettleSeconds
		if session.step == NUDGE_STEP then
			session.step = 10
		end
	end
	auctionState(session, "Auction")
end

function TutorialMatch.Pass(session: any)
	if session.phase ~= "Auction" or (session.waitFor ~= "" and session.waitFor ~= "pass") or session.leader == 1 then
		return
	end
	if session.waitFor == "" and now() >= session.endsAt then
		return
	end
	session.passed = true
	if session.waitFor == "pass" then
		session.action = "pass"
	end
	auctionState(session, "Auction")
end

local function soldCount(session: any): number
	return #session.hands[1] + #session.hands[2]
end

local function openLot(session: any, card: Cards.Card)
	session.phase, session.lot, session.card = "Auction", soldCount(session) + 1, card
	session.highestBid, session.leader, session.passed = 0, 0, false
	session.endsAt = now() + Config.TutorialBidSeconds
	session.step, session.waitFor = 10, ""
	auctionState(session, "Auction")
end

local function sell(session: any, side: number, automatic: boolean)
	local price = if automatic then Config.AuctionFillPrice else session.highestBid
	if side > 0 then
		table.insert(session.hands[side], session.card)
		session.budgets[side] -= price
	end
	session.phase = "AuctionSold"
	auctionState(session, "AuctionSold", {
		price = price,
		winnerUserId = if side == 0 then nil else if side == 1 then session.player.UserId else 0,
		winnerName = if side == 0
			then nil
			else if side == 1 then session.player.DisplayName else session.bot.DisplayName,
		automatic = automatic,
		complete = #session.hands[1] == 5 and #session.hands[2] == 5,
	})
end

local function allFull(session: any): boolean
	return #session.hands[1] >= 5 and #session.hands[2] >= 5
end

local function auction(session: any): boolean
	local deck, strong = deckForLesson(session.rng)
	session.strong = strong
	for index, card in deck do
		if not session.active() or session.stopped then
			return false
		end
		if allFull(session) then
			break
		end
		if #session.hands[1] >= Config.CardsPerPlayer then
			-- The player's team is full: the bot gets its remaining cards one after another,
			-- weak ones first. A strong card is skipped while enough weak cards remain later in
			-- the deck, so the bot never ends up with the player's kind of fighter.
			if strong[card.id] then
				local weakLeft = 0
				for later = index + 1, #deck do
					if not strong[deck[later].id] then
						weakLeft += 1
					end
				end
				if weakLeft >= Config.CardsPerPlayer - #session.hands[2] then
					continue
				end
			end
			session.phase, session.lot, session.card = "AuctionSold", soldCount(session) + 1, card
			session.highestBid, session.leader, session.passed = 0, 0, false
			session.step, session.waitFor = 10, ""
			sell(session, 2, true)
			task.wait(Config.TutorialAutoFillSeconds)
			continue
		end
		openLot(session, card)
		if index == 1 then
			session.endsAt = now() + 3600
			setStep(session, 3, "next", function()
				auctionState(session, "Auction")
			end)
			if not waitAction(session, "next") then
				return false
			end
			setStep(session, 4, "bid:10", function()
				auctionState(session, "Auction")
			end)
			if not waitAction(session, "bid:10") then
				return false
			end
			session.waitFor = ""
			session.milestone(3)
		elseif index == 3 then
			session.endsAt = now() + 3600
			setStep(session, 8, "pass", function()
				auctionState(session, "Auction")
			end)
			if not waitAction(session, "pass") then
				return false
			end
			session.waitFor = ""
			session.highestBid, session.leader = session.rng:NextInteger(1, 3), 2
		elseif index == 4 then
			session.endsAt = now() + 3600
			setStep(session, 9, "next", function()
				auctionState(session, "Auction")
			end)
			if not waitAction(session, "next") then
				return false
			end
			session.step, session.waitFor = 10, ""
			session.endsAt = now() + Config.TutorialBidSeconds
			auctionState(session, "Auction")
		end
		if index ~= 1 and index ~= 3 then
			local botAt = now() + 1
			local nudgeAt = now() + Config.TutorialNudgeSeconds
			local scriptedOutbid = false
			while session.active() and not session.stopped and now() < session.endsAt do
				if index == 2 and not scriptedOutbid and session.leader == 1 then
					scriptedOutbid = true
					session.highestBid += 5
					session.leader = 2
					session.endsAt = now() + 3600
					setStep(session, 7, "bid:5", function()
						auctionState(session, "Auction")
					end)
					if not waitAction(session, "bid:5") then
						return false
					end
					-- The player leads again: settled, as for any free lot.
					session.step, session.waitFor = 10, ""
					session.endsAt = now() + Config.TutorialSettleSeconds
					auctionState(session, "Auction")
				end
				if not strong[card.id] and now() >= botAt and session.leader == 0 and #session.hands[2] < 5 then
					-- The bot takes a weak card; it sells shortly unless the player outbids.
					session.highestBid, session.leader = session.rng:NextInteger(1, 3), 2
					session.endsAt = now() + Config.TutorialBotHoldSeconds
					auctionState(session, "Auction")
					botAt = math.huge
				end
				if
					strong[card.id]
					and session.leader == 0
					and session.step == 10
					and session.waitFor == ""
					and now() >= nudgeAt
				then
					session.step = NUDGE_STEP -- hint on the bid button until the lot ends
					auctionState(session, "Auction")
					nudgeAt = math.huge
				end
				-- The player passed and nobody else will bid: sell now.
				local botWillBid = not strong[card.id] and #session.hands[2] < 5
				if session.passed and (session.leader ~= 0 or not botWillBid) then
					break
				end
				task.wait(0.1)
			end
		end
		if not session.active() or session.stopped then
			return false
		end
		local side = session.leader
		local automatic = side == 0
		if #session.hands[1] >= 5 then
			side, automatic = 2, true
		end
		if #session.hands[2] >= 5 then
			side, automatic = 1, true
		end
		if side == 0 then
			side = if strong[card.id] then 1 else 2
		end
		session.step, session.waitFor = if index == 1 then 5 else 10, ""
		sell(session, side, automatic)
		if index == 1 then
			setStep(session, 5, "next", function()
				auctionState(session, "AuctionSold", {
					price = session.highestBid,
					winnerUserId = session.player.UserId,
					winnerName = session.player.DisplayName,
					automatic = false,
					complete = false,
				})
			end)
			if not waitAction(session, "next") then
				return false
			end
		else
			task.wait(Config.TutorialSoldSeconds)
		end
	end
	return allFull(session)
end

local function freeSlots(session: any, side: number): { string }
	local used = {}
	for _, slot in session.placements[side] do
		used[slot] = true
	end
	local result = {}
	for _, category in Categories do
		if not used[category.id] then
			table.insert(result, category.id)
		end
	end
	return result
end

local function worstBotPlan(hand: { Cards.Card }): { [string]: string }
	local bestTotal = math.huge
	local best: { [string]: string } = {}
	local current: { [string]: string } = {}
	local used: { [string]: boolean } = {}
	local function search(index: number, totalValue: number)
		if index > #hand then
			if totalValue < bestTotal then
				bestTotal, best = totalValue, table.clone(current)
			end
			return
		end
		local card = hand[index]
		for _, category in Categories do
			if not used[category.id] then
				used[category.id] = true
				current[card.id] = category.id
				search(index + 1, totalValue + ((card.stats :: any)[category.id] :: number))
				used[category.id] = nil
				current[card.id] = nil
			end
		end
	end
	search(1, 0)
	return best
end

local function buildState(session: any, phase: string): { [string]: any }
	local sides = {}
	for side, entry in { session.player, session.bot } do
		local slots = {}
		for _, card in session.hands[side] do
			local id = session.placements[side][card.id]
			if id then
				slots[id] = Cards.ToPublic(card)
			end
		end
		local card = session.hands[side][session.round]
		sides[side] = {
			userId = entry.UserId,
			name = entry.DisplayName,
			card = if phase == "PlacementRolling" then nil else Cards.ToPublic(card),
			slots = slots,
			ready = session.placements[side][card.id] ~= nil,
		}
	end
	local stats = {}
	for _, card in session.hands[1] do
		stats[card.id] = card.stats
	end
	return {
		phase = phase,
		mode = "Tutorial",
		round = session.round,
		rollEndsAt = session.rollEndsAt,
		endsAt = session.endsAt,
		sides = sides,
		revealedStats = stats,
		rollPool = if phase == "PlacementRolling" and session.round == 1 then session.rollPool else nil,
	}
end

function TutorialMatch.Place(session: any, cardId: unknown, categoryId: unknown)
	if session.phase ~= "Placement" or type(cardId) ~= "string" or type(categoryId) ~= "string" then
		return
	end
	local card = session.hands[1][session.round]
	if
		not card
		or card.id ~= cardId
		or session.placements[1][cardId]
		or not table.find(freeSlots(session, 1), categoryId)
	then
		return
	end
	if session.waitFor == "place:best" and categoryId ~= session.bestSlot then
		return
	end
	if session.waitFor ~= "" and session.waitFor ~= "place:best" and session.waitFor ~= "place:any" then
		return
	end
	session.placements[1][cardId] = categoryId
	if session.waitFor ~= "" then
		session.action = session.waitFor
	end
	emit(session, buildState(session, "Placement"))
end

local function build(session: any): boolean
	local botPlan = worstBotPlan(session.hands[2])
	session.rollPool =
		public(Cards.DrawRandom(Universes.GetCards(Universes.Get(Universes.MultiverseId)), 24, session.rng))
	for round = 1, #Categories do
		if not session.active() or session.stopped then
			return false
		end
		session.round, session.phase = round, "PlacementRolling"
		session.step, session.waitFor = if round <= 2 then 11 else 13, ""
		session.rollEndsAt = now() + Config.PlacementRollSeconds
		session.endsAt = session.rollEndsAt + Config.TutorialPlaceSeconds
		emit(session, buildState(session, "PlacementRolling"))
		task.wait(Config.PlacementRollSeconds)
		if not session.active() or session.stopped then
			return false
		end
		session.phase = "Placement"
		local botCard = session.hands[2][round]
		session.placements[2][botCard.id] = botPlan[botCard.id]
		if round == 1 then
			local card = session.hands[1][round]
			local best, value = "", -math.huge
			for _, id in freeSlots(session, 1) do
				local current = (card.stats :: any)[id] :: number
				if current > value then
					best, value = id, current
				end
			end
			session.bestSlot = best
		end
		session.endsAt = if round <= 2 then now() + 3600 else now() + Config.TutorialPlaceSeconds
		session.step, session.waitFor, session.action =
			if round == 1 then 11 elseif round == 2 then 12 else 13,
			if round == 1 then "place:best" elseif round == 2 then "place:any" else "",
			""
		emit(session, buildState(session, "Placement"))
		if round <= 2 then
			if not waitAction(session, session.waitFor) then
				return false
			end
			session.waitFor = ""
			session.milestone(if round == 1 then 5 else 0)
		else
			while
				session.active()
				and not session.stopped
				and now() < session.endsAt
				and not session.placements[1][session.hands[1][round].id]
			do
				task.wait(0.1)
			end
		end
		if not session.placements[1][session.hands[1][round].id] then
			local options = freeSlots(session, 1)
			session.placements[1][session.hands[1][round].id] = options[session.rng:NextInteger(1, #options)]
		end
		emit(session, buildState(session, if round == #Categories then "PlacementDone" else "PlacementReveal"))
		task.wait(Config.PlacementRevealSeconds)
	end
	return session.active() and not session.stopped
end

function TutorialMatch.Run(session: any): boolean?
	local player, bot = session.player, session.bot
	session.phase = "UniverseResult"
	local universe = {
		phase = "UniverseResult",
		options = Universes.List,
		universeId = Universes.MultiverseId,
		universeName = "Multiverse",
		auctionStartsAt = now() + 3600,
		wasTie = false,
		noVotes = false,
		players = { { userId = player.UserId, name = player.DisplayName }, { userId = 0, name = bot.DisplayName } },
	}
	for step = 1, 2 do
		setStep(session, step, "next", function()
			emit(session, universe)
		end)
		if not waitAction(session, "next") then
			return nil
		end
	end
	if not auction(session) then
		return nil
	end
	session.milestone(4)
	session.phase, session.step, session.waitFor = "AuctionDone", 10, ""
	emit(session, {
		phase = "AuctionDone",
		mode = "Tutorial",
		players = {
			{
				userId = player.UserId,
				name = player.DisplayName,
				budget = session.budgets[1],
				cards = public(session.hands[1]),
			},
			{ userId = 0, name = bot.DisplayName, budget = session.budgets[2], cards = public(session.hands[2]) },
		},
		buildStartsAt = now() + Config.AuctionSummarySeconds,
	})
	task.wait(Config.AuctionSummarySeconds)
	if not build(session) then
		return nil
	end
	session.phase = "Battle"
	local lineups = { {}, {} }
	for side = 1, 2 do
		for _, card in session.hands[side] do
			lineups[side][session.placements[side][card.id]] = card
		end
	end
	local clashes, result = Battle.ResolveLineups(lineups)
	local fighters = {}
	for side, entry in { player, bot } do
		local cards = {}
		for _, clash in clashes do
			cards[clash.categoryId] = clash.entries[side].card
		end
		fighters[side] = { userId = entry.UserId, name = entry.DisplayName, cards = cards }
	end
	setStep(session, 14, "next", function()
		emit(session, { phase = "BattleIntro", fighters = fighters, fightAt = now() + 3600 })
	end)
	if not waitAction(session, "next") then
		return nil
	end
	session.milestone(6)
	session.step, session.waitFor = 10, ""
	local fightAt = now() + Config.BattleIntroSeconds
	emit(session, { phase = "BattleIntro", fighters = fighters, fightAt = fightAt })
	task.wait(math.max(0, fightAt + Config.BattleOpeningSeconds - now()))
	for index, clash in clashes do
		if not session.active() or session.stopped then
			return nil
		end
		emit(session, { phase = "BattleClash", index = index, clash = clash })
		task.wait(Config.BattleClashSeconds)
	end
	if not session.active() or session.stopped then
		return nil
	end
	session.phase = "Result"
	if result.winner == 1 then
		session.complete()
	end
	session.step = if result.winner == 1 then 15 else 0
	session.waitFor = if result.winner == 1 then "continue" else "retry"
	session.action = ""
	emit(session, {
		phase = "BattleResult",
		result = result,
		rematch = { voted = {}, needed = 1, endsAt = now() + 3600, opponentLeft = false },
	})
	if not waitAction(session, session.waitFor) then
		return nil
	end
	return result.winner == 1
end

return TutorialMatch
