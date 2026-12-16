--!strict
local HttpService = game:GetService("HttpService")
local Categories = require(script.Parent.ShowdownCategories)
local Rarity = require(script.Parent.Rarity)
local Config = require(script.Parent.Config)

export type Mode = "Solo" | "PvP" | "Party"
export type Card = {
	id: string,
	name: string,
	image: string,
	imageRect: { x: number, y: number, size: number }?,
	rarity: Rarity.Id,
}
export type Side = { name: string, userId: number, slots: { [string]: Card } }
export type Build = {
	phase: "Build",
	mode: Mode,
	round: number,
	rounds: number,
	rolling: boolean,
	sides: { Side },
}
export type Fight = {
	phase: "Fight",
	mode: Mode,
	sides: { Side },
	fightAt: number,
	endsAt: number,
}
export type Result = {
	phase: "Result",
	mode: Mode,
	sides: { Side },
	winner: string?,
	winnerSide: number?,
	endsAt: number,
}
export type AuctionSeat = { userId: number, name: string, budget: number, won: number }
export type Auction = {
	phase: "Auction",
	mode: Mode,
	lot: number,
	lots: number,
	card: Card & { anime: string },
	bid: number,
	leader: string?,
	endsAt: number,
	seats: { AuctionSeat },
	sale: { at: number, buyerId: number?, automatic: boolean }?,
}
export type Board = Build | Fight | Result | Auction

local TableSpectate = { MaxBytes = 8192 }

function TableSpectate.Mode(mode: string): Mode
	return if mode == "Practice" then "Solo" elseif mode == "Party" then "Party" else "PvP"
end

local function integer(value: any, minimum: number, maximum: number): boolean
	return type(value) == "number" and value >= minimum and value <= maximum and value % 1 == 0
end

-- Use the same whitelist for writing and reading snapshots. The active hand and
-- private revealed stats cannot become part of a public table attribute.
function TableSpectate.Card(value: any): Card?
	if
		type(value) ~= "table"
		or type(value.id) ~= "string"
		or value.id == ""
		or #value.id > 128
		or type(value.name) ~= "string"
		or #value.name > 160
		or not utf8.len(value.name)
		or type(value.image) ~= "string"
		or #value.image > 256
		or type(value.rarity) ~= "string"
		or Rarity.Rank(value.rarity) == 0
	then
		return nil
	end
	local imageRect = value.imageRect
	return {
		id = value.id,
		name = value.name,
		image = value.image,
		imageRect = if type(imageRect) == "table"
				and integer(imageRect.x, 0, 16384)
				and integer(imageRect.y, 0, 16384)
				and integer(imageRect.size, 1, 16384)
			then { x = imageRect.x, y = imageRect.y, size = imageRect.size }
			else nil,
		rarity = value.rarity,
	}
end

local function readSides(source: any, complete: boolean): { Side }?
	if type(source) ~= "table" or #source ~= 2 then
		return nil
	end
	local sides: { Side } = {}
	for index = 1, 2 do
		local side = source[index]
		if
			type(side) ~= "table"
			or type(side.name) ~= "string"
			or #side.name > 128
			or not utf8.len(side.name)
			or not integer(side.userId, -(2 ^ 53 - 1), 2 ^ 53 - 1)
			or type(side.slots) ~= "table"
		then
			return nil
		end
		local slots = {}
		for _, category in Categories do
			local card = TableSpectate.Card(side.slots[category.id])
			if complete and not card then
				return nil
			end
			slots[category.id] = card
		end
		sides[index] = { name = if side.userId == 0 then "BOT" else side.name, userId = side.userId, slots = slots }
	end
	return sides
end

function TableSpectate.Build(mode: Mode, round: any, rolling: boolean, source: any): Build?
	if mode == "Party" or not integer(round, 1, Config.CardsPerPlayer) then
		return nil
	end
	local sides = readSides(source, false)
	if not sides then
		return nil
	end
	return {
		phase = "Build",
		mode = mode,
		round = round,
		rounds = Config.CardsPerPlayer,
		rolling = rolling,
		sides = sides,
	}
