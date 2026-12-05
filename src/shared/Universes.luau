--!strict
-- The universes players can vote for before a match (see game.md, "Universe vote").
-- `anime` must match the "anime" field of the cards in Characters.json exactly;
-- nil means Multiverse: every card. Add a series here once it has enough cards.

local Characters = require(script.Parent.Characters) :: { { anime: string } }

export type Universe = {
	id: string,
	name: string,
	anime: string?,
	cardCount: number,
}

local MULTIVERSE_ID = "multiverse"

local list: { Universe } = {
	{ id = "naruto", name = "Naruto", anime = "Naruto Shippuden", cardCount = 0 },
	{ id = "onepiece", name = "One Piece", anime = "One Piece", cardCount = 0 },
	{ id = "dragonball", name = "Dragon Ball", anime = "Dragon Ball Z / Super", cardCount = 0 },
	{ id = MULTIVERSE_ID, name = "Multiverse", anime = nil, cardCount = 0 },
}

for _, universe in list do
	for _, card in Characters do
		if universe.anime == nil or card.anime == universe.anime then
			universe.cardCount += 1
		end
	end
	if universe.cardCount == 0 then
		warn(`[Universes] "{universe.name}" has no cards: check its anime name`)
	end
end

local Universes = {
	List = list,
	MultiverseId = MULTIVERSE_ID,
}

function Universes.Get(id: string): Universe?
	for _, universe in list do
		if universe.id == id then
			return universe
		end
	end
	return nil
end

return Universes
