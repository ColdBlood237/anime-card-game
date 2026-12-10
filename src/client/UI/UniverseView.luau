--!strict
-- Displays the server's allowed universes and the current vote.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local rect, frame = Theme.SetRect, Theme.MakeFrame
local C = Style.Colors
local NAVY = C.navy
local WHITE = C.white
local GOLD = C.yellow
local TINTS = {
	Color3.fromRGB(107, 73, 170),
	Color3.fromRGB(150, 72, 48),
	Color3.fromRGB(23, 126, 126),
	Color3.fromRGB(69, 68, 158),
	Color3.fromRGB(145, 86, 39),
	Color3.fromRGB(58, 126, 64),
	Color3.fromRGB(37, 111, 161),
	Color3.fromRGB(155, 57, 80),
	Color3.fromRGB(97, 48, 127),
	Color3.fromRGB(157, 111, 25),
	Color3.fromRGB(42, 95, 156),
}
local GAP = 10
local TITLE_SHEET = "rbxassetid://107089641941941"
local TITLE_RECT_SIZE = Vector2.new(288, 164)
-- The title sheet holds three 300 × 176 cells per row with a four-pixel inset.
local TITLE_SLOTS: { [string]: number } = {
	multiverse = 0,
	["anime:Attack on Titan"] = 1,
	["anime:Demon Slayer"] = 2,
	["anime:Jujutsu Kaisen"] = 3,
	["anime:My Hero Academia"] = 4,
	["anime:Hunter x Hunter"] = 5,
	["anime:One Punch Man"] = 6,
	onepiece = 7,
	["anime:Tokyo Ghoul"] = 8,
	["anime:Fullmetal Alchemist: Brotherhood"] = 9,
	["anime:Sword Art Online"] = 10,
}

type Option = { id: string, name: string, cardCount: number }
export type VoteState = {
	options: { Option },
	players: { { userId: number, vote: string? } },
	endsAt: number,
	defaultUniverseId: string?,
}
export type ResultState = { universeId: string, universeName: string, wasTie: boolean, noVotes: boolean }
export type View = { root: Frame, ShowVote: (VoteState, () -> boolean) -> (), ShowResult: (ResultState) -> () }
type Tile = { button: TextButton, pick: TextLabel, stroke: UIStroke, title: string, selected: boolean }

local UniverseView = {}

local function label(parent: Instance, name: string, color: Color3, size: number): TextLabel
	return Style.Text(parent, name, size, color, if size >= 20 then Style.TitleFont else Style.LabelFont)
end

local function addTitleArtwork(button: TextButton, index: number, highContrast: boolean)
	local art = Instance.new("ImageLabel")
	art.Name = "TitleArtwork"
	art.BackgroundTransparency = 1
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.42)
	art.Size = UDim2.fromScale(0.94, if highContrast then 0.83 else 0.76)
	art.ImageRectOffset = Vector2.new(4 + (index % 3) * 300, 4 + math.floor(index / 3) * 176)
	art.ImageRectSize = TITLE_RECT_SIZE
	art.ScaleType = Enum.ScaleType.Stretch
	art.ZIndex = 2

	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = TITLE_RECT_SIZE.X / TITLE_RECT_SIZE.Y
	ratio.AspectType = Enum.AspectType.FitWithinMaxSize
	ratio.Parent = art

	art.Image = TITLE_SHEET

	-- Light plate behind the logo, so dark logos stay readable on every tile colour.
	local plate = Instance.new("Frame")
	plate.Name = "LogoPlate"
	plate.BackgroundColor3 = WHITE
	plate.BackgroundTransparency = if highContrast then 0 else 0.1
	plate.BorderSizePixel = 0
	plate.AnchorPoint = Vector2.new(0.5, 0.5)
	plate.Position = UDim2.fromScale(0.5, 0.4)
	plate.Size = UDim2.fromScale(0.9, 0.66)
	plate.ZIndex = 1
	Theme.AddCorner(plate, 8)
	plate.Parent = button
	art.Parent = button
end