end

local function timeStamp(value: any): boolean
	return type(value) == "number" and value >= 0 and value < math.huge
end

function TableSpectate.Auction(mode: Mode, source: any): Auction?
	if
		mode == "Party"
		or type(source) ~= "table"
		or not integer(source.lots, 1, Config.CardsPerPlayer * 2)
		or not integer(source.lot, 1, source.lots)
		or not integer(source.bid, 0, Config.StartingBudget)
		or not timeStamp(source.endsAt)
		or type(source.seats) ~= "table"
		or #source.seats ~= 2
	then
		return nil
	end
	local card = TableSpectate.Card(source.card)
	if
		not card
		or type(source.card.anime) ~= "string"
		or #source.card.anime > 160
		or not utf8.len(source.card.anime)
	then
		return nil
	end
	local seats: { AuctionSeat } = {}
	for index = 1, 2 do
		local seat = source.seats[index]
		if
			type(seat) ~= "table"
			or not integer(seat.userId, -(2 ^ 53 - 1), 2 ^ 53 - 1)
			or type(seat.name) ~= "string"
			or #seat.name > 128
			or not utf8.len(seat.name)
			or not integer(seat.budget, 0, Config.StartingBudget)
			or not integer(seat.won, 0, Config.CardsPerPlayer)
		then
			return nil
		end
		seats[index] = {
			userId = seat.userId,
			name = if seat.userId == 0 then "BOT" else seat.name,
			budget = seat.budget,
			won = seat.won,
		}
	end

	local leader = source.leader
	if leader ~= nil and leader ~= seats[1].name and leader ~= seats[2].name then
		return nil
	end
	local sale = source.sale
	if sale ~= nil then
		if type(sale) ~= "table" or not timeStamp(sale.at) or sale.at >= source.endsAt then
			return nil
		end
		if sale.buyerId ~= nil and sale.buyerId ~= seats[1].userId and sale.buyerId ~= seats[2].userId then
			return nil
		end
		sale = { at = sale.at, buyerId = sale.buyerId, automatic = sale.automatic == true }
	end
	return {
		phase = "Auction",
		mode = mode,
		lot = source.lot,
		lots = source.lots,
		card = {
			id = card.id,
			name = card.name,
			image = card.image,
			imageRect = card.imageRect,
			rarity = card.rarity,
			anime = source.card.anime,
		},
		bid = source.bid,
		leader = leader,
		endsAt = source.endsAt,
		seats = seats,
		sale = sale,
	}
end

function TableSpectate.Read(raw: any): Board?
	if type(raw) ~= "string" or #raw > TableSpectate.MaxBytes then
		return nil
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(value) ~= "table" or (value.mode ~= "Solo" and value.mode ~= "PvP") then
		return nil
	end
	if value.phase == "Auction" then
		return TableSpectate.Auction(value.mode, value)
	end
	if value.phase == "Build" then
		if value.rounds == Config.CardsPerPlayer then
			return TableSpectate.Build(value.mode, value.round, value.rolling == true, value.sides)
		end
		return nil
	end
	if not timeStamp(value.endsAt) or (value.phase ~= "Fight" and value.phase ~= "Result") then
		return nil
	end
	local sides = readSides(value.sides, true)
	if not sides then
		return nil
	end
	if value.phase == "Fight" then
		if not timeStamp(value.fightAt) or value.fightAt >= value.endsAt then
			return nil
		end
		return { phase = "Fight", mode = value.mode, sides = sides, fightAt = value.fightAt, endsAt = value.endsAt }
	end
	local winner = value.winner
	if winner ~= nil and winner ~= sides[1].name and winner ~= sides[2].name then
		return nil
	end
	local winnerSide = value.winnerSide
	if winnerSide ~= nil and (not integer(winnerSide, 1, 2) or sides[winnerSide].name ~= winner) then
		return nil
	end
	return {
		phase = "Result",
		mode = value.mode,
		sides = sides,
		winner = winner,
		winnerSide = winnerSide,
		endsAt = value.endsAt,
	}
end

return TableSpectate
