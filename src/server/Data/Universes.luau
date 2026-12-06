--!strict
-- The vote offers ten standalone series and the combined card pool.
local Cards = require(script.Parent.Cards)

export type Universe = {
	id: string,
	name: string,
	anime: string?,
	cardCount: number,
}

local MULTIVERSE_ID = "multiverse"
-- AniList popularity for the anime entries represented by these roster series.
local ranked: { { name: string, anime: string, id: string? } } = {
	{ name = "Attack on Titan", anime = "Attack on Titan" },
	{ name = "Demon Slayer", anime = "Demon Slayer" },
	{ name = "Jujutsu Kaisen", anime = "Jujutsu Kaisen" },
	{ name = "My Hero Academia", anime = "My Hero Academia" },
	{ name = "Hunter x Hunter", anime = "Hunter x Hunter" },
	{ name = "One Punch Man", anime = "One Punch Man" },
	{ name = "One Piece", anime = "One Piece", id = "onepiece" },
	{ name = "Tokyo Ghoul", anime = "Tokyo Ghoul" },
	{ name = "Fullmetal Alchemist: Brotherhood", anime = "Fullmetal Alchemist: Brotherhood" },
	{ name = "Sword Art Online", anime = "Sword Art Online" },
}

local allCards = Cards.GetUniverseCards(nil)
local counts: { [string]: number } = {}
for _, card in allCards do
	counts[card.anime] = (counts[card.anime] or 0) + 1
end

local list: { Universe } = {
	{ id = MULTIVERSE_ID, name = "Multiverse", anime = nil, cardCount = #allCards },
}
for _, option in ranked do
	table.insert(list, {
		id = option.id or ("anime:" .. option.anime),
		name = option.name,
		anime = option.anime,
		cardCount = counts[option.anime] or 0,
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

return Universes
