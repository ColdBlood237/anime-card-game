--!strict
-- Displays the server's allowed universes and the current vote.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local rect, frame = Theme.SetRect, Theme.MakeFrame
local INK = Color3.fromHex("14141F")
local NAVY = Color3.fromHex("1B2340")
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromHex("FFD21F")
local PICK_GREEN = Color3.fromHex("77F488")
local DEFAULT_OUTLINE = Color3.fromHex("7A729B")
local TEXT = Color3.fromHex("E6E6EE")
local TILE_RATIO = 1.38
local TILE_MIN_HEIGHT = 44
local QUIT_SPACE = 54 -- Clear the match's persistent Quit control below the verse UI.
local TAG_HEIGHT = 18
local GHOST_FADE_SECONDS = 0.12
local LOGO_DELAY = 0.7
local LOGO_POP_SECONDS = 0.22
local GREEN_FILL = ColorSequence.new(Color3.fromHex("5BE35B"), Color3.fromHex("32B832"))
local RED_FILL = ColorSequence.new(Color3.fromHex("FF6969"), Color3.fromHex("FF3B3B"))
local LIGHT_BURST = "rbxassetid://105388256614914" -- assets/ui/verse-light-burst.png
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
-- Public Creator Store wordmarks for the franchise vote tiles.
local TITLE_IMAGES: { [string]: string } = {
	["anime:Dragon Ball"] = "rbxthumb://type=Asset&id=84891464770777&w=420&h=420",
	["anime:Naruto"] = "rbxthumb://type=Asset&id=32488877&w=420&h=420",
	["anime:Bleach"] = "rbxthumb://type=Asset&id=7453188091&w=420&h=420",
}
local TITLE_TINTS: { [string]: Color3 } = {
	multiverse = Color3.fromHex("492683"),
	["anime:Attack on Titan"] = Color3.fromHex("50412D"),
	["anime:Demon Slayer"] = Color3.fromHex("1D4856"),
	["anime:Jujutsu Kaisen"] = Color3.fromHex("293452"),
	["anime:My Hero Academia"] = Color3.fromHex("255939"),
	["anime:Hunter x Hunter"] = Color3.fromHex("4C641F"),
	["anime:One Punch Man"] = Color3.fromHex("65501A"),
	onepiece = Color3.fromHex("622A27"),
	["anime:Dragon Ball"] = Color3.fromHex("8B471D"),
	["anime:Naruto"] = Color3.fromHex("A54A21"),
	["anime:Bleach"] = Color3.fromHex("213C66"),
}

type Option = { id: string, name: string }
type Voter = { userId: number, name: string, vote: string? }
export type VoteState = {
	options: { Option },
	players: { Voter },
	endsAt: number,
	defaultUniverseId: string?,
}
export type ResultState = {
	universeId: string,
	universeName: string,
	auctionStartsAt: number,
	wasTie: boolean,
	noVotes: boolean,
	players: { Voter },
}
export type View = {
	root: Frame,
	ShowVote: (VoteState, () -> boolean) -> (),
	ShowResult: (ResultState, () -> boolean) -> (),
}
type Tile = {
	button: TextButton,
	pop: Frame,
	visual: Frame,
	gradient: UIGradient,
	artwork: ImageLabel | TextLabel,
	burst: ImageLabel,
	tag: TextLabel,
	stroke: UIStroke,
	title: string,
	selected: boolean,
	setOpen: (boolean) -> (),
}

local UniverseView = {}

local function reduced(): boolean
	return player:GetAttribute("ReduceArenaEffects") == true
end

local function outlinedText(parent: Instance, name: string, size: number, font: Enum.Font, thickness: number): TextLabel
	local label = Style.Text(parent, name, size, TEXT, font)
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = INK
		stroke.Thickness = thickness
	end
	return label
end

local function tileColors(universeId: string, selected: boolean): ColorSequence
	local tint = TITLE_TINTS[universeId] or NAVY
	if selected then
		tint = tint:Lerp(Color3.fromHex("226E35"), 0.4)
	end
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, tint:Lerp(INK, 0.34)),
		ColorSequenceKeypoint.new(0.48, tint),
		ColorSequenceKeypoint.new(1, tint:Lerp(INK, 0.62)),
	})
end

local function paintTile(tile: Frame, universeId: string): UIGradient
	tile.BackgroundTransparency = 0.07
	tile.BackgroundColor3 = WHITE
	Theme.AddCorner(tile, 10)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = tileColors(universeId, false)
	gradient.Parent = tile
	return gradient
