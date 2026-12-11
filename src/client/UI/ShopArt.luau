--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MatchTools = require(ReplicatedStorage.Shared.MatchTools)
-- Shop art: a front 3/4 render of each original chair plus icons the other sheets lack
-- (2x cash badge, match-tool credit, $ coin). Rendered by assets/ui/shop_icons.py from
-- assets/ui/lobby-chairs.blend, packed into assets/ui/shop-icons.png (4 x 3 cells of
-- 256 px) and uploaded as one image. Re-render, upload and update SHEET to change it.
local SHEET = "rbxassetid://86718235610813"
local CELL = 256

local ORDER = { "arcade", "lime", "sun", "grape", "ruby", "frost", "badge2x", "toolcredit", "coin" }
local CELLS: { [string]: Vector2 } = {}
for i, name in ORDER do
	CELLS[name] = Vector2.new((i - 1) % 4, (i - 1) // 4)
end

-- Roblox's own Robux icon, shipped with the client (used only on Robux prices).
local ROBUX = MatchTools.RobuxIcon

local ShopArt = {}

-- True if the sheet has this image (chair skin ids and the icon names above).
function ShopArt.Has(name: string): boolean
	return CELLS[name] ~= nil
end

function ShopArt.Image(parent: Instance?, name: string): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.ScaleType = Enum.ScaleType.Fit
	if name == "robux" then
		image.Image = ROBUX
	else
		image.Image = SHEET
		image.ImageRectOffset = (CELLS[name] or CELLS.coin) * CELL
		image.ImageRectSize = Vector2.new(CELL, CELL)
	end
	image.Parent = parent
	return image
end

return ShopArt
