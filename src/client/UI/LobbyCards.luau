--!strict
local CardView = require(script.Parent.CardView)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

local C = Style.Colors
local LobbyCards = {}

type Entry = {
	title: string,
	detail: string,
	accent: Color3,
	image: ((Instance) -> ImageLabel)?,
	action: string?,
	onAction: (() -> ())?,
}

function LobbyCards.Entry(parent: Instance, options: Entry): (Frame, TextLabel)
	local row = Style.Panel(parent, "Entry", C.navy:Lerp(options.accent, 0.26), C.navy, 10)
	row.LayoutOrder = #parent:GetChildren()
	row.Size = UDim2.new(1, -6, 0, 76)
	local left = 12
	if options.image then
		local art = options.image(row)
		art.Position = UDim2.fromOffset(8, 10)
		art.Size = UDim2.fromOffset(54, 54)
		left = 70
	end
	local hasAction = options.action ~= nil
	local captionWidth = if hasAction then 0.73 else 1
	local heading = Style.Text(row, "Heading", 25, options.accent:Lerp(C.white, 0.18), nil, Enum.TextXAlignment.Left)
	heading.Text = options.title
	heading.Position = UDim2.fromOffset(left, 8)
	heading.Size = UDim2.new(captionWidth, -left - 8, 0, 29)
	local detail = Style.Text(row, "Detail", 15, C.white, Style.LabelFont, Enum.TextXAlignment.Left)
	detail.Text = options.detail
	detail.TextWrapped = true
	detail.Position = UDim2.fromOffset(left, 39)
	detail.Size = UDim2.new(captionWidth, -left - 8, 0, 27)
	local action, callback = options.action, options.onAction
	if action then
		local control = Style.Button(row, "Action", action, "yellow", callback or function() end)
		control.button.Position = UDim2.new(0.73, 0, 0, 15)
		control.button.Size = UDim2.new(0.27, -6, 0, 46)
		Style.SetEnabled(control, callback ~= nil)
	end
	return row, detail
end

function LobbyCards.Section(parent: Instance, name: string, tint: Color3): TextLabel
	local title = Style.Text(parent, "Section", 21, tint, nil, Enum.TextXAlignment.Left)
	title.LayoutOrder = #parent:GetChildren()
	title.Size = UDim2.new(1, -8, 0, 32)
	title.Text = "  " .. name
	return title
end

function LobbyCards.Series(parent: Instance, series: string, cards: { CardView.CardInfo })
	LobbyCards.Section(parent, string.upper(series) .. "  ·  " .. #cards, C.blueLight)
	local group = Theme.MakeFrame(parent, "SeriesCards", nil, 0)
	group.LayoutOrder = #parent:GetChildren()
	group.Size = UDim2.new(1, -8, 0, 0)
	group.AutomaticSize = Enum.AutomaticSize.Y
	local grid = Instance.new("UIGridLayout")
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(6, 7)
	grid.Parent = group
	local function layout()
		local width = group.AbsoluteSize.X
		local columns = math.clamp(math.floor((width + 6) / 110), 2, 6)
		local cell = math.max(1, math.floor((width - 6 * (columns - 1)) / columns))
		grid.FillDirectionMaxCells = columns
		grid.CellSize = UDim2.fromOffset(cell, math.clamp(math.floor(cell * 1.12), 92, 136))
	end
	group:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
	for i, card in cards do
		local color = CardView.GetTierColor(card.tier)
		local tile = Style.Panel(group, "IndexCard", C.navy:Lerp(color, 0.42), C.navy, 8)
		tile.LayoutOrder = i
		local face = CardView.CreatePortrait(card)
		face.AnchorPoint = Vector2.new(0.5, 0)
		face.Position = UDim2.new(0.5, 0, 0, 5)
		face.Size = UDim2.fromScale(0.66, 0.68)
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = 1
		aspect.Parent = face
		face.Parent = tile
		local tier = Style.Text(tile, "Tier", 18, color)
		tier.Position = UDim2.new(1, -27, 0, 4)
		tier.Size = UDim2.fromOffset(24, 22)
		tier.Text = card.tier
		local name = Style.Text(tile, "Name", 16, C.white, Style.LabelFont)
		name.Position = UDim2.new(0, 4, 0.72, 0)
		name.Size = UDim2.new(1, -8, 0.24, 0)
		name.Text = card.name
		name.TextWrapped = true
	end
end

return LobbyCards
