--!strict
-- Card hosts used by the team rails, placement, battle, Tower and the lobby.
local Rarity = require(game:GetService("ReplicatedStorage").Shared.Rarity)
local RarityCard = require(script.Parent.RarityCard)

export type CardInfo = RarityCard.Card

local CardView = { SlotEffectReach = RarityCard.MaxFrameReach }

function CardView.GetRarityColor(rarity: string): Color3
	return Rarity.Get(rarity).color
end

function CardView.CreatePortrait(card: CardInfo, slotBorder: Color3?): Frame
	local host = Instance.new("Frame")
	host.Name = "Card"
	host.BackgroundTransparency = 1
	local view = RarityCard.new(host, card, slotBorder)
	view.root.AnchorPoint = Vector2.new(0.5, 0.5)
	view.root.Position = UDim2.fromScale(0.5, 0.5)
	local inset = if slotBorder then 1 elseif card.rarity == "legendary" or card.rarity == "epic" then 0.77 else 0.9
	view.root.Size = UDim2.fromScale(inset, inset)
	view.Play()
	return host
end

function CardView.SlotEffectPadding(edge: number): number
	return math.ceil(edge * (RarityCard.MaxFrameReach - 1) / 2)
end

return CardView
