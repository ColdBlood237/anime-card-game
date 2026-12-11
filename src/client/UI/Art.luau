--!strict
-- The UI art sheet: 3D icons rendered in Blender (source: assets/ui/ui-art.blend), packed
-- into assets/ui/ui-sheet.png (4 x 3 cells of 256 px) and uploaded as one Roblox image.
-- To change an icon: edit the .blend, re-render, re-pack the sheet, upload it and update SHEET.

local SHEET = "rbxassetid://116426301127887"
local CELL = 256
local WINNER_SHEET = "rbxassetid://83904307206377" -- assets/ui/winner-avatar-art.png

local CELLS: { [string]: Vector2 } = {
	vs = Vector2.new(0, 0),
	strength = Vector2.new(1, 0),
	speed = Vector2.new(2, 0),
	durability = Vector2.new(3, 0),
	ability = Vector2.new(0, 1),
	iq = Vector2.new(1, 1),
	crown = Vector2.new(2, 1),
	trophy = Vector2.new(3, 1),
}

local WINNER_CELLS: { [string]: Vector2 } = {
	gradeS = Vector2.new(0, 0),
	gradeA = Vector2.new(1, 0),
	gradeB = Vector2.new(2, 0),
	gradeC = Vector2.new(3, 0),
	crownWinner = Vector2.new(0, 1),
}

local Art = {}

-- Names: vs, crown, trophy, a category id, or a finished build's grade badge.
function Art.Image(parent: Instance?, name: string): ImageLabel
	local winnerCell = WINNER_CELLS[name]
	local cell = winnerCell or CELLS[name] or CELLS.vs
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = if winnerCell then WINNER_SHEET else SHEET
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
