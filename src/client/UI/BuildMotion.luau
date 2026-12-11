--!strict
-- Motion shared by the two build screens: the duel build (PlacementView) and the Battle
-- Tower build (TowerView). The roll spin, the land pop, and a card flying into its slot.
local CardView = require(script.Parent.CardView)
local PopupKit = require(script.Parent.PopupKit)
local RarityCard = require(script.Parent.RarityCard)

local BuildMotion = {}

-- Time until the next spin step: quick, then slowing over the last 0.8 s of the roll.
function BuildMotion.SpinInterval(timeLeft: number): number
	return if timeLeft < 0.8 then 0.12 + (0.8 - timeLeft) * 0.38 else 0.12
end

-- One spin step: the new portrait slides in from the right behind a light streak.
function BuildMotion.SpinStep(art: RarityCard.View, streak: Frame)
	art.root.Position = UDim2.fromScale(0.63, 0)
	PopupKit.tween(art.root, 0.10, { Position = UDim2.fromScale(0, 0) })
	streak.Position = UDim2.fromScale(0.63, 0)
	streak.BackgroundTransparency = 0.58
	PopupKit.tween(streak, 0.12, { Position = UDim2.fromScale(-0.15, 0), BackgroundTransparency = 1 })
end

-- The rolled card lands: a pop from `from` back to 1, and a flash unless effects are reduced.
function BuildMotion.Land(scale: UIScale, flash: Frame, from: number)
	scale.Scale = from
	PopupKit.tween(scale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
	if not PopupKit.reduced() then
		flash.BackgroundTransparency = 0.38
		PopupKit.tween(flash, 0.20, { BackgroundTransparency = 1 })
	end
end

-- A copy of `card` flies from `from` to `to` (~0.25 s) on `layer`, a full-size overlay;
-- `onLanded` runs when it arrives (the copy is gone by then).
function BuildMotion.Fly(layer: GuiObject, card: CardView.CardInfo, from: GuiObject, to: GuiObject, onLanded: () -> ())
	local copy = CardView.CreatePortrait(card, Color3.new(1, 1, 1))
	local origin = from.AbsolutePosition - layer.AbsolutePosition
	local dest = to.AbsolutePosition - layer.AbsolutePosition
	copy.Position = UDim2.fromOffset(origin.X, origin.Y)
	copy.Size = UDim2.fromOffset(from.AbsoluteSize.X, from.AbsoluteSize.Y)
	copy.Parent = layer
	PopupKit.tween(copy, 0.25, {
		Position = UDim2.fromOffset(dest.X, dest.Y),
		Size = UDim2.fromOffset(to.AbsoluteSize.X, to.AbsoluteSize.Y),
	}).Completed
		:Once(function()
			copy:Destroy()
			onLanded()
		end)
end

return BuildMotion
