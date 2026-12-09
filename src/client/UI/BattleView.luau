--!strict
-- The battle and result screens.
--
-- Showdown: each player's column (Roblox avatar, name, the five attribute rows with the
-- assigned card, and an AVG SCORE). Each clash pops both rows of one attribute, counts the
-- stats up and updates the averages. After the last clash the loser drops out and the
-- winner screen shows: crown, grade badge, the winner's build, a stat radar chart, and
-- Rematch / Leave buttons. Icons come from the Blender art sheet (Art.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Categories = require(ReplicatedStorage.Shared.Categories)
local Config = require(ReplicatedStorage.Shared.Config)
local Art = require(script.Parent.Art)
local ArenaAudio = require(script.Parent.ArenaAudio)
local CardView = require(script.Parent.CardView)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

-- The "Look & feel" palette (Style.luau), under the names this file uses.
local S = Style.Colors
local COLORS = {
	white = S.white,
	cream = Color3.fromRGB(238, 243, 255),
	ink = S.navy,
	muted = Color3.fromRGB(84, 96, 140),
	lemon = S.yellow,
	mint = S.green,
	pink = Color3.fromRGB(255, 120, 110),
	berry = S.red,
	sky = S.blueLight,
	lavender = S.purple,
	peach = S.yellowDark,
}
-- You are always blue, the opponent red.
local YOU_COLORS = { top = S.blueLight, bottom = S.blue }
local THEM_COLORS = { top = Color3.fromRGB(255, 120, 110), bottom = S.redDark }
local WIN_ROW = Color3.fromRGB(170, 255, 180)
local LOSE_ROW = Color3.fromRGB(255, 200, 200)
local CONFETTI = {
	COLORS.pink,
	COLORS.lemon,
	COLORS.mint,
	COLORS.sky,
	COLORS.lavender,
	COLORS.peach,
}

local function sideColors(userId: number): { top: Color3, bottom: Color3 }
	return if userId == Players.LocalPlayer.UserId then YOU_COLORS else THEM_COLORS
end

local BattleView = {}

export type Fighter = {
	userId: number,
	name: string,
	cards: { [string]: CardView.CardInfo },
	portrait: CardView.CardInfo?,
}
type Entry = { card: CardView.CardInfo, value: number }
export type Clash = { categoryId: string, entries: { Entry }, winner: number? }
export type Result = { totals: { number }, winner: number? }
export type RematchState = { voted: { number }, needed: number, endsAt: number, opponentLeft: boolean }
export type TowerResult = {
	floor: number,
	won: boolean,
	saved: boolean,
	complete: boolean,
	reward: number,
	nextReward: number?,
}
export type ResultState = { result: Result, rematch: RematchState?, tower: TowerResult? }
export type ForfeitState = { opponentName: string, endsAt: number }
export type Callbacks = { onRematch: () -> (), onLeave: () -> () }

type Row = { frame: Frame, scale: UIScale, stroke: UIStroke, icon: ImageLabel, value: TextLabel, valueBox: Frame }
type Column = { group: CanvasGroup, rows: { Row }, avg: TextLabel, home: UDim2 }

local function rect(item: GuiObject, x: number, y: number, width: number, height: number)
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(width, height)
end

local function tween(
	item: Instance,
	seconds: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	local duration = if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") == true then 0 else seconds
	local info = TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local t = TweenService:Create(item, info, props)
	t:Play()
	return t
end

local function label(parent: Instance, name: string, font: Enum.Font, color: Color3, maxSize: number): TextLabel
	return Theme.MakeLabel(parent, name, font, color, maxSize)
end

-- White display text with a thick dark outline, for titles.
local function titleLabel(parent: Instance, name: string, maxSize: number, color: Color3?): TextLabel
	local item = label(parent, name, Theme.DisplayFont, color or COLORS.white, maxSize)
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.ink
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = item
	return item
end

local function panel(parent: Instance, name: string, color: Color3, radius: number, strokeSize: number?): Frame
	local item = Theme.MakeFrame(parent, name, color, radius)
	Theme.AddStroke(item, strokeSize or 3, COLORS.ink)
	return item
end

-- Counts a number label up from one value to another.
local function countTo(
	item: TextLabel,
	from: number,
	to: number,
	seconds: number,
	format: string,
	isCurrent: () -> boolean
)
	local value = Instance.new("NumberValue")
	value.Value = from
	value.Changed:Connect(function(current: number)
		if isCurrent() then
			item.Text = format:format(current)
		end
	end)
	local t = tween(value, seconds, { Value = to })
	t.Completed:Connect(function()
		value:Destroy()
	end)
end

local function pop(scale: UIScale, size: number)
	scale.Scale = size * 0.6
	tween(scale, 0.35, { Scale = size }, Enum.EasingStyle.Back)
end

local function addScale(item: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = item
	return scale
end

local function avatar(parent: Instance, userId: number, name: string, portrait: CardView.CardInfo?): Frame
	if portrait then
		local face = CardView.CreatePortrait(portrait)
		Theme.AddStroke(face, 3, COLORS.ink)
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = 1
		aspect.Parent = face
		face.Parent = parent
		return face
	end
	local frame = Theme.MakeFrame(parent, "Avatar", COLORS.cream, 14)
	Theme.AddStroke(frame, 3, COLORS.ink)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = frame
	local fallback = label(frame, "Initial", Theme.DisplayFont, COLORS.muted, 60)
	rect(fallback, 0.15, 0.15, 0.7, 0.7)
	fallback.Text = if userId <= 0 then "BOT" else string.upper(string.sub(name, 1, 1))
	if userId <= 0 then
		frame.BackgroundColor3 = S.purpleDark
		fallback.TextColor3 = S.white
		return frame
	end
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Parent = frame
	Theme.AddCorner(image, 14)
	task.spawn(function()
		local ok, content, ready = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		end)
		if ok and ready and content ~= "" and image.Parent then
			image.Image = content
			fallback.Visible = false
		end
	end)
	return frame
end

local function square(parent: Instance, item: GuiObject, x: number, y: number, height: number)
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(height, height)
	item.SizeConstraint = Enum.SizeConstraint.RelativeYY
	item.Parent = parent
end

local function gradeFor(average: number): string
	local mins = Config.GradeMinAverages
	if average >= mins.S then
		return "S"
	elseif average >= mins.A then
		return "A"
	elseif average >= mins.B then
		return "B"
	end
	return "C"
end

-- A straight line between two points of a square parent, in scale coordinates.
local function line(parent: Instance, a: Vector2, b: Vector2, thickness: number, color: Color3, transparency: number)
	local delta = b - a
	local item = Instance.new("Frame")
	item.BorderSizePixel = 0
	item.AnchorPoint = Vector2.new(0.5, 0.5)
	item.Position = UDim2.fromScale((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	item.Size = UDim2.new(delta.Magnitude, thickness, 0, thickness)
	item.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	item.BackgroundColor3 = color
	item.BackgroundTransparency = transparency
	Theme.AddCorner(item, thickness)
	item.Parent = parent
end

local function radarPoint(index: number, radius: number): Vector2
	local angle = math.rad(-90 + (index - 1) * 360 / #Categories)
	return Vector2.new(0.5 + math.cos(angle) * radius, 0.5 + math.sin(angle) * radius)
end

local function buildRadar(parent: Frame, values: { number })
	local area = Instance.new("Frame")
	area.Name = "Radar"
	area.BackgroundTransparency = 1
	area.AnchorPoint = Vector2.new(0.5, 0.5)
	area.Position = UDim2.fromScale(0.5, 0.5)
	area.Size = UDim2.fromScale(0.95, 0.95)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = area
	area.Parent = parent

	local maxRadius = 0.36
	for ring = 1, 3 do
		for i = 1, #Categories do
			local nextIndex = i % #Categories + 1
			line(
				area,
				radarPoint(i, maxRadius * ring / 3),
				radarPoint(nextIndex, maxRadius * ring / 3),
				2,
				COLORS.white,
				0.55
			)
		end
	end
	for i, category in Categories do
		line(area, Vector2.new(0.5, 0.5), radarPoint(i, maxRadius), 2, COLORS.white, 0.7)
		local tag = titleLabel(area, category.short, 18)
		local at = radarPoint(i, maxRadius + 0.085)
		tag.AnchorPoint = Vector2.new(0.5, 0.5)
		tag.Position = UDim2.fromScale(at.X, at.Y)
		tag.Size = UDim2.fromScale(0.2, 0.08)
		tag.Text = category.short
	end

	-- The build's shape grows out of the centre.
	local shape = Instance.new("Frame")
	shape.Name = "Shape"
	shape.BackgroundTransparency = 1
	shape.AnchorPoint = Vector2.new(0.5, 0.5)
	shape.Position = UDim2.fromScale(0.5, 0.5)
	shape.Size = UDim2.fromScale(1, 1)
	shape.Parent = area
	local points = {}
	for i = 1, #Categories do
		points[i] = radarPoint(i, maxRadius * math.clamp(values[i], 0, 100) / 100)
	end
	for i = 1, #Categories do
		line(shape, Vector2.new(0.5, 0.5), points[i], 10, COLORS.lemon, 0.35)
	end
	for i = 1, #Categories do
		line(shape, points[i], points[i % #Categories + 1], 5, COLORS.lemon, 0)
		local dot = Theme.MakeFrame(shape, "Dot", COLORS.pink, 99)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(points[i].X, points[i].Y)
		dot.Size = UDim2.fromOffset(12, 12)
		Theme.AddStroke(dot, 2, COLORS.ink)
	end
	local grow = addScale(shape)
	grow.Scale = 0
	tween(grow, 0.8, { Scale = 1 }, Enum.EasingStyle.Back)
end

local function confetti(parent: Instance)
	local rng = Random.new()
	for _ = 1, 60 do
		local piece = Instance.new("Frame")
		piece.BorderSizePixel = 0
		piece.BackgroundColor3 = CONFETTI[rng:NextInteger(1, #CONFETTI)]
		piece.Size = UDim2.fromOffset(rng:NextInteger(8, 14), rng:NextInteger(12, 20))
		piece.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber(-0.25, -0.02))
		piece.Rotation = rng:NextNumber(0, 360)
		piece.ZIndex = 20
		piece.Parent = parent
		local seconds = rng:NextNumber(2.2, 4)
		local t = tween(piece, seconds, {
			Position = piece.Position + UDim2.fromScale(rng:NextNumber(-0.15, 0.15), 1.3),
			Rotation = piece.Rotation + rng:NextNumber(-540, 540),
		}, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		t.Completed:Connect(function()
			piece:Destroy()
		end)
	end
end

local function button(parent: Instance, name: string, color: Color3, text: string): (TextButton, TextLabel)
	local item = Instance.new("TextButton")
	item.Name = name
	item.AutoButtonColor = true
	item.BackgroundColor3 = color
	item.Text = ""
	Theme.AddCorner(item, 14)
	Theme.AddStroke(item, 3, COLORS.ink)
	Theme.AddGradient(item, color:Lerp(COLORS.white, 0.25), color)
	local main = titleLabel(item, "Label", 30)
	rect(main, 0.05, 0.06, 0.9, 0.52)
	main.Text = text
	local sub = label(item, "Sub", Enum.Font.GothamBlack, COLORS.ink, 16)
	rect(sub, 0.05, 0.62, 0.9, 0.29)
	item.Parent = parent
	return item, sub
end

function BattleView.new(parent: Instance, callbacks: Callbacks)
	local root = Instance.new("Frame")
	root.Name = "Battle"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = S.navy
	root.BackgroundTransparency = 0.55
	root.BorderSizePixel = 0
	root.Visible = false
	root.ClipsDescendants = true
	root.Parent = parent

	local board = Instance.new("Frame")
	board.Name = "Board"
	board.BackgroundTransparency = 1
	board.AnchorPoint = Vector2.new(0.5, 0.5)
	board.Position = UDim2.fromScale(0.5, 0.52)
	board.Size = UDim2.fromScale(0.96, 0.9)
	board.Parent = root
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(1040, 620)
	limit.Parent = board

	local fighters: { Fighter } = {}
	local columns: { Column } = {}
	local revealed: { Clash } = {}
	local totals = { 0, 0 }
	local vs: ImageLabel? = nil
	local clashText: TextLabel? = nil
	local myUserId = Players.LocalPlayer.UserId
	local rematchButton: TextButton? = nil
	local rematchSub: TextLabel? = nil
	local rematch: RematchState? = nil

	local function makeColumn(fighter: Fighter, side: number): Column
		local x = if side == 1 then 0.02 else 0.61
		local group = Instance.new("CanvasGroup")
		group.Name = "Column" .. side
		group.BackgroundTransparency = 1
		rect(group, x, 0.1, 0.37, 0.9)
		group.Parent = board

		local colors = sideColors(fighter.userId)
		local head = panel(group, "Head", colors.top, 16)
		rect(head, 0.01, 0.005, 0.98, 0.2)
		Theme.AddGradient(head, colors.top, colors.bottom)
		square(head, avatar(head, fighter.userId, fighter.name, fighter.portrait), 0.03, 0.1, 0.8)
		local name = titleLabel(head, "Name", 32)
		rect(name, 0.27, 0.12, 0.7, 0.5)
		name.Text = fighter.name
		local tag = label(head, "Tag", Theme.DisplayFont, COLORS.white, 20)
		rect(tag, 0.27, 0.6, 0.7, 0.3)
		tag.Text = if fighter.userId == myUserId then "YOU" elseif fighter.portrait then "BOSS" else "OPPONENT"

		local rows = {}
		for index, category in Categories do
			local card = fighter.cards[category.id]
			local row = panel(group, category.id, COLORS.white, 12, 2)
			rect(row, 0.02, 0.23 + (index - 1) * 0.118, 0.96, 0.105)
			local stroke = row:FindFirstChildOfClass("UIStroke") :: UIStroke
			local scale = addScale(row)

			local icon = Art.Image(nil, category.id)
			square(row, icon, 0.005, 0.02, 0.96)
			local caption = label(row, "Category", Theme.DisplayFont, COLORS.ink, 22)
			caption.TextXAlignment = Enum.TextXAlignment.Left
			rect(caption, 0.16, 0.08, 0.3, 0.5)
			caption.Text = category.name
			local cardName = label(row, "Card", Enum.Font.GothamBold, COLORS.muted, 15)
			cardName.TextXAlignment = Enum.TextXAlignment.Left
			rect(cardName, 0.16, 0.56, 0.5, 0.36)
			cardName.Text = card.name
			local portrait = CardView.CreatePortrait(card)
			square(row, portrait, 0.63, 0.1, 0.8)
			local valueBox = panel(row, "ValueBox", COLORS.lemon, 10, 2)
			rect(valueBox, 0.8, 0.12, 0.18, 0.76)
			local value = titleLabel(valueBox, "Value", 26)
			rect(value, 0.05, 0.05, 0.9, 0.9)
			value.Text = "?"
			table.insert(
				rows,
				{ frame = row, scale = scale, stroke = stroke, icon = icon, value = value, valueBox = valueBox }
			)
		end

		local avgBox = panel(group, "Average", COLORS.ink, 14)
		rect(avgBox, 0.2, 0.83, 0.6, 0.15)
		Theme.AddGradient(avgBox, colors.bottom, COLORS.ink)
		local avgCaption = label(avgBox, "Caption", Theme.DisplayFont, COLORS.white, 16)
		rect(avgCaption, 0, 0.04, 1, 0.32)
		avgCaption.Text = "AVG SCORE"
		local avg = titleLabel(avgBox, "Value", 34)
		rect(avg, 0, 0.34, 1, 0.62)
		avg.Text = "0.0"

		local home = group.Position
		group.Position = home + UDim2.fromScale(if side == 1 then -0.6 else 0.6, 0)
		tween(group, 0.55, { Position = home }, Enum.EasingStyle.Back)
		return { group = group, rows = rows, avg = avg, home = home }
	end

	local function showIntro(lineup: { Fighter })
		board:ClearAllChildren()
		fighters = lineup
		revealed = {}
		totals = { 0, 0 }
		rematchButton = nil

		local title = titleLabel(board, "Title", 46)
		rect(title, 0.3, 0, 0.4, 0.1)
		title.Text = "SHOWDOWN!"
		pop(addScale(title), 1)

		local badge = Art.Image(board, "vs")
		badge.AnchorPoint = Vector2.new(0.5, 0.5)
		badge.Position = UDim2.fromScale(0.5, 0.45)
		badge.Size = UDim2.fromScale(0.2, 0.2)
		badge.Rotation = -8
		pop(addScale(badge), 1)
		if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true then
			TweenService
				:Create(badge, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
					Rotation = 8,
				})
				:Play()
		end
		vs = badge

		local clash = titleLabel(board, "Clash", 40, COLORS.lemon)
		rect(clash, 0.39, 0.62, 0.22, 0.1)
		clash.Text = ""
		clashText = clash

		columns = { makeColumn(lineup[1], 1), makeColumn(lineup[2], 2) }
	end

	local function showClash(index: number, clash: Clash, isCurrent: () -> boolean)
		local category = Categories[index]
		if not revealed[index] then
			ArenaAudio.Play("clash")
		end
		revealed[index] = clash
		local before = { totals[1] / math.max(index - 1, 1), totals[2] / math.max(index - 1, 1) }
		if index == 1 then
			before = { 0, 0 }
		end
		for side, entry in clash.entries do
			totals[side] += entry.value
		end

		for side, column in columns do
			for i, row in column.rows do
				row.stroke.Thickness = if i == index then 4 else 2
				row.stroke.Color = if i == index then COLORS.berry else COLORS.ink
			end
			local row = column.rows[index]
			row.scale.Scale = 1
			tween(row.scale, 0.2, { Scale = 1.08 }, Enum.EasingStyle.Back)
			row.icon.Rotation = -20
			tween(row.icon, 0.5, { Rotation = 0 }, Enum.EasingStyle.Elastic)
			countTo(row.value, 0, clash.entries[side].value, 0.7, "%d", isCurrent)
		end
		if clashText then
			clashText.Text = category.name .. "!"
			pop(addScale(clashText), 1)
		end
		if vs and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true then
			Style.Pop(vs, 0.82)
		end

		task.delay(0.8, function()
			if not isCurrent() then
				return
			end
			for side, column in columns do
				local row = column.rows[index]
				local won = clash.winner == side
				local lost = clash.winner ~= nil and not won
				tween(row.scale, 0.25, { Scale = 1 })
				tween(row.frame, 0.25, {
					BackgroundColor3 = if won then WIN_ROW elseif lost then LOSE_ROW else COLORS.cream,
				})
				row.valueBox.BackgroundColor3 = if won then COLORS.mint elseif lost then COLORS.pink else COLORS.lemon
				countTo(column.avg, before[side], totals[side] / index, 0.5, "%.1f", isCurrent)
			end
			if clashText then
				local winner = clash.winner
				clashText.Text = if not winner
					then "Tie!"
					elseif fighters[winner].userId == myUserId then "You take it!"
					else "They take it!"
			end
		end)
	end

	local function setRematch(state: RematchState)
		rematch = state
		local item, sub = rematchButton, rematchSub
		if not item or not sub then
			return
		end
		local mine = table.find(state.voted, myUserId) ~= nil
		local main = item:FindFirstChild("Label") :: TextLabel
		if state.opponentLeft then
			item.Active = false
			item.AutoButtonColor = false
			item.BackgroundTransparency = 0.5
			main.Text = "REMATCH"
			sub.Text = "Opponent left"
		elseif mine then
			item.Active = false
			item.AutoButtonColor = false
			main.Text = "WAITING..."
		end
	end

	local function buildWinnerScreen(result: Result, isCurrent: () -> boolean, tower: TowerResult?)
		board:ClearAllChildren()
		local winner = result.winner
		local shownSide = if tower then 1 else winner or (if fighters[2].userId == myUserId then 2 else 1)
		local fighter = fighters[shownSide]
		local iWon = winner ~= nil and winner == shownSide and fighter.userId == myUserId

		local heading = titleLabel(board, "Heading", 28, COLORS.lemon)
		rect(heading, 0.3, 0, 0.4, 0.07)
		heading.Text = if winner then "WINNER" else "IT'S A DRAW!"
		local name = titleLabel(board, "Name", 54)
		rect(name, 0.15, 0.065, 0.7, 0.12)
		name.Text = if winner then fighter.name else "Same average!"
		if tower then
			heading.Text = "BATTLE TOWER"
			name.Text = if tower.complete and tower.saved
				then "TOWER COMPLETE!"
				elseif tower.won then ("FLOOR %d CLEARED!"):format(tower.floor)
				else ("FLOOR %d FAILED"):format(tower.floor)
		end
		pop(addScale(name), 1)

		-- Left: the shown build
		local values = {}
		for index, category in Categories do
			local clash = revealed[index]
			local entry = clash.entries[shownSide]
			values[index] = entry.value
			local row = panel(board, category.id, if clash.winner == shownSide then WIN_ROW else COLORS.white, 12, 2)
			rect(row, 0.01, 0.2 + (index - 1) * 0.125, 0.33, 0.11)
			square(row, Art.Image(nil, category.id), 0.01, 0.04, 0.92)
			local caption = label(row, "Category", Theme.DisplayFont, COLORS.ink, 20)
			caption.TextXAlignment = Enum.TextXAlignment.Left
			rect(caption, 0.2, 0.06, 0.45, 0.5)
			caption.Text = category.name
			local cardName = label(row, "Card", Enum.Font.GothamBold, COLORS.muted, 14)
			cardName.TextXAlignment = Enum.TextXAlignment.Left
			rect(cardName, 0.2, 0.55, 0.45, 0.38)
			cardName.Text = entry.card.name
			square(row, CardView.CreatePortrait(entry.card), 0.64, 0.1, 0.8)
			local valueBox = panel(row, "ValueBox", COLORS.lemon, 10, 2)
			rect(valueBox, 0.8, 0.14, 0.18, 0.72)
			local value = titleLabel(valueBox, "Value", 24)
			rect(value, 0.05, 0.05, 0.9, 0.9)
			value.Text = tostring(entry.value)
			local scale = addScale(row)
			scale.Scale = 0
			task.delay(0.08 * index, function()
				tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
			end)
		end

		-- Centre: avatar, crown, grade, average
		local average = result.totals[shownSide] / #Categories
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		rect(holder, 0.37, 0.27, 0.26, 0.38)
		holder.Parent = board
		local face = avatar(holder, fighter.userId, fighter.name, fighter.portrait)
		face.AnchorPoint = Vector2.new(0.5, 0)
		face.Position = UDim2.fromScale(0.5, 0.08)
		face.Size = UDim2.fromScale(0.92, 0.92)
		face.SizeConstraint = Enum.SizeConstraint.RelativeYY
		if winner == shownSide then
			local crown = Art.Image(holder, "crown")
			crown.AnchorPoint = Vector2.new(0.5, 0.5)
			crown.Size = UDim2.fromScale(0.4, 0.4)
			crown.SizeConstraint = Enum.SizeConstraint.RelativeYY
			crown.Rotation = -10
			crown.ZIndex = 5
			crown.Position = UDim2.fromScale(0.5, -0.6)
			tween(crown, 0.7, { Position = UDim2.fromScale(0.5, 0.02) }, Enum.EasingStyle.Bounce)
		end
		local grade = Art.Image(holder, "tier" .. gradeFor(average))
		grade.AnchorPoint = Vector2.new(0.5, 0.5)
		grade.Position = UDim2.fromScale(0.82, 0.88)
		grade.Size = UDim2.fromScale(0.42, 0.42)
		grade.SizeConstraint = Enum.SizeConstraint.RelativeYY
		grade.ZIndex = 5
		local gradeScale = addScale(grade)
		gradeScale.Scale = 0
		task.delay(0.6, function()
			tween(gradeScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
		end)

		local avgBox = panel(board, "Average", COLORS.ink, 14)
		rect(avgBox, 0.4, 0.65, 0.2, 0.13)
		Theme.AddGradient(avgBox, sideColors(fighter.userId).bottom, COLORS.ink)
		local avgCaption = label(avgBox, "Caption", Theme.DisplayFont, COLORS.white, 16)
		rect(avgCaption, 0, 0.04, 1, 0.32)
		avgCaption.Text = "AVG SCORE"
		local avg = titleLabel(avgBox, "Value", 34)
		rect(avg, 0, 0.34, 1, 0.62)
		countTo(avg, 0, average, 0.9, "%.1f", isCurrent)

		-- Right: radar chart of the build
		local radarPanel = Theme.MakeFrame(board, "RadarPanel", COLORS.ink, 18)
		radarPanel.BackgroundTransparency = 0.35
		rect(radarPanel, 0.65, 0.2, 0.34, 0.6)
		buildRadar(radarPanel, values)
		if tower then
			rect(radarPanel, 0.66, 0.18, 0.32, 0.49)
			local rewards = panel(board, "TowerRewards", COLORS.ink, 12, 2)
			rect(rewards, 0.66, 0.69, 0.32, 0.16)
			local caption = titleLabel(rewards, "Cash", 26, COLORS.lemon)
			rect(caption, 0.03, 0.06, 0.94, 0.42)
			caption.Text = if tower.won and tower.saved
				then "+$" .. tower.reward .. " CASH"
				elseif tower.won then "REWARD PENDING"
				else "NO CASH EARNED"
			local nextFloor = titleLabel(rewards, "NextReward", 17)
			rect(nextFloor, 0.03, 0.51, 0.94, 0.42)
			nextFloor.Text = if tower.complete
				then "100 FLOORS"
				elseif tower.won then "NEXT FLOOR: $" .. tostring(tower.nextReward)
				else "FREE RETRY"
		end

		-- Bottom: what it means for me, Rematch and Leave
		local verdict = titleLabel(board, "Verdict", 22, if iWon then COLORS.mint else COLORS.white)
		rect(verdict, 0.34, 0.19, 0.32, 0.06)
		verdict.Text = if not winner
			then "Nobody wins this one"
			elseif iWon then "You win!"
			else "You lost... try again!"

		local actionLabel = if not tower
			then "REMATCH"
			elseif not tower.saved then "RETRY SAVE"
			elseif not tower.won then "TRY AGAIN"
			else "NEXT FLOOR"
		local again, sub = button(board, "Rematch", COLORS.lemon, actionLabel)
		if tower then
			again.Visible = not (tower.complete and tower.saved)
			sub.Visible = false
			verdict.Visible = false
			rect(again:FindFirstChild("Label") :: TextLabel, 0.05, 0.15, 0.9, 0.7)
		end
		rect(again, 0.27, 0.87, 0.22, 0.12)
		again.Activated:Connect(function()
			if again.Active then
				callbacks.onRematch()
			end
		end)
		rematchButton, rematchSub = again, sub
		local leave = button(board, "Leave", Color3.fromRGB(255, 95, 95), "LEAVE")
		rect(leave, 0.51, 0.87, 0.22, 0.12)
		leave:FindFirstChild("Sub"):Destroy()
		local leaveLabel = leave:FindFirstChild("Label") :: TextLabel
		rect(leaveLabel, 0.05, 0.15, 0.9, 0.7)
		leave.Activated:Connect(callbacks.onLeave)
		for _, control in { again, leave } do
			control.AnchorPoint = Vector2.new(0, 1)
			control.Position = UDim2.fromScale(control.Position.X.Scale, 0.995)
			local touchSize = Instance.new("UISizeConstraint")
			touchSize.MinSize = Vector2.new(0, 44)
			touchSize.Parent = control
		end

		if rematch and not tower then
			setRematch(rematch)
		end
		task.spawn(function()
			while isCurrent() and rematchSub == sub do
				local state = rematch
				if state and not state.opponentLeft then
					local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
					sub.Text = `{#state.voted}/{state.needed}  ·  {left}s`
				end
				task.wait(0.25)
			end
		end)

		if iWon then
			ArenaAudio.Play("win")
			if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true then
				confetti(root)
			end
		end
	end

	local function showResult(state: ResultState, isCurrent: () -> boolean)
		rematch = state.rematch
		local winner = state.result.winner
		if vs then
			tween(vs, 0.3, { ImageTransparency = 1 })
		end
		if clashText then
			clashText.Text = ""
		end
		if winner then
			local loser = columns[3 - winner]
			local direction = if winner == 1 then 1 else -1
			tween(loser.group, 0.9, {
				Position = loser.home + UDim2.fromScale(0, 0.9),
				Rotation = 25 * direction,
				GroupTransparency = 1,
			}, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			local champion = columns[winner]
			tween(
				champion.group,
				0.7,
				{ Position = UDim2.fromScale(0.315, champion.home.Y.Scale) },
				Enum.EasingStyle.Back
			)
		end
		task.delay(if winner then Config.BattleEliminationSeconds else 1, function()
			if isCurrent() then
				buildWinnerScreen(state.result, isCurrent, state.tower)
			end
		end)
	end

	-- The opponent quit mid-match: this player wins by forfeit.
	local function showForfeit(state: ForfeitState, isCurrent: () -> boolean)
		board:ClearAllChildren()
		ArenaAudio.Play("win")
		rematchButton = nil
		local me = Players.LocalPlayer

		local heading = titleLabel(board, "Heading", 28, COLORS.lemon)
		rect(heading, 0.3, 0.02, 0.4, 0.07)
		heading.Text = "WINNER"
		local title = titleLabel(board, "Title", 60)
		rect(title, 0.15, 0.09, 0.7, 0.13)
		title.Text = "YOU WIN!"
		pop(addScale(title), 1)

		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		rect(holder, 0.37, 0.27, 0.26, 0.4)
		holder.Parent = board
		local face = avatar(holder, me.UserId, me.DisplayName)
		face.AnchorPoint = Vector2.new(0.5, 0)
		face.Position = UDim2.fromScale(0.5, 0.08)
		face.Size = UDim2.fromScale(0.92, 0.92)
		face.SizeConstraint = Enum.SizeConstraint.RelativeYY
		local crown = Art.Image(holder, "crown")
		crown.AnchorPoint = Vector2.new(0.5, 0.5)
		crown.Size = UDim2.fromScale(0.4, 0.4)
		crown.SizeConstraint = Enum.SizeConstraint.RelativeYY
		crown.Rotation = -10
		crown.ZIndex = 5
		crown.Position = UDim2.fromScale(0.5, -0.6)
		tween(crown, 0.7, { Position = UDim2.fromScale(0.5, 0.02) }, Enum.EasingStyle.Bounce)

		for _, x in { 0.12, 0.88 } do
			local trophy = Art.Image(board, "trophy")
			trophy.AnchorPoint = Vector2.new(0.5, 0.5)
			trophy.Position = UDim2.fromScale(x, 0.47)
			trophy.Size = UDim2.fromScale(0.2, 0.2)
			trophy.Rotation = if x < 0.5 then -8 else 8
			local scale = addScale(trophy)
			scale.Scale = 0
			task.delay(0.4, function()
				tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
			end)
		end

		local reason = titleLabel(board, "Reason", 26, COLORS.white)
		rect(reason, 0.1, 0.7, 0.8, 0.08)
		reason.Text = `{state.opponentName} quit the match`
		local countdown = label(board, "Countdown", Theme.DisplayFont, COLORS.ink, 18)
		rect(countdown, 0.3, 0.78, 0.4, 0.06)

		local leave = button(board, "Leave", Color3.fromRGB(255, 95, 95), "LEAVE")
		rect(leave, 0.39, 0.86, 0.22, 0.12)
		leave:FindFirstChild("Sub"):Destroy()
		local leaveLabel = leave:FindFirstChild("Label") :: TextLabel
		rect(leaveLabel, 0.05, 0.15, 0.9, 0.7)
		leave.Activated:Connect(callbacks.onLeave)

		task.spawn(function()
			while isCurrent() do
				local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
				countdown.Text = `Back to the Lobby in {left}s`
				task.wait(0.25)
			end
		end)
		if me:GetAttribute("ReduceArenaEffects") ~= true then
			confetti(root)
		end
	end

	return {
		root = root,
		ShowForfeit = showForfeit,
		ShowIntro = showIntro,
		ShowClash = showClash,
		ShowResult = showResult,
		UpdateRematch = setRematch,
	}
end

return BattleView
