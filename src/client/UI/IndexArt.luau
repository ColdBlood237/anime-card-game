--!strict
-- Index collection icons. Card frames now come from the shared RarityCard.
local SHEET = "rbxassetid://86717991391219"
local CELL = 256
local OFFSETS = { lock = Vector2.new(CELL * 2, 0), check = Vector2.new(CELL * 3, 0) }

local IndexArt = {}

function IndexArt.Image(parent: Instance?, name: "lock" | "check"): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = SHEET
	image.ImageRectOffset = OFFSETS[name]
	image.ImageRectSize = Vector2.new(CELL, CELL)
	image.ScaleType = Enum.ScaleType.Fit
	image.Parent = parent
	return image
end

return IndexArt
