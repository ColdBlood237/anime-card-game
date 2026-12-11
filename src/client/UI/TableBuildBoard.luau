--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BotAvatar = require(ReplicatedStorage.Shared.BotAvatar)
local Categories = require(ReplicatedStorage.Shared.ShowdownCategories)
local Config = require(ReplicatedStorage.Shared.Config)
local Rarity = require(ReplicatedStorage.Shared.Rarity)
local TableSpectate = require(ReplicatedStorage.Shared.TableSpectate)
local Art = require(script.Parent.Art)
local PopupKit = require(script.Parent.PopupKit)
local Theme = require(script.Parent.Theme)

local WHITE = Color3.new(1, 1, 1)
local EMPTY = Color3.fromHex("1C2230")
local CYAN = Color3.fromHex("27D3F5")
local RED = Color3.fromHex("FF3B3B")
local YELLOW = Color3.fromHex("FFD21F")

type Slot = {
	id: string?,
	background: Frame,
	portrait: ImageLabel,
	rim: UIStroke,
	glow: UIStroke,
	flash: Frame,
	name: TextLabel,
	scale: UIScale,
}

local TableBuildBoard = {}

local function position(item: GuiObject, x: number, y: number, width: number, height: number)
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(width, height)
end

local function text(parent: Instance, name: string, color: Color3, thickness: number): TextLabel
	local item = Theme.MakeLabel(parent, name, Theme.DisplayFont, color, 90)
	local ink = Theme.AddStroke(item, thickness, Color3.fromHex("101622"))
	ink.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ink.LineJoinMode = Enum.LineJoinMode.Round
	return item
end