local function createTile(parent: Instance, option: Option, index: number, onVote: (string) -> ()): Tile
	local tint = TINTS[(index - 1) % #TINTS + 1]
	local b = Instance.new("TextButton")
	b.Name = option.id
	b.Text = ""
	b.BackgroundColor3 = WHITE
	b.BorderSizePixel = 0
	b.LayoutOrder = index
	b.AutoButtonColor = false
	Theme.AddCorner(b, 12)
	local outline = Theme.AddStroke(b, 3, NAVY)
	local fill = Instance.new("UIGradient")
	fill.Rotation = 90
	fill.Color = ColorSequence.new(tint:Lerp(WHITE, 0.25), tint:Lerp(NAVY, 0.25))
	fill.Parent = b
	local scale = Instance.new("UIScale")
	scale.Parent = b
	b.Parent = parent

	local slot = TITLE_SLOTS[option.id]
	if slot then
		addTitleArtwork(b, slot, option.id == "anime:Jujutsu Kaisen")
	end
	local pick = label(b, "Votes", GOLD, 14)
	pick.ZIndex = 3
	pick.Position = UDim2.fromScale(0.04, 0.76)
	pick.Size = UDim2.fromScale(0.92, 0.2)
	b.Activated:Connect(function()
		if b.Interactable then
			onVote(option.id)
		end
	end)
	return { button = b, pick = pick, stroke = outline, title = option.name, selected = false }
end

function UniverseView.new(parent: Instance, onVote: (string) -> ()): View
	local root = frame(parent, "UniverseSelection", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	local title = label(root, "Heading", WHITE, 56)
	title.Text = "PICK A UNIVERSE!"

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "UniverseGrid"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarImageColor3 = GOLD
	scroll.Parent = root
	local grid = Instance.new("UIGridLayout")
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.CellPadding = UDim2.fromOffset(GAP, GAP)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	local insets = Instance.new("UIPadding")
	insets.PaddingTop = UDim.new(0, 3)
	insets.PaddingBottom = UDim.new(0, 3)
	insets.Parent = scroll
	local track = Style.Panel(root, "VoteTimer", NAVY, nil, 13)
	track.ClipsDescendants = true
	local fill = frame(track, "TimeRemaining", GOLD, 13)
	local seconds = label(track, "Seconds", WHITE, 18)
	seconds.Size = UDim2.fromScale(1, 1)
	seconds.ZIndex = 2
	local footer = label(root, "VoteStatus", WHITE, 25)
	local result = Style.Panel(root, "Result", C.blueLight, C.blue, 18)
	local resultName = label(result, "SelectedUniverse", GOLD, 52)
	resultName.TextWrapped = true
	local detail = label(result, "Message", WHITE, 22)
	detail.TextWrapped = true

	local tiles: { [string]: Tile } = {}
	local count = 0
	local deadline: number? = nil
	local showingResult = false

	local function layout()
		local v = root.AbsoluteSize
		if v.X < 1 or v.Y < 1 then
			return
		end
		local wide = v.X >= 900
		local width = if wide then math.min(v.X * 0.71, 1050) else math.min(v.X - 26, 740)
		local x = (v.X - width) / 2
		local short = v.Y < 390
		local top = if short then 12 else math.clamp(v.Y * 0.095, 26, 64)
		local titleH = if short then 35 else 56
		local gridY = top + titleH + (if short then 17 else 34)
		rect(title, x - 4, top + 10, width + 8, titleH)

		local columns = if wide then 6 elseif v.X >= 600 then 4 elseif v.X >= 440 then 3 else 2
		local rows = math.ceil(count / columns)
		local tileH = if short then 55 else math.clamp(width / columns * 0.72, 70, 100)
		local canvas = math.max(0, rows * (tileH + GAP) - GAP + 6)
		local available = math.max(tileH, v.Y - gridY - (if short then 55 else 78))
		local visible = math.min(canvas, available)
		local bar = if canvas > visible then 5 else 0
		scroll.ScrollBarThickness = bar
		grid.FillDirectionMaxCells = columns
		grid.CellSize = UDim2.fromOffset(math.floor((width - bar - (columns - 1) * GAP) / columns), tileH)
		scroll.CanvasSize = UDim2.fromOffset(0, canvas)
		rect(scroll, x, gridY, width, visible)
		local trackW = math.min(width * 0.67, 420)
		rect(track, (v.X - trackW) / 2, gridY + visible + 7, trackW, if short then 19 else 23)
		rect(footer, x, gridY + visible + (if short then 29 else 35), width, if short then 22 else 27)

		local resultW = math.min(width, 580)
		rect(result, (v.X - resultW) / 2, gridY, resultW, 145)
		rect(resultName, 12, 10, resultW - 24, 72)
		rect(detail, 12, 88, resultW - 24, 42)
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

	local function mode(isResult: boolean)
		showingResult = isResult
		title.Text = if showingResult then "UNIVERSE CHOSEN!" else "PICK A UNIVERSE!"
		scroll.Visible = not showingResult
		track.Visible = not showingResult
		footer.Visible = not showingResult
		result.Visible = showingResult
		layout()
	end

	local view = {} :: View
	view.root = root
	function view.ShowVote(state: VoteState, isCurrent: () -> boolean)
		if deadline ~= state.endsAt then
			deadline = state.endsAt
			for _, t in tiles do
				t.button:Destroy()
			end
			table.clear(tiles)
			for i, option in state.options do
				tiles[option.id] = createTile(scroll, option, i, onVote)
			end
			count = #state.options
			scroll.CanvasPosition = Vector2.zero
		end
		mode(false)
		local mine: string? = nil
		local counts: { [string]: number } = {}
		for _, v in state.players do
			if v.vote then
				counts[v.vote] = (counts[v.vote] or 0) + 1
				if v.userId == player.UserId then
					mine = v.vote
				end
			end
		end
		local selected = mine or state.defaultUniverseId or "multiverse"
		local chosen = tiles[selected]
		footer.Text = if mine and chosen then "Your pick: " .. chosen.title else "Tap a universe to vote!"
		for id, t in tiles do
			local votes = counts[id] or 0
			local isSelected = id == selected
			t.stroke.Color = if isSelected then GOLD else NAVY
			t.stroke.Thickness = if isSelected then 5 else 3
			if isSelected and not t.selected then
				Style.Pop(t.button)
			end
			t.selected = isSelected
			t.pick.Text = if id == selected
				then (if mine then "YOUR PICK" else "DEFAULT PICK")
				elseif votes > 0 then tostring(votes) .. (if votes == 1 then " VOTE" else " VOTES")
				else ""
		end
		local function redraw(): boolean
			local left = math.max(0, state.endsAt - workspace:GetServerTimeNow())
			fill.Size = UDim2.fromScale(math.clamp(left / Config.UniverseVoteSeconds, 0, 1), 1)
			fill.BackgroundColor3 = if left <= 3 then C.red else GOLD
			seconds.Text = tostring(math.ceil(left)) .. "s"
			if left <= 0 then
				for _, t in tiles do
					t.button.Interactable = false
				end
			end
			return left > 0
		end
		local open = redraw()
		for _, t in tiles do
			t.button.Interactable = open
		end
		if open then
			task.spawn(function()
				while isCurrent() do
					task.wait(0.1)
					if not isCurrent() or not redraw() then
						return
					end
				end
			end)
		end
	end

	function view.ShowResult(state: ResultState)
		mode(true)
		Style.Pop(result)
		resultName.Text = string.upper(state.universeName)
		detail.Text = if state.noVotes
			then "Multiverse by default"
			elseif state.wasTie then "Selected from the tied universes"
			else "Get ready to bid!"
	end
	return view
end

-- The badge art, reused by the card index's series emblems.
UniverseView.TitleSheet = TITLE_SHEET
UniverseView.TitleSlots = TITLE_SLOTS
UniverseView.TitleRectSize = TITLE_RECT_SIZE

return UniverseView
