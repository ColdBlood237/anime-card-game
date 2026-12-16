--!strict
-- The vote offers standalone universes and the combined card pool.
local Cards = require(script.Parent.Cards)

export type Universe = {
	id: string,
	name: string,
	cardCount: number,
}

local MULTIVERSE_ID = "multiverse"
local selectable = {
	{ id = "anime:Attack on Titan", name = "Attack on Titan" },
	{ id = "anime:Demon Slayer", name = "Demon Slayer" },
	{ id = "anime:Jujutsu Kaisen", name = "Jujutsu Kaisen" },
	{ id = "anime:My Hero Academia", name = "My Hero Academia" },
	{ id = "anime:Hunter x Hunter", name = "Hunter x Hunter" },
	{ id = "anime:One Punch Man", name = "One Punch Man" },
	{ id = "onepiece", name = "One Piece" },
	{ id = "anime:Dragon Ball", name = "Dragon Ball" },
	{ id = "anime:Naruto", name = "Naruto" },
	{ id = "anime:Bleach", name = "Bleach" },
	{ id = "anime:JoJo's Bizarre Adventure", name = "JoJo's Bizarre Adventure" },
}

local function getStandaloneId(anime: string): string
	-- Combine franchise entries without changing the source anime on each card.
	local title = anime .. " "
	if title:match("^Dragon Ball ") then
		return "anime:Dragon Ball"
	elseif title:match("^Naruto ") or title:match("^Boruto ") then
		return "anime:Naruto"
	elseif anime == "One Piece" then
		return "onepiece"
	end
	return "anime:" .. anime
end

local allCards = Cards.GetUniverseCards(nil)
local pools: { [string]: { Cards.Card } } = { [MULTIVERSE_ID] = allCards }
for _, option in selectable do
	pools[option.id] = {}
end
for _, card in allCards do
	local pool = pools[getStandaloneId(card.anime)]
	if pool then
		table.insert(pool, Cards.ForSeries(card))
	end
end

local list: { Universe } = {
	{ id = MULTIVERSE_ID, name = "Multiverse", cardCount = #allCards },
}
for _, option in selectable do
	table.insert(list, {
		id = option.id,
		name = option.name,
		cardCount = #pools[option.id],
	})
end

local byId: { [string]: Universe } = {}
for _, universe in list do
	byId[universe.id] = universe
end

local Universes = {
	List = list,
	MultiverseId = MULTIVERSE_ID,
}

function Universes.Get(id: string): Universe?
	return byId[id]
end

function Universes.GetCards(universe: Universe?): { Cards.Card }
	return if universe then pools[universe.id] else allCards
end

return Universes
