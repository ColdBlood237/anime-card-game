--!strict
-- Draws the rows of each world leaderboard (LeaderboardService builds the monuments and
-- publishes the live rankings in ReplicatedStorage.Leaderboards). Each board is a
-- SurfaceGui in this player's PlayerGui, adorned to the monument's panel, so its list can
-- scroll with the mouse wheel or a touch drag to reach ranks below the visible rows.
--
-- Row: rank (medal for the top three, "#4" below), Roblox headshot, display name (wraps
-- to two lines before it shrinks, so the row keeps its size), right-aligned score.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Leaderboards = require(ReplicatedStorage.Shared.Leaderboards)
local Art = require(script.Parent.Parent.UI.Art)
local OfferSlot = require(script.Parent.Parent.UI.OfferSlot)
local Style = require(script.Parent.Parent.UI.Style)

local me = Players.LocalPlayer
local NAVY = Style.Colors.navy
-- Use fixed pixel heights at 60 px/stud so taller panels expose more rows at the same size.
local HEADER = 92
local ROW = 60
local GAP = 6
local SCORE_WIDTH = 104

-- Row colours: gold, silver-blue, bronze, then blue-grey.
local PLACES = {
	{ Color3.fromRGB(255, 214, 80), Color3.fromRGB(214, 150, 24) },
	{ Color3.fromRGB(206, 224, 250), Color3.fromRGB(130, 156, 204) },
	{ Color3.fromRGB(240, 150, 90), Color3.fromRGB(170, 82, 40) },
}
local OTHER = { Color3.fromRGB(150, 168, 214), Color3.fromRGB(104, 122, 172) }
local MEDALS = {
	{ Color3.fromRGB(255, 236, 120), Color3.fromRGB(230, 160, 20) },
	{ Color3.fromRGB(240, 246, 255), Color3.fromRGB(150, 170, 200) },
	{ Color3.fromRGB(255, 190, 130), Color3.fromRGB(180, 90, 40) },
}

