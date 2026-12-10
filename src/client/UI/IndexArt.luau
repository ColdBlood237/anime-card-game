--!strict
-- Index art: the detail-panel tier frames, the orange padlock for uncollected cards and
-- the green check for completed sets. Rendered by assets/ui/index_frames.py from
-- assets/ui/index-frames.blend, packed into assets/ui/index-frames.png (4 x 4 cells of
-- 256 px) and uploaded as one image. Re-render, upload and update SHEET to change it.
--
-- Cells: frame_c, frame_b, lock, check, then six flame frames and six energy frames.
-- The S and A frames are flipbooks played ping-pong on the detail panel only.
local SHEET = "rbxassetid://86717991391219"
local CELL = 256

local ORDER = {
	"frame_c",
	"frame_b",
	"lock",
	"check",
	"flame_0",
	"flame_1",
	"flame_2",
	"flame_3",
	"flame_4",
	"flame_5",
	"energy_0",
	"energy_1",
	"energy_2",
	"energy_3",
	"energy_4",
	"energy_5",
}
local CELLS: { [string]: Vector2 } = {}
for i, name in ORDER do
	CELLS[name] = Vector2.new((i - 1) % 4, (i - 1) // 4)
end

local IndexArt = {}

-- Point an ImageLabel at one cell of the sheet.
function IndexArt.SetCell(image: ImageLabel, name: string)
	local cell = CELLS[name] or CELLS.frame_c
	image.ImageRectOffset = cell * CELL
	image.ImageRectSize = Vector2.new(CELL, CELL)
end

function IndexArt.Image(parent: Instance?, name: string): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = SHEET
	image.ScaleType = Enum.ScaleType.Fit
	IndexArt.SetCell(image, name)
	image.Parent = parent
	return image
end

-- The tier frames in play order. C and B are static; A and S ping-pong their six
-- rendered frames so the loop has no visible jump between the last and first.
function IndexArt.TierFrames(tier: string): { string }
	if tier ~= "A" and tier ~= "S" then
		return { if tier == "B" then "frame_b" else "frame_c" }
	end
	local prefix = if tier == "S" then "flame" else "energy"
	local frames = {}
	for i = 0, 5 do
		table.insert(frames, prefix .. "_" .. i)
	end
	for i = 4, 1, -1 do
		table.insert(frames, prefix .. "_" .. i)
	end
	return frames
end

return IndexArt
