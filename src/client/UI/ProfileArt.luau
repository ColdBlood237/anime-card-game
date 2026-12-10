--!strict
-- Original Blender atlas from assets/ui/profile_icons.py.
local CELL = 192
local SHEET = "rbxassetid://84720606161384"
local CELLS = {
	target = 0,
	controller = 1,
	bolt = 2,
	star = 3,
	castle = 4,
	scroll = 5,
	tag = 6,
	cards = 7,
	medal1 = 8,
	medal2 = 9,
	medal3 = 10,
	silhouette = 12,
} :: { [string]: number }

local ProfileArt = {}

function ProfileArt.Image(parent: Instance, name: string): ImageLabel
	local cell = CELLS[name]
	local icon = Instance.new("ImageLabel")
	icon.Name = name
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = SHEET
	icon.ImageRectSize = Vector2.new(CELL, CELL)
	icon.ImageRectOffset = Vector2.new(cell % 4, cell // 4) * CELL
	icon.Parent = parent
	return icon
end

return ProfileArt