local LeaderboardController = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function edge(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = NAVY
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function gradient(parent: Instance, colors: { Color3 })
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(colors[1], colors[2])
	g.Rotation = 90
	g.Parent = parent
end

local function icon(parent: Instance, key: string): GuiObject
	if key == "cash" or key == "flame" or key == "crown" or key == "trophy" then
		return OfferSlot.Image(parent, key)
	elseif key == "clock" then
		local clock = Style.Text(parent, "Clock", 48, Color3.new(1, 1, 1))
		clock.Text = "⏰"
		return clock
	end
	return Art.Image(parent, key)
end

-- A round medal with a blue ribbon and the place number.
local function medal(parent: Instance, place: number): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Medal"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(48, 50)
	holder.Parent = parent
	for _, side in { -1, 1 } do
		local ribbon = Instance.new("Frame")
		ribbon.AnchorPoint = Vector2.new(0.5, 0)
		ribbon.Position = UDim2.new(0.5, side * 7, 0, 0)
		ribbon.Size = UDim2.fromOffset(12, 24)
		ribbon.Rotation = side * -22
		ribbon.BackgroundColor3 = Color3.fromRGB(60, 140, 255)
		ribbon.BorderSizePixel = 0
		edge(ribbon, 2)
		ribbon.Parent = holder
	end
	local disc = Instance.new("Frame")
	disc.AnchorPoint = Vector2.new(0.5, 1)
	disc.Position = UDim2.fromScale(0.5, 1)
	disc.Size = UDim2.fromOffset(34, 34)
	disc.BackgroundColor3 = Color3.new(1, 1, 1)
	disc.BorderSizePixel = 0
	disc.ZIndex = 2
	corner(disc, 17)
	edge(disc, 3)
	gradient(disc, MEDALS[place])
	disc.Parent = holder
	local number = Style.Text(disc, "Place", 24, Color3.new(1, 1, 1))
	number.Size = UDim2.fromScale(1, 1)
	number.Text = tostring(place)
	number.ZIndex = 3
	return holder
end

local function row(list: Instance, key: string, place: number, entry: Leaderboards.Entry): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Row" .. place
	frame.LayoutOrder = place
	frame.Size = UDim2.new(1, -10, 0, ROW)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BorderSizePixel = 0
	corner(frame, 10)
	edge(frame, 3)
	gradient(frame, PLACES[place] or OTHER)
	frame.Parent = list

	-- Rank
	if place <= 3 then
		local m = medal(frame, place)
		m.Position = UDim2.fromOffset(6, 4)
	else
		local rank = Style.Text(frame, "Rank", 40, Color3.new(1, 1, 1))
		rank.Position = UDim2.fromOffset(4, 8)
		rank.Size = UDim2.fromOffset(56, ROW - 16)
		rank.Text = "#" .. place
	end
	-- Headshot
	local face = Instance.new("ImageLabel")
	face.Name = "Headshot"
	face.Position = UDim2.fromOffset(62, 7)
	face.Size = UDim2.fromOffset(46, 46)
	face.BackgroundColor3 = NAVY
	face.BackgroundTransparency = 0.4
	face.BorderSizePixel = 0
	face.Image = if entry.userId > 0
		then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", entry.userId)
		else ""
	corner(face, 10)
	face.Parent = frame
	-- Display name: up to two lines; only the text shrinks for very long names.
	local name = Style.Text(frame, "Name", 40, Color3.new(1, 1, 1))
	name.Position = UDim2.fromOffset(116, 4)
	name.Size = UDim2.new(1, -(116 + SCORE_WIDTH + 26), 1, -8) -- 16 px gap before the score
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextWrapped = true
	name.Text = entry.name
	local limit = name:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MinTextSize = 15
	end
	-- Score, right-aligned.
	local score = Style.Text(frame, "Score", 36, Color3.new(1, 1, 1))
	score.AnchorPoint = Vector2.new(1, 0)
	score.Position = UDim2.new(1, -10, 0, 8)
	score.Size = UDim2.new(0, SCORE_WIDTH, 1, -16)
	score.TextXAlignment = Enum.TextXAlignment.Right
	score.Text = Leaderboards.FormatScore(key, entry.score)
	return frame
end

local function buildBoard(panel: BasePart, board: Leaderboards.Board): (entries: { Leaderboards.Entry }) -> ()
	local surface = Instance.new("SurfaceGui")
	surface.Name = "Leaderboard_" .. board.key
	surface.Adornee = panel
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 60
	surface.LightInfluence = 0
	surface.MaxDistance = 90
	surface.ResetOnSpawn = false
	surface.Parent = me:WaitForChild("PlayerGui")

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Position = UDim2.fromOffset(10, 10)
	header.Size = UDim2.new(1, -20, 0, HEADER - 12)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	corner(header, 10)
	edge(header, 3)
	gradient(header, board.header)
	header.Parent = surface
	local art = icon(header, board.icon)
	art.AnchorPoint = Vector2.new(0, 0.5)
	art.Position = UDim2.new(0, 6, 0.5, 0)
	art.Size = UDim2.fromOffset(66, 66)
	art.ZIndex = 2
	local title = Style.Text(header, "Title", 60, Color3.new(1, 1, 1))
	title.Position = UDim2.fromOffset(74, 4)
	title.Size = UDim2.new(1, -82, 1, -8)
	title.Text = board.title
	local titleStroke = title:FindFirstChildOfClass("UIStroke")
	if titleStroke then
		titleStroke.Thickness = 4
	end

	local list = Instance.new("ScrollingFrame")
	list.Name = "Rows"
	list.Position = UDim2.fromOffset(10, HEADER + 4)
	list.Size = UDim2.new(1, -14, 1, -(HEADER + 14))
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Color3.fromRGB(190, 200, 230)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	list.Parent = surface
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingLeft = UDim.new(0, 2)
	pad.Parent = list

	local empty = Style.Text(surface, "Empty", 30, Color3.new(1, 1, 1))
	empty.Position = UDim2.fromOffset(24, HEADER + 70)
	empty.Size = UDim2.new(1, -48, 0, 120)
	empty.TextWrapped = true
	empty.Text = "No rankings yet.\nPlay a match to claim the top spot!"
	empty.Visible = false

	return function(entries: { Leaderboards.Entry })
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for place, entry in entries do
			row(list, board.key, place, entry)
		end
		empty.Visible = #entries == 0
	end
end

function LeaderboardController.Start()
	local data = ReplicatedStorage:WaitForChild("Leaderboards")
	local folder = workspace:WaitForChild("Leaderboards")
	for _, board in Leaderboards.Boards do
		local model = folder:WaitForChild("Board_" .. board.key)
		local panel = model:WaitForChild("Panel") :: BasePart
		local update = buildBoard(panel, board)
		local function refresh()
			local raw = data:GetAttribute(board.key)
			local ok, entries = pcall(HttpService.JSONDecode, HttpService, if type(raw) == "string" then raw else "[]")
			update(if ok and type(entries) == "table" then entries else {})
		end
		data:GetAttributeChangedSignal(board.key):Connect(refresh)
		refresh()
	end
end

return LeaderboardController
