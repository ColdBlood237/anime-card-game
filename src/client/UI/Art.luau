--!strict
-- The UI art sheet: 3D icons rendered in Blender (source: assets/ui/ui-art.blend), packed
-- into assets/ui/ui-sheet.png (4 x 3 cells of 256 px) and uploaded as one Roblox image.
-- To change an icon: edit the .blend, re-render, re-pack the sheet, upload it and update SHEET.

local SHEET = "rbxassetid://116426301127887"
local CELL = 256

local CELLS: { [string]: Vector2 } = {
	vs = Vector2.new(0, 0),
	strength = Vector2.new(1, 0),
	speed = Vector2.new(2, 0),
	durability = Vector2.new(3, 0),
	ability = Vector2.new(0, 1),
	iq = Vector2.new(1, 1),
	crown = Vector2.new(2, 1),
	trophy = Vector2.new(3, 1),
	tierS = Vector2.new(0, 2),
	tierA = Vector2.new(1, 2),
	tierB = Vector2.new(2, 2),
	tierC = Vector2.new(3, 2),
}

local Art = {}

-- Names: vs, crown, trophy, a category id (strength, speed, durability, ability, iq) or
-- "tier" .. tier (tierS, tierA, tierB, tierC). The image keeps its square shape.
function Art.Image(parent: Instance?, name: string): ImageLabel
	local cell = CELLS[name] or CELLS.tierC
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = SHEET
	image.ImageRectOffset = cell * CELL
	image.ImageRectSize = Vector2.new(CELL, CELL)
	image.ScaleType = Enum.ScaleType.Fit
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = image
	image.Parent = parent
	return image
end

return Art