local function scaleOf(parent: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = parent
	return scale
end

local function shortName(name: string): string
	local cut = utf8.offset(name, 19)
	return if cut then string.sub(name, 1, cut - 1) .. "…" else name
end

local function cardName(name: string): string
	local split = string.find(name, " ", math.floor(#name / 2), true) or string.match(name, ".*() ")
	if split then
		return string.sub(name, 1, split - 1) .. "\n" .. string.sub(name, split + 1)
	end
	return name
end

local function newSlot(parent: GuiObject, x: number): Slot
	local background = Theme.MakeFrame(parent, "Slot", EMPTY, 8)
	background.AnchorPoint = Vector2.new(0.5, 0)
	background.SizeConstraint = Enum.SizeConstraint.RelativeYY
	position(background, x, 0.65, 0.22, 0.22)
	local glow = Theme.AddStroke(background, 6, WHITE, 0.75)
	glow.BorderStrokePosition = Enum.BorderStrokePosition.Outer
	local rim = Theme.AddStroke(background, 2, WHITE)
	rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	rim.ZIndex = 2
	local portrait = Instance.new("ImageLabel")
	portrait.BackgroundTransparency = 1
	portrait.Size = UDim2.fromScale(1, 1)
	portrait.ScaleType = Enum.ScaleType.Crop
	Theme.AddCorner(portrait, 8)
	portrait.Parent = background
	local flash = Theme.MakeFrame(background, "Flash", WHITE, 8)
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundTransparency = 1
	flash.ZIndex = 3
	local name = text(parent, "Character", WHITE, 2)
	name.AnchorPoint = Vector2.new(0.5, 0)
	position(name, x, 0.875, 0.081, 0.115)
	return {
		background = background,
		rim = rim,
		glow = glow,
		portrait = portrait,
		flash = flash,
		name = name,
		scale = scaleOf(background),
	}
end

local function drawSlot(slot: Slot, card: TableSpectate.Card?, animate: boolean)
	local id = if card then card.id else nil
	if slot.id == id then
		return
	end
	slot.id = id
	local rarity = if card then Rarity.Get(card.rarity) else nil
	slot.rim.Enabled = rarity ~= nil
	slot.glow.Enabled = rarity ~= nil
	if rarity then
		slot.rim.Color, slot.glow.Color = rarity.color, rarity.light
	end
	slot.background.BackgroundTransparency = 0.2
	slot.portrait.Image = if card and card.image ~= "PLACEHOLDER" then card.image else ""
	local crop = if card then card.imageRect else nil
	slot.portrait.ImageRectOffset = if crop then Vector2.new(crop.x, crop.y) else Vector2.zero
	slot.portrait.ImageRectSize = if crop then Vector2.new(crop.size, crop.size) else Vector2.zero
	slot.name.Text = if card then cardName(card.name) else ""
	PopupKit.tween(slot.scale, 0, { Scale = 1 })
	PopupKit.tween(slot.flash, 0, { BackgroundTransparency = 1 })
	PopupKit.tween(slot.name, 0, { TextTransparency = 0 })
	if not (card and animate and not PopupKit.reduced()) then
		return
	end
	slot.flash.BackgroundTransparency = 0.2
	slot.name.TextTransparency = 1
	slot.scale.Scale = 0.6
	local grow = PopupKit.tween(slot.scale, 0.17, { Scale = 1.10 }, Enum.EasingStyle.Back)
	PopupKit.tween(slot.flash, 0.19, { BackgroundTransparency = 1 })
	PopupKit.tween(slot.name, 0.25, { TextTransparency = 0 })
	grow.Completed:Once(function(state: Enum.PlaybackState)
		if state == Enum.PlaybackState.Completed and slot.scale.Parent and slot.id == id then
			PopupKit.tween(slot.scale, 0.13, { Scale = 1 })
		end
	end)
end

function TableBuildBoard.new(page: GuiObject)
	local mode = text(page, "Mode", WHITE, 3)
	position(mode, 0.2, 0.025, 0.6, 0.105)
	local left = text(page, "FirstPlayer", WHITE, 3)
	position(left, 0.025, 0.175, 0.414, 0.175)
	left.TextXAlignment = Enum.TextXAlignment.Right
	Theme.AddGradient(left, CYAN, Color3.fromHex("149FDC"))
	local versus = text(page, "VS", YELLOW, 3)
	position(versus, 0.446, 0.175, 0.108, 0.175)
	versus.Text = "VS"
	local right = text(page, "SecondPlayer", RED, 3)
	position(right, 0.561, 0.175, 0.414, 0.175)
	right.TextXAlignment = Enum.TextXAlignment.Left
	local botHeads = {}
	for index, x in { 0.22, 0.69 } do
		local head = Instance.new("ImageLabel")
		head.Name = "BotHead"
		head.BackgroundTransparency = 1
		head.SizeConstraint = Enum.SizeConstraint.RelativeYY
		head.ScaleType = Enum.ScaleType.Fit
		position(head, x, 0.162, 0.19, 0.19)
		head.Visible = false
		head.Parent = page
		botHeads[index] = head
	end
	local turn = text(page, "Turn", WHITE, 3)
	position(turn, 0.24, 0.365, 0.52, 0.10)
	local turnScale = scaleOf(turn)
	local turnInk = turn:FindFirstChildOfClass("UIStroke") :: UIStroke
	local modeScale = scaleOf(mode)
	local shownPhase: string? = nil
	local fightPulse: Tween? = nil

	local function stopPulse()
		if fightPulse then
			fightPulse:Cancel()
			fightPulse = nil
		end
	end
	page.Destroying:Connect(stopPulse)

	-- Three overlapping silver pieces keep the central bolt crisp at any distance.
	local bolt = Theme.MakeFrame(page, "Lightning", nil, 0)
	bolt.AnchorPoint = Vector2.new(0.5, 0.5)
	bolt.SizeConstraint = Enum.SizeConstraint.RelativeYY
	position(bolt, 0.5, 0.77, 0.31, 0.31)
	bolt.Rotation = 11
	local parts = {}
	for _, spec in { { 0.47, 0.255, 0.15, 0.59, 26 }, { 0.48, 0.50, 0.42, 0.14, -9 }, { 0.53, 0.745, 0.15, 0.59, 26 } } do
		local segment = Theme.MakeFrame(bolt, "Silver", WHITE, 1)
		segment.AnchorPoint = Vector2.new(0.5, 0.5)
		position(segment, spec[1], spec[2], spec[3], spec[4])
		segment.Rotation = spec[5]
		Theme.AddGradient(segment, WHITE, Color3.fromHex("ADB8CD"))
		table.insert(parts, segment)
	end

	local sides: { { Slot } } = {}
	for side = 1, 2 do
		local slots = {}
		for index, category in Categories do
			local start = if side == 1 then 0.025 else 0.555
			local x = start + (index - 0.5) * 0.084
			local icon = Art.Image(page, category.id)
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
			position(icon, x, 0.59, 0.10, 0.10)
			local slot = newSlot(page, x)
			slot.background.BackgroundTransparency = 0.2
			slot.rim.Enabled = false
			slot.glow.Enabled = false
			slots[index] = slot
		end
		sides[side] = slots
	end

	return {
		Show = function(
			board: TableSpectate.Build | TableSpectate.Fight | TableSpectate.Result,
			fighting: boolean,
			animate: boolean
		)
			local phase = if board.phase == "Fight" and not fighting then "Build" else board.phase
			local moved = animate and not PopupKit.reduced()
			left.Text = shortName(board.sides[1].name)
			right.Text = shortName(board.sides[2].name)
			for index, head in botHeads do
				head.Visible = board.sides[index].userId <= 0
				if head.Visible then
					local outcome: BotAvatar.Expression = if board.phase == "Result" and board.winnerSide
						then (if board.winnerSide == index then "victory" else "sad")
						elseif phase == "Build" then "focused"
						else "neutral"
					BotAvatar.Apply(head, outcome)
				end
			end
			if phase == "Fight" then
				if not moved then
					stopPulse()
				end
				if not fightPulse then
					turnInk.Color = Color3.fromHex("B84B2A")
					if moved then
						fightPulse = TweenService:Create(
							turnInk,
							TweenInfo.new(0.31, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
							{ Color = Color3.fromHex("FF762D") }
						)
						fightPulse:Play()
					end
				end
			else
				stopPulse()
				turnInk.Color = Color3.fromHex("101622")
			end
			if board.phase == "Result" then
				mode.Text = if board.winner then shortName(board.winner) .. " WINS!" else "DRAW!"
				mode.TextColor3 = if board.winner then YELLOW else WHITE
				position(mode, 0.12, 0.02, 0.76, 0.13)
				if shownPhase ~= "Result" and moved then
					modeScale.Scale = 1.4
					PopupKit.tween(modeScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
				end
			else
				mode.Text = board.mode
				mode.TextColor3 = WHITE
				modeScale.Scale = 1
				position(mode, 0.2, 0.025, 0.6, 0.105)
			end
			local nextTurn = if phase == "Fight"
				then "FIGHT!"
				elseif board.phase == "Build" then (if board.rolling and board.round == 1
					then "Rolling…"
					else `Turn {board.round}/{board.rounds}`)
				else `Turn {Config.CardsPerPlayer}/{Config.CardsPerPlayer}`
			if board.phase ~= "Result" and turn.Text ~= nextTurn and moved then
				turnScale.Scale = 0.9
				PopupKit.tween(turnScale, 0.21, { Scale = 1 }, Enum.EasingStyle.Back)
			end
			turn.Text = nextTurn
			turn.Visible = phase ~= "Result"
			shownPhase = phase
			for side, slots in sides do
				for index, slot in slots do
					drawSlot(slot, board.sides[side].slots[Categories[index].id], moved)
				end
			end
		end,
		Hide = function()
			shownPhase = nil
			stopPulse()
		end,
		Flicker = function()
			for _, segment in parts do
				segment.BackgroundTransparency = 0.29
				PopupKit.tween(segment, 0.16, { BackgroundTransparency = 0 })
			end
		end,
	}
end

return TableBuildBoard
