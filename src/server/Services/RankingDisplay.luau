--!strict
local RankingDisplay = {}

type Entry = { userId: number, name: string, score: number }
type Row = { avatar: ImageLabel, playerName: TextLabel, score: TextLabel }

local navy = Color3.fromHex("0B1640")
local ranks = {
	Color3.fromHex("FFD21F"),
	Color3.fromHex("BDE7FF"),
	Color3.fromHex("FFAE73"),
	Color3.fromHex("93A8DB"),
	Color3.fromHex("93A8DB"),
}

local function label(parent: Instance, value: string, x: number, width: number, color: Color3): TextLabel
	local gui = Instance.new("TextLabel")
	gui.BackgroundTransparency = 1
	gui.Position = UDim2.fromScale(x, 0)
	gui.Size = UDim2.fromScale(width, 1)
	gui.Text = value
	gui.TextColor3 = color
	gui.Font = Enum.Font.GothamBlack
	gui.TextScaled = true
	gui.TextTruncate = Enum.TextTruncate.AtEnd
	gui.Parent = parent
	return gui
end

function RankingDisplay.Create(panel: BasePart, title: string, key: string): ({ Entry }?) -> ()
	local surface = Instance.new("SurfaceGui")
	surface.Name = "LiveRankings"
	surface.Face = Enum.NormalId.Back
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(640, 450)
	surface.LightInfluence = 0
	surface.MaxDistance = 70
	surface.Parent = panel

	local header = Instance.new("Frame")
	header.Position = UDim2.fromOffset(18, 18)
	header.Size = UDim2.fromOffset(604, 80)
	header.BackgroundColor3 = (panel:GetAttribute("RankColor") :: Color3?) or Color3.fromHex("4FA3FF")
	header.Parent = surface
	local heading = label(header, title, 0.06, 0.88, navy)
	heading.Font = Enum.Font.FredokaOne

	local rows: { Row } = {}
	for i, color in ranks do
		local row = Instance.new("Frame")
		row.Position = UDim2.fromOffset(18, 111 + (i - 1) * 65)
		row.Size = UDim2.fromOffset(604, 58)
		row.BackgroundColor3 = navy
		row.Parent = surface
		label(row, tostring(i), 0.01, 0.10, color)
		local avatar = Instance.new("ImageLabel")
		avatar.BackgroundTransparency = 1
		avatar.Position = UDim2.fromOffset(75, 4)
		avatar.Size = UDim2.fromOffset(50, 50)
		avatar.Parent = row
		local playerName = label(row, "", 0.23, 0.49, Color3.new(1, 1, 1))
		playerName.TextXAlignment = Enum.TextXAlignment.Left
		local score = label(row, "", 0.74, 0.23, color)
		score.TextXAlignment = Enum.TextXAlignment.Right
		rows[i] = { avatar = avatar, playerName = playerName, score = score }
	end

	return function(entries: { Entry }?)
		for i, row in rows do
			local entry = entries and entries[i]
			row.playerName.Text = if entry then entry.name else "—"
			row.score.Text = if not entry
				then "—"
				elseif key == "playtime" then math.floor(entry.score / 60) .. "m"
				elseif key == "cash" then "$" .. tostring(entry.score)
				else tostring(entry.score)
			row.avatar.Image = if entry and entry.userId > 0
				then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", entry.userId)
				else ""
		end
	end
end

return RankingDisplay
