--!strict
-- The five categories a card can be placed in during placement. Each one is also a card
-- stat with the same id (see game.md). Used by both server and client.

export type Category = { id: string, name: string, short: string }

local Categories: { Category } = {
	{ id = "strength", name = "Strength", short = "STR" },
	{ id = "speed", name = "Speed", short = "SPD" },
	{ id = "durability", name = "Durability", short = "DUR" },
	{ id = "ability", name = "Ability", short = "ABI" },
	{ id = "iq", name = "IQ", short = "IQ" },
}

return table.freeze(Categories)
