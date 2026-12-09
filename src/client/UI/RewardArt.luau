--!strict
-- Icons for the rewards popup (FREE tile / Daily Rewards pill): 3D renders from
-- assets/ui/reward-icons.blend (script: assets/ui/reward_icons.py), packed into
-- assets/ui/rewards-icons.png (4 x 3 cells of 256 px) and uploaded as one image.
-- To change an icon: edit the script, re-render, upload the sheet and update SHEET.
local SHEET = "rbxassetid://86486999051797"
local CELL = 256

local ORDER = {
	"calendar",
	"group",
	"clock",
	"stopwatch",
	"padlock",
	"bell",
	"like", -- mascot giving a thumbs-up
	"join", -- mascot cheering
	"chestcash", -- chest with cash stacks (group reward)
	"cash",
	"cash2", -- two cash stacks
	"goldchest",
}
local CELLS: { [string]: Vector2 } = {}
for i, name in ORDER do
	CELLS[name] = Vector2.new((i - 1) % 4, (i - 1) // 4)
end

local RewardArt = {}

function RewardArt.Image(parent: Instance?, name: string): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = SHEET
	image.ImageRectOffset = (CELLS[name] or CELLS.cash) * CELL
	image.ImageRectSize = Vector2.new(CELL, CELL)
	image.ScaleType = Enum.ScaleType.Fit
	image.Parent = parent
	return image
end

return RewardArt