end

local function centeredImage(parent: Instance, name: string, width: number, height: number, zIndex: number): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(width, height)
	image.ZIndex = zIndex
	image.Parent = parent
	return image
end

function UniverseView.SetTitleImage(image: ImageLabel, id: string): boolean
	local art = TITLE_IMAGES[id]
	if art then
		image.Image = art
		image.ImageRectOffset = Vector2.zero
		image.ImageRectSize = Vector2.zero
		image.ScaleType = Enum.ScaleType.Fit
		return true
	end

	local slot = TITLE_SLOTS[id]
	if slot == nil then
		image.Image = ""
		return false
	end
	image.Image = TITLE_SHEET
	image.ImageRectOffset = Vector2.new(4 + (slot % 3) * 300, 4 + math.floor(slot / 3) * 176)
	image.ImageRectSize = TITLE_RECT_SIZE
	image.ScaleType = Enum.ScaleType.Stretch
	return true
end

local function addTitleArtwork(
	parent: Frame,
	id: string,
	name: string,
	width: number,
	height: number,
	zIndex: number
): ImageLabel | TextLabel
	local logo = centeredImage(parent, "TitleArtwork", width, height, zIndex)
	if UniverseView.SetTitleImage(logo, id) then
		if TITLE_SLOTS[id] ~= nil then
			local aspect = Instance.new("UIAspectRatioConstraint")
			aspect.AspectRatio = TITLE_RECT_SIZE.X / TITLE_RECT_SIZE.Y
			aspect.AspectType = Enum.AspectType.FitWithinMaxSize
			aspect.Parent = logo
		end
		return logo
	end
	logo:Destroy()
	local fallback = outlinedText(parent, "TitleArtwork", 50, Style.LabelFont, 3)
	fallback.AnchorPoint = Vector2.new(0.5, 0.5)
	fallback.Position = UDim2.fromScale(0.5, 0.5)
	fallback.Size = UDim2.fromScale(width, height)
	fallback.Text = name
	fallback.TextWrapped = true
	fallback.ZIndex = zIndex
	return fallback
end

local function addBurst(parent: Frame, id: string, zIndex: number): ImageLabel
	local burst = centeredImage(parent, "LightBurst", 0.92, 0.98, zIndex)
	burst.Image = LIGHT_BURST
	burst.ScaleType = Enum.ScaleType.Fit
	burst.ImageTransparency = if id == "anime:Jujutsu Kaisen" then 0.03 else 0.13
	return burst
end

local function createTile(parent: Instance, option: Option, index: number, onVote: (string) -> ()): Tile
	local button = Instance.new("TextButton")
	button.Name = option.id
	button.Text = ""
	button.BackgroundTransparency = 1
	button.AutoButtonColor = false
	button.LayoutOrder = index
	button.Parent = parent

	local pop = frame(button, "Pop", nil, 0)
	pop.Size = UDim2.fromScale(1, 1)
	local visual = frame(pop, "Visual", nil, 0)
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.Position = UDim2.fromScale(0.5, 0.5)
	visual.Size = UDim2.fromScale(1, 1)
	local gradient = paintTile(visual, option.id)
	local outline = Theme.AddStroke(visual, 3, INK)
	local burst = addBurst(visual, option.id, 2)
	local artwork = addTitleArtwork(visual, option.id, option.name, 0.88, 0.7, 3)

	local tag = Style.Text(visual, "VoterTag", 13, WHITE, Style.LabelFont)
	tag.BackgroundTransparency = 0
	tag.BackgroundColor3 = Color3.fromHex("111114")
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Position = UDim2.new(0.5, 0, 1, -3)
	tag.Size = UDim2.new(0.76, 0, 0, TAG_HEIGHT)
	tag.ZIndex = 4
	tag.Visible = false
	Theme.AddCorner(tag, 4)
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	local baseTransparency = burst.ImageTransparency
	local hovering = false
	local pressing = false
	local scaleTween: Tween? = nil
	local burstTween: Tween? = nil

	local function updateFeedback()
		if scaleTween then
			scaleTween:Cancel()
		end
		if burstTween then
			burstTween:Cancel()
		end
		local active = button.Interactable and not reduced()
		local target = if active and pressing then 0.94 elseif active and hovering then 1.05 else 1
		local transparency = if active and (hovering or pressing) then 0 else baseTransparency
		if active then
			local nextScale = TweenService:Create(scale, TweenInfo.new(0.1), { Scale = target })
			local nextBurst = TweenService:Create(burst, TweenInfo.new(0.1), { ImageTransparency = transparency })
			scaleTween, burstTween = nextScale, nextBurst
			nextScale:Play()
			nextBurst:Play()
		else
			scale.Scale = target
			burst.ImageTransparency = transparency
		end
	end

	button.MouseEnter:Connect(function()
		hovering = true
		updateFeedback()
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		pressing = false
		updateFeedback()
	end)
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	button.InputBegan:Connect(function(input)
		if isPress(input) and button.Interactable then
			pressing = true
			updateFeedback()
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPress(input) then
			pressing = false
			updateFeedback()
		end
	end)
	button.Activated:Connect(function()
		if button.Interactable then
			onVote(option.id)
		end
	end)

	return {
		button = button,
		pop = pop,
		visual = visual,
		gradient = gradient,
		artwork = artwork,
		burst = burst,
		tag = tag,
		stroke = outline,
		title = option.name,
		selected = false,
		setOpen = function(open: boolean)
			if button.Interactable == open then
				return
			end
			button.Interactable = open
			button.Selectable = open
			if not open then
				hovering, pressing = false, false
			end
			updateFeedback()
		end,
	}
