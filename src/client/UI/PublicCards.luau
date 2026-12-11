--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local CardView = require(script.Parent.CardView)

export type Card = CardView.CardInfo & { series: string, rarityColor: Color3 }
export type Count = { collected: number, total: number }
type CatalogData = { cards: { Card }, byId: { [string]: Card } }

local PublicCards = {}
local cached: CatalogData? = nil

function PublicCards.Read(): CatalogData?
	if cached then
		return cached
	end
	local folder = ReplicatedStorage:FindFirstChild("PublicCardIndex")
	if not folder then
		return nil
	end
	local children = folder:GetChildren()
	local expected = folder:GetAttribute("CardCount")
	if #children == 0 or (type(expected) == "number" and #children < expected) then
		return nil
	end
	local data: CatalogData = { cards = {}, byId = {} }
	for _, item in children do
		if item:IsA("StringValue") then
			local rarity = tostring(item:GetAttribute("Rarity"))
			local series = tostring(item:GetAttribute("Series"))
			local x, y, size = item:GetAttribute("RectX"), item:GetAttribute("RectY"), item:GetAttribute("RectSize")
			local card: Card = {
				id = item.Name,
				name = item.Value,
				rarity = rarity,
				anime = series,
				series = series,
				rarityColor = CardView.GetRarityColor(rarity),
				image = tostring(item:GetAttribute("Portrait") or ""),
				imageRect = if type(x) == "number"
						and type(y) == "number"
						and type(size) == "number"
					then { x = x, y = y, size = size }
					else nil,
			}
			data.byId[card.id] = card
			table.insert(data.cards, card)
		end
	end
	cached = data
	return data
end

function PublicCards.Counts(counts: { [string]: number }): { [string]: Count }
	local totals: { [string]: Count } = { ALL = { collected = 0, total = 0 } }
	for _, rarity in Catalog.CardRarities do
		totals[rarity.id] = { collected = 0, total = 0 }
	end
	local data = PublicCards.Read()
	if not data then
		return totals
	end
	local all = totals.ALL
	for _, card in data.cards do
		local rarity = totals[card.rarity]
		all.total += 1
		if rarity then
			rarity.total += 1
		end
		if (counts[card.id] or 0) >= 1 then
			all.collected += 1
			if rarity then
				rarity.collected += 1
			end
		end
	end
	return totals
end

return PublicCards
