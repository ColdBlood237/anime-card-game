--!strict
export type Id = "legendary" | "epic" | "rare" | "common"
export type Details = { name: string, color: Color3, light: Color3 }

local order: { Id } = { "legendary", "epic", "rare", "common" }
local details: { [string]: Details } = {
	legendary = { name = "Legendary", color = Color3.fromHex("FFC21A"), light = Color3.fromHex("FF7A00") },
	epic = { name = "Epic", color = Color3.fromHex("9B4DFF"), light = Color3.fromHex("C9A2FF") },
	rare = { name = "Rare", color = Color3.fromHex("4FB0FF"), light = Color3.fromHex("BFE3FF") },
	common = { name = "Common", color = Color3.fromHex("9A9AA8"), light = Color3.fromHex("F2F2F5") },
}
local ranks: { [string]: number } = {}
for i, id in order do
	ranks[id] = #order - i + 1
	table.freeze(details[id])
end

local Rarity = { Order = table.freeze(order), Details = table.freeze(details) }

function Rarity.Rank(id: string): number
	return ranks[id] or 0
end

function Rarity.Get(id: string): Details
	return details[id] or details.common
end

return table.freeze(Rarity)