end

local function ghostTile(tile: Tile, animate: boolean)
	tile.burst.Visible = false
	tile.tag.Visible = false
	local artwork = tile.artwork
	if artwork:IsA("TextLabel") then
		local stroke = artwork:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = 0.85
		end
	end
	if animate then
		local fade = TweenInfo.new(GHOST_FADE_SECONDS)
		TweenService:Create(tile.visual, fade, { BackgroundTransparency = 0.85 }):Play()
		TweenService:Create(tile.stroke, fade, { Color = INK, Transparency = 0.5, Thickness = 1 }):Play()
		local properties = if artwork:IsA("ImageLabel")
			then { ImageTransparency = 0.85 }
			else { TextTransparency = 0.85 }
		TweenService:Create(artwork, fade, properties):Play()
	else
		tile.visual.BackgroundTransparency = 0.85
		tile.stroke.Color = INK
		tile.stroke.Transparency = 0.5
		tile.stroke.Thickness = 1
		if artwork:IsA("ImageLabel") then
			artwork.ImageTransparency = 0.85
		else
			artwork.TextTransparency = 0.85
		end
	end
end

local function recoverOptions(state: ResultState): { Option }
	local roster = ReplicatedStorage:FindFirstChild("PublicCardIndex")
	local cards = if roster then roster:GetChildren() else {}
	local expected = if roster then roster:GetAttribute("CardCount") else nil
	local counts: { [string]: number } = {}
	for _, card in cards do
		local series = card:GetAttribute("Series")
		if type(series) == "string" then
			counts[series] = (counts[series] or 0) + 1
		end
	end
	local hasRoster = type(expected) == "number" and #cards >= expected
	local needed = math.max(2, #state.players) * Config.CardsPerPlayer
	local options: { Option } = {}
	for id in TITLE_SLOTS do
		local name = if id == "multiverse" then "Multiverse" elseif id == "onepiece" then "One Piece" else id:sub(7)
		-- Before the card index arrives, use the standard two-seat vote menu.
		local enoughCards = if hasRoster then (counts[name] or 0) >= needed else #state.players <= 2
		if id == "multiverse" or id == state.universeId or enoughCards then
			table.insert(options, { id = id, name = name })
		end
	end
	table.sort(options, function(a, b)
		return TITLE_SLOTS[a.id] < TITLE_SLOTS[b.id]
	end)
	if TITLE_SLOTS[state.universeId] == nil then
		table.insert(options, { id = state.universeId, name = state.universeName })
	end
	return options
end

function UniverseView.new(parent: Instance, onVote: (string) -> ()): View
	local root = frame(parent, "UniverseSelection", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	local heading = outlinedText(root, "Heading", 60, Style.TitleFont, 4)
	heading.TextColor3 = WHITE

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "UniverseGrid"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarImageColor3 = GOLD
	scroll.Parent = root
	local grid = Instance.new("UIGridLayout")
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	local insets = Instance.new("UIPadding")
	insets.PaddingTop = UDim.new(0, 5)
	insets.PaddingBottom = UDim.new(0, TAG_HEIGHT + 5)
	insets.PaddingLeft = UDim.new(0, 5)
	insets.PaddingRight = UDim.new(0, 5)
	insets.Parent = scroll

	local track = frame(root, "VoteTimer", NAVY, 100)
	Theme.AddStroke(track, 3, INK)
	local meter = frame(track, "Meter", nil, 100)
	meter.Position = UDim2.fromOffset(2, 2)
	meter.Size = UDim2.new(1, -4, 1, -4)
	meter.ClipsDescendants = true
	local fill = frame(meter, "TimeRemaining", WHITE, 100)
	fill.ClipsDescendants = true
	local fillGradient = Instance.new("UIGradient")
	fillGradient.Rotation = 90
	fillGradient.Color = GREEN_FILL
	fillGradient.Parent = fill
	local highlight = frame(fill, "Highlight", WHITE, 100)
	highlight.BackgroundTransparency = 0.77
	highlight.Position = UDim2.fromScale(0.04, 0.08)
	highlight.Size = UDim2.fromScale(0.92, 0.26)
	local seconds = outlinedText(track, "Seconds", 36, Style.TitleFont, 2)
	seconds.AnchorPoint = Vector2.new(0.5, 0.5)
	seconds.Position = UDim2.fromScale(0.5, 0.5)
	seconds.Size = UDim2.fromScale(1, 0.64)
	seconds.TextColor3 = WHITE
	seconds.ZIndex = 3
	local secondsScale = Instance.new("UIScale")
	secondsScale.Parent = seconds
	local footer = outlinedText(root, "VoteStatus", 52, Style.LabelFont, 4)

	local reveal = frame(root, "RevealLogo", nil, 0)
	reveal.AnchorPoint = Vector2.new(0.5, 0.5)
	reveal.Position = UDim2.fromScale(0.5, 0.45)
	reveal.Visible = false
	reveal.ZIndex = 10
	local revealScale = Instance.new("UIScale")
	revealScale.Parent = reveal
	local detail = outlinedText(reveal, "RevealNote", 28, Style.LabelFont, 3)
	detail.AnchorPoint = Vector2.new(0.5, 0)
	detail.Position = UDim2.fromScale(0.5, 1)
	detail.Size = UDim2.new(1.5, 0, 0, 28)
	detail.ZIndex = 13
	local revealArtwork: (ImageLabel | TextLabel)? = nil
	local revealBurst: ImageLabel? = nil
	local revealTween: Tween? = nil

	local tiles: { [string]: Tile } = {}
	local count = 0
	local deadline: number? = nil
	local waiting: string? = nil
	local winnerId: string? = nil
	local warning = false

	local function layout()
		local v = root.AbsoluteSize
		if v.X < 1 or v.Y < 1 then
			return
		end
		local columns = if v.X >= 900 then 6 elseif v.X >= 600 then 4 else 3
		columns = math.min(columns, math.max(1, count))
		local rows = math.max(1, math.ceil(count / columns))
		local topMargin = math.clamp(math.floor(v.Y * 0.022), 7, 18)
		local gap = math.clamp(math.floor(v.X * 0.015), 7, 24)
		local rowGap = math.max(gap, TAG_HEIGHT + 2)
		local headerH = math.clamp(math.floor(v.Y * 0.077), 29, 59)
		local headerGap = if v.Y < 420 then 4 else 8
		local timerH = math.clamp(math.floor(v.Y * 0.052), 24, 56)
		local footerH = math.clamp(math.floor(v.Y * 0.058), 23, 54)
		local timerGap, footerGap = 13, 10
		local controlsH = headerH + headerGap + timerGap + timerH + footerGap + footerH
		-- On landscape phones the centered controls can share the space beside Quit.
		local compact = v.Y < 420 and v.X >= 600
		local bottomMargin = if compact then 7 else QUIT_SPACE
		local maxWidth = math.floor(v.X * 0.96)
		local gridGaps = gap * (columns - 1) + 10
		local idealWidth = math.floor((maxWidth - gridGaps) / columns)
		local available = math.max(1, v.Y - topMargin - controlsH - bottomMargin)
		local heightToFit = math.floor((available - (rows - 1) * rowGap - TAG_HEIGHT - 10) / rows)
		local tileH = math.max(TILE_MIN_HEIGHT, math.min(math.floor(idealWidth / TILE_RATIO), heightToFit))
		local canvas = rows * tileH + (rows - 1) * rowGap + TAG_HEIGHT + 10
		local visible = math.min(canvas, available)
		local selectionH = visible + controlsH
		local centeredTop = math.floor((v.Y - selectionH) / 2)
		local top = math.max(topMargin, math.min(centeredTop, v.Y - bottomMargin - selectionH))
		local bar = if canvas > visible then 5 else 0
		local tileW =
			math.max(1, math.min(math.floor((maxWidth - gridGaps - bar) / columns), math.floor(tileH * TILE_RATIO)))
		local gridW = tileW * columns + gridGaps + bar
		scroll.ScrollBarThickness = bar
		scroll.ScrollingEnabled = bar > 0
		grid.CellPadding = UDim2.fromOffset(gap, rowGap)
		grid.FillDirectionMaxCells = columns
		grid.CellSize = UDim2.fromOffset(tileW, tileH)
		scroll.CanvasSize = UDim2.fromOffset(0, canvas)
		rect(heading, v.X * 0.06, top, v.X * 0.88, headerH)
		local gridY = top + headerH + headerGap
		rect(scroll, (v.X - gridW) / 2, gridY, gridW, visible)

		local trackW = math.floor(v.X * 0.4)
		local trackY = gridY + visible + timerGap
		rect(track, (v.X - trackW) / 2, trackY, trackW, timerH)
		local footerW = v.X * (if compact then 0.6 else 0.88)
		rect(footer, (v.X - footerW) / 2, trackY + timerH + footerGap, footerW, footerH)

		local logoRatio = TITLE_RECT_SIZE.X / TITLE_RECT_SIZE.Y
		local logoW = math.min(v.X * (if v.X < 900 then 0.5 else 0.3), v.Y * 0.48 * logoRatio)
		reveal.Size = UDim2.fromOffset(logoW, logoW / logoRatio)
		local winner = if winnerId then tiles[winnerId] else nil
		if winner and bar > 0 then
			local first = math.floor((winner.button.LayoutOrder - 1) / columns) * (tileH + rowGap)
			local last = first + tileH + TAG_HEIGHT + 10
			local lower = math.min(first, math.max(0, last - visible))
			scroll.CanvasPosition = Vector2.new(0, math.clamp(scroll.CanvasPosition.Y, lower, first))
		end
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

	local function clearReveal()
		reveal.Visible = false
		winnerId = nil
		if revealTween then
			revealTween:Cancel()
			revealTween = nil
		end
		if revealArtwork then
			revealArtwork:Destroy()
			revealArtwork = nil
		end
		if revealBurst then
			revealBurst:Destroy()
			revealBurst = nil
		end
	end

	local function clearTiles()
		for _, tile in tiles do
			tile.button:Destroy()
		end
		table.clear(tiles)
		count = 0
		scroll.CanvasPosition = Vector2.zero
	end

	local function buildTiles(options: { Option })
		clearTiles()
		for i, option in options do
			tiles[option.id] = createTile(scroll, option, i, onVote)
		end
		count = #options
	end

	root:GetPropertyChangedSignal("Visible"):Connect(function()
		if not root.Visible then
			clearReveal()
			clearTiles()
			deadline = nil
		end
	end)

	local function updateFooter()
		footer.Text = if waiting
			then waiting
			elseif UserInputService.PreferredInput == Enum.PreferredInput.Touch then "Tap an anime to vote!"
			elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "Choose an anime to vote!"
			else "Click an anime to vote!"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateFooter)

	local function renderVoters(voters: { Voter }, defaultId: string?, animate: boolean): (Tile?, { string })
		local mine: string? = nil
		local namesByTile: { [string]: { string } } = {}
		local unvoted: { string } = {}
		for _, voter in voters do
			local vote = voter.vote
			if voter.userId == player.UserId then
				mine = vote
			elseif vote then
				local names = namesByTile[vote] or {}
				table.insert(names, voter.name)
				namesByTile[vote] = names
			else
				table.insert(unvoted, voter.name)
			end
		end

		for id, tile in tiles do
			local selected = id == mine
			local default = mine == nil and id == defaultId
			tile.stroke.Color = if selected then PICK_GREEN elseif default then DEFAULT_OUTLINE else INK
			tile.stroke.Thickness = if selected then 4 elseif default then 2 else 3
			if selected ~= tile.selected then
				tile.gradient.Color = tileColors(id, selected)
				if selected and animate then
					Style.Pop(tile.pop, 0.94)
				end
				tile.selected = selected
			end
			local names = namesByTile[id]
			local others = if names then #names else 0
			tile.tag.Text = if selected
				then (if others > 0 then "YOU + " .. others else "YOU")
				elseif others > 1 then others .. " VOTES"
				elseif names then string.upper(names[1])
				else ""
			tile.tag.Visible = tile.tag.Text ~= ""
		end
		return if mine then tiles[mine] else nil, unvoted
	end

	local view = {} :: View
	view.root = root
	function view.ShowVote(state: VoteState, isCurrent: () -> boolean)
		if deadline ~= state.endsAt then
			clearReveal()
			deadline = state.endsAt
			buildTiles(state.options)
			layout()
		end
		track.Visible = true
		footer.Visible = true
		local chosen, unvoted = renderVoters(state.players, state.defaultUniverseId or "multiverse", not reduced())
		heading.Text = if chosen then string.upper(chosen.title) else "CHOOSE THE UNIVERSE"
		waiting = if not chosen
			then nil
			elseif #unvoted == 1 then "Waiting for " .. unvoted[1] .. "…"
			elseif #unvoted > 1 then "Waiting for " .. #unvoted .. " players…"
			else "Waiting for the reveal…"
		updateFooter()

		local function redraw(): boolean
			local left = math.max(0, state.endsAt - workspace:GetServerTimeNow())
			fill.Size = UDim2.fromScale(math.clamp(left / Config.UniverseVoteSeconds, 0, 1), 1)
			local nowWarning = left <= 3
			if nowWarning ~= warning then
				warning = nowWarning
				fillGradient.Color = if warning then RED_FILL else GREEN_FILL
			end
			seconds.Text = tostring(math.ceil(left)) .. "s"
			secondsScale.Scale = if warning
					and left > 0
					and not reduced()
				then 1 + 0.055 * (1 + math.cos(left * 2 * math.pi))
				else 1
			if left <= 0 then
				for _, tile in tiles do
					tile.setOpen(false)
				end
			end
			return left > 0
		end
		local open = redraw()
		for _, tile in tiles do
			tile.setOpen(open)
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

	function view.ShowResult(state: ResultState, isCurrent: () -> boolean)
		local hadVote = deadline ~= nil
		local logoAt = state.auctionStartsAt - Config.UniverseRevealSeconds + LOGO_DELAY
		local remainingDelay = logoAt - workspace:GetServerTimeNow()
		local animate = hadVote and remainingDelay > 0 and not reduced()
		clearReveal()
		winnerId = state.universeId
		if count == 0 then
			buildTiles(recoverOptions(state))
		end
		renderVoters(state.players, state.universeId, false)
		for id, tile in tiles do
			tile.setOpen(false)
			if id ~= winnerId then
				ghostTile(tile, animate)
			end
		end
		track.Visible = false
		footer.Visible = false
		detail.Text = if state.noVotes
			then "No votes: Multiverse"
			elseif state.wasTie then "Tie! Picked at random"
			else ""
		detail.Visible = detail.Text ~= ""
		revealArtwork = addTitleArtwork(reveal, state.universeId, state.universeName, 1, 1, 12)
		if state.universeId == "anime:Jujutsu Kaisen" then
			local glow = addBurst(reveal, state.universeId, 11)
			glow.ImageTransparency = 0.4
			revealBurst = glow
		end
		layout()

		local function showLogo(pop: boolean)
			local play = pop and not reduced()
			revealScale.Scale = if play then 0 else 1
			reveal.Visible = true
			if play then
				local tween = TweenService:Create(
					revealScale,
					TweenInfo.new(LOGO_POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = 1 }
				)
				revealTween = tween
				tween:Play()
			end
		end
		if animate then
			task.delay(math.max(0, logoAt - workspace:GetServerTimeNow()), function()
				if isCurrent() and root.Visible then
					showLogo(true)
				end
			end)
		else
			showLogo(false)
		end

		local function redraw(): boolean
			local left = math.max(0, state.auctionStartsAt - workspace:GetServerTimeNow())
			heading.Text = "Starting in " .. tostring(math.ceil(left)) .. " s"
			return left > 0
		end
		if redraw() then
			task.spawn(function()
				while isCurrent() and root.Visible do
					task.wait(0.1)
					if not isCurrent() or not root.Visible or not redraw() then
						return
					end
				end
			end)
		end
	end
	return view
end

-- The badge art, reused by the card index's series emblems.
UniverseView.TitleSheet = TITLE_SHEET
UniverseView.TitleSlots = TITLE_SLOTS
UniverseView.TitleRectSize = TITLE_RECT_SIZE

return UniverseView
