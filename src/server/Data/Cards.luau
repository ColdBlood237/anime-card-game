--!strict
-- Card data helpers (server only). Characters.json lives on the server, not in
-- ReplicatedStorage, so players can't read card stats before the game reveals them.
-- Send clients a PublicCard (no stats) unless the stats are meant to be visible.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Rarity = require(Shared.Rarity)

export type Stats = { strength: number, speed: number, durability: number, ability: number, iq: number }
export type ImageRect = { x: number, y: number, size: number }
export type Card = {
	id: string,
	name: string,
	anime: string,
	image: string,
	imageRect: ImageRect?,
	stats: Stats,
	seriesStats: Stats,
}
-- What a client may see about a card while its stats are hidden.
export type PublicCard = {
	id: string,
	name: string,
	anime: string,
	image: string,
	imageRect: ImageRect?,
	rarity: Rarity.Id,
}

local Characters = require(script.Parent.Characters) :: { Card }

local Cards = {}

function Cards.ForSeries(card: Card): Card
	local seriesCard = table.clone(card)
	seriesCard.stats = card.seriesStats
	return seriesCard
end

-- Rarity uses all five values in the active profile. IQ stays hidden.
function Cards.GetRarity(card: Card): Rarity.Id
	local stats = card.stats
	local total = stats.strength + stats.speed + stats.durability + stats.ability + stats.iq
	local minTotals = Config.CardRarityMinTotals
	if total >= minTotals.legendary then
		return "legendary"
	elseif total >= minTotals.epic then
		return "epic"
	elseif total >= minTotals.rare then
		return "rare"
	end
	return "common"
end

function Cards.ToPublic(card: Card): PublicCard
	return {
		id = card.id,
		name = card.name,
		anime = card.anime,
		image = card.image,
		imageRect = card.imageRect,
		rarity = Cards.GetRarity(card),
	}
end

-- All cards of one series (its `anime` text), or every card when anime is nil.
function Cards.GetUniverseCards(anime: string?): { Card }
	local result = {}
	for _, card in Characters do
		if anime == nil or card.anime == anime then
			table.insert(result, card)
		end
	end
	return result
end

-- Picks `count` different cards at random (fewer if the pool is smaller).
function Cards.DrawRandom(pool: { Card }, count: number, rng: Random): { Card }
	local shuffled = table.clone(pool)
	for i = #shuffled, 2, -1 do
		local j = rng:NextInteger(1, i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	local drawn = {}
	for i = 1, math.min(count, #shuffled) do
		table.insert(drawn, shuffled[i])
	end
	return drawn
end

return Cards
