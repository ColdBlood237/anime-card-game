--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local MatchTools = require(ReplicatedStorage.Shared.MatchTools)
local Kit = require(script.Parent.PopupKit)
local ShopArt = require(script.Parent.ShopArt)
local Style = require(script.Parent.Style)

local WHITE = Color3.new(1, 1, 1)
local WIDTH = 520
local ROW_HEIGHT = 70
local GAP = 10
local INSET = 8
local HEADING_HEIGHT = 38
local HOVER = { scale = 1.1, tilt = -4, seconds = 0.1 }
local BUY_HOVER = { scale = 1.1, tilt = -8, seconds = 0.1 }
local GRAY = { Style.Colors.grey, Style.Colors.greyDark }
local PURPLE = { Color3.fromRGB(182, 101, 255), Color3.fromRGB(116, 49, 205) }

type Profile = Catalog.TitleOwnership & { title: string }
type Callbacks = {
	onEquip: (string) -> (),
	onBuy: (number) -> (),
	onClose: () -> (),
	onTimeout: () -> (),
}
type Row = {
	title: Catalog.Title,
	slot: Frame,
	name: TextLabel,
	caption: TextLabel,
	status: Kit.Chunky,
	buy: Kit.Chunky,
	productId: number,
	scale: UIScale,
	spark: TextLabel,
	shimmer: UIGradient?,
	unlocked: boolean,
	equipped: boolean,
	motion: Tween?,
	sparkMotion: Tween?,
	shimmerMotion: Tween?,
}
export type View = {
	Open: (Profile?) -> (),
	Update: (Profile?, string?) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

local TitlesView = {}

local function stopRow(row: Row)
	if row.motion then
		row.motion:Cancel()
	end
	if row.sparkMotion then
		row.sparkMotion:Cancel()
	end
	row.scale.Scale = 1
	row.spark.TextTransparency = 1
	row.spark.TextStrokeTransparency = 1
end

local function popRow(row: Row, unlocked: boolean)
	stopRow(row)
	row.scale.Scale = 1.05
	row.motion = Kit.tween(row.scale, 0.15, { Scale = 1 })
	if unlocked then
		row.spark.TextTransparency = 0
		row.spark.TextStrokeTransparency = 0.25
		row.spark.Position = UDim2.fromOffset(9, 20)
		row.sparkMotion = Kit.tween(row.spark, 0.42, {
			Position = UDim2.fromOffset(3, 0),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
	end
end

function TitlesView.new(parent: Instance, callbacks: Callbacks): View
	local root = Kit.frame(parent, "Titles", UDim2.new(), UDim2.fromScale(1, 1))
	root.BackgroundTransparency = 1
	root.Visible = false
	root.ZIndex = 20
	local holder = Kit.frame(root, "Holder", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDTH, 630))
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	local fit = Instance.new("UIScale")
	fit.Parent = holder
	local popup = Kit.frame(holder, "Popup", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.BackgroundColor3 = Color3.fromRGB(13, 61, 43)
	popup.BackgroundTransparency = 0.24
	popup.Active = true
	Kit.corner(popup, 10)
	Kit.stroke(popup, 6)
	local pop = Instance.new("UIScale")
	pop.Parent = popup
	Kit.tiles(popup, 26 * 26, 0.94)

	local header = Kit.frame(popup, "Header", UDim2.new(), UDim2.new(1, 0, 0, 76))
	header.BackgroundTransparency = 1
	-- Keep the cyan fill behind the studs and controls, like the ladder row art.
	local headerFill = Kit.frame(header, "Fill", UDim2.new(), UDim2.fromScale(1, 1))
	Kit.corner(headerFill, 10)
	Kit.stroke(headerFill, 6)
	Kit.gradient(headerFill, Color3.fromRGB(112, 220, 255), Color3.fromRGB(0, 163, 205))
	Kit.tiles(headerFill, 65)
	local heading = Kit.text(header, "Heading", 51, WHITE, 5)
	heading.Text = "TITLES"
	heading.TextXAlignment = Enum.TextXAlignment.Left
	heading.Position = UDim2.fromOffset(20, 5)
	heading.Size = UDim2.new(0.65, 0, 1, -10)
	local close = Kit.chunky(
		header,
		"Close",
		"X",
		{ Color3.fromRGB(255, 70, 160), Color3.fromRGB(214, 20, 70) },
		39,
		HOVER,
		callbacks.onClose
	)
	close.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	close.hitbox.Position = UDim2.new(1, -12, 0.5, 0)
	close.hitbox.ZIndex = 2
	local border = Kit.frame(close.visual, "InnerBorder", UDim2.fromOffset(5, 5), UDim2.new(1, -10, 1, -10))
	border.BackgroundTransparency = 1
	Kit.corner(border, 5)
	Kit.stroke(border, 2, Color3.fromRGB(255, 190, 220))

	local list = Instance.new("ScrollingFrame")
	list.Name = "Ladder"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ScrollBarThickness = 5
	list.ScrollBarImageColor3 = Color3.fromRGB(211, 245, 226)
	list.ElasticBehavior = Enum.ElasticBehavior.Never
	list.Parent = popup
	local wins = Kit.text(list, "WinsHeading", 33, WHITE, 4)
	wins.Position = UDim2.fromOffset(0, INSET)
	wins.Size = UDim2.new(1, -INSET, 0, HEADING_HEIGHT)
	wins.Text = "WINS"
	Kit.gradient(wins, Color3.fromRGB(255, 241, 134), Color3.fromRGB(255, 176, 55))

	local open = false
	local needsFocus = false
	local pending: string? = nil
	local requestVersion = 0
	local profile: Profile? = nil
	local rowHeight = ROW_HEIGHT
	local hitSize = 54
	local opening: Tween? = nil
	local rows: { Row } = {}
	local firstRowY = INSET + HEADING_HEIGHT + GAP
	local canShowProducts = game.GameId == MatchTools.UniverseId or RunService:IsStudio()

	local function paint(row: Row)
		local title = row.title
		local bundle = title.wins == nil
		local showStatus = profile ~= nil and (not bundle or row.unlocked)
		local showBuy = showStatus and not row.unlocked and row.productId > 0
		local statusWidth = if showBuy then 120 else 144
		local rightSpace = if showBuy then hitSize + 14 else 0
		local nameSpace = if showStatus then statusWidth + rightSpace + 45 else 42
		local showCaption = bundle and not row.unlocked and title.id == "vip"
		row.name.Size = UDim2.new(1, -nameSpace, 1, if showCaption then -26 else -10)
		row.caption.Visible = showCaption

		local status = row.status
		status.hitbox.Visible = showStatus
		status.hitbox.Selectable = row.unlocked and not row.equipped
		status.hitbox.Position = UDim2.new(1, -14 - rightSpace, 0.5, 0)
		status.hitbox.Size = UDim2.fromOffset(statusWidth, hitSize)
		status.SetColors(if row.unlocked then Kit.GREEN else GRAY)
		local threshold = title.wins or 0
		status.SetText(
			if pending == title.id
				then "…"
				elseif row.equipped then "EQUIPPED"
				elseif row.unlocked then "EQUIP"
				elseif threshold >= 100 then string.format("LOCKED\n(%d)", threshold)
				else string.format("LOCKED (%d)", threshold)
		)
		row.buy.hitbox.Visible = showBuy
		row.buy.hitbox.Size = UDim2.fromOffset(hitSize, hitSize)
	end

	for _, title in Catalog.Titles do
		local slot = Kit.frame(list, title.id, UDim2.new(), UDim2.new())
		slot.BackgroundTransparency = 1
		local art = Kit.frame(slot, "Row", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.BackgroundColor3 = Color3.fromRGB(11, 76, 50)
		art.BackgroundTransparency = 0.3
		Kit.corner(art, 8)
		Kit.stroke(art, 4)
		local rowScale = Instance.new("UIScale")
		rowScale.Parent = art
		local name = Kit.text(art, "Name", 36, title.color or WHITE, 3.5)
		name.Text = title.name
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Position = UDim2.fromOffset(20, 5)
		local shimmer: UIGradient? = nil
		local colors = title.gradient
		if colors then
			local fill = Kit.gradient(name, colors[1], colors[2], if title.shimmer then 15 else 90)
			if title.shimmer then
				fill.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, colors[1]),
					ColorSequenceKeypoint.new(0.46, colors[1]),
					ColorSequenceKeypoint.new(0.56, WHITE),
					ColorSequenceKeypoint.new(0.66, colors[2]),
					ColorSequenceKeypoint.new(1, colors[2]),
				})
				shimmer = fill
			end
		end
		local caption = Kit.text(art, "Bundle", 19, Color3.fromRGB(218, 234, 224), 2)
		caption.Text = "From VIP Bundle"
		caption.TextXAlignment = Enum.TextXAlignment.Left
		caption.Position = UDim2.new(0, 21, 1, -24)
		caption.Size = UDim2.new(1, -42, 0, 20)
		local spark = Kit.text(art, "UnlockSpark", 23, Color3.fromRGB(255, 244, 154))
		spark:ClearAllChildren()
		spark.Text = "✦"
		spark.TextTransparency = 1
		spark.TextStrokeColor3 = Style.Colors.navy
		spark.Size = UDim2.fromOffset(24, 24)
		spark.ZIndex = 8
		local id = title.id
		local row: Row
		local status = Kit.chunky(art, "Status", "", Kit.GREEN, 25, HOVER, function()
			if not profile or not row.unlocked or row.equipped or pending then
				return
			end
			pending = id
			requestVersion += 1
			local version = requestVersion
			paint(row)
			callbacks.onEquip(id)
			task.delay(2, function()
				if version == requestVersion and pending == id then
					pending = nil
					paint(row)
					if open then
						callbacks.onTimeout()
					end
				end
			end)
		end)
		status.hitbox.AnchorPoint = Vector2.new(1, 0.5)
		local productId = if canShowProducts then MatchTools.TitleProductIds[id] or 0 else 0
		local buy = Kit.chunky(art, "BuyWithRobux", "", PURPLE, 22, BUY_HOVER, function()
			if profile and not row.unlocked and productId > 0 then
				callbacks.onBuy(productId)
			end
		end)
		buy.hitbox.AnchorPoint = Vector2.new(1, 0.5)
		buy.hitbox.Position = UDim2.new(1, -14, 0.5, 0)
		local icon = ShopArt.Image(buy.visual, "robux")
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(0.55, 0.55)
		icon.ZIndex = 4
		row = {
			title = title,
			slot = slot,
			name = name,
			caption = caption,
			status = status,
			buy = buy,
			productId = productId,
			scale = rowScale,
			spark = spark,
			shimmer = shimmer,
			unlocked = false,
			equipped = false,
		}
		table.insert(rows, row)
	end

	local function fitToScreen()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local compact = size.X < 700 or (UserInputService.TouchEnabled and size.Y < 525)
		local width = if compact then math.min(size.X * 0.9, WIDTH * 1.2) else math.max(360, size.X * 0.38)
		local scale = width / WIDTH
		hitSize = math.max(54, math.ceil(44 / scale))
		rowHeight = math.max(ROW_HEIGHT, hitSize + 16)
		local headerHeight = math.max(76, hitSize + 16)
		fit.Scale = scale
		holder.Size = UDim2.fromOffset(WIDTH, math.min(size.Y * 0.92 / scale, 670))
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		close.hitbox.Size = UDim2.fromOffset(hitSize, hitSize)
		list.Position = UDim2.fromOffset(9, headerHeight + 7)
		list.Size = UDim2.new(1, -18, 1, -headerHeight - 14)
		list.CanvasSize = UDim2.fromOffset(0, firstRowY + #rows * (rowHeight + GAP))
		for i, row in rows do
			row.slot.Position = UDim2.fromOffset(INSET, firstRowY + (i - 1) * (rowHeight + GAP))
			row.slot.Size = UDim2.new(1, -2 * INSET - 9, 0, rowHeight)
			paint(row)
		end
	end

	local function refreshMotion()
		if not open or Kit.reduced() then
			if opening then
				opening:Cancel()
			end
			pop.Scale = 1
			close.Rest()
		end
		for _, row in rows do
			local fill = row.shimmer
			if not open or Kit.reduced() then
				stopRow(row)
				row.status.Rest()
				row.buy.Rest()
				if row.shimmerMotion then
					row.shimmerMotion:Cancel()
					row.shimmerMotion = nil
				end
				if fill then
					fill.Offset = Vector2.zero
				end
			elseif fill and not row.shimmerMotion then
				fill.Offset = Vector2.new(-0.2, 0)
				row.shimmerMotion = TweenService:Create(
					fill,
					TweenInfo.new(3.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Offset = Vector2.new(0.2, 0) }
				)
				row.shimmerMotion:Play()
			end
		end
	end

	local view = {} :: View
	function view.Update(data: Profile?, titleResult: string?)
		local previous = profile
		profile = data
		if pending and titleResult == pending then
			pending = nil
		end
		if not open then
			return
		end
		for i, row in rows do
			local unlocked = data ~= nil and Catalog.OwnsTitle(data, row.title)
			local equipped = data ~= nil and data.title == row.title.id
			local newlyUnlocked = unlocked and not row.unlocked
			if
				previous
				and not needsFocus
				and not Kit.reduced()
				and (newlyUnlocked or (equipped and not row.equipped))
			then
				popRow(row, newlyUnlocked)
			end
			if needsFocus and equipped then
				local y = if i <= 2 then 0 else firstRowY + (i - 2) * (rowHeight + GAP) - INSET
				list.CanvasPosition = Vector2.new(0, y)
			end
			row.unlocked, row.equipped = unlocked, equipped
			paint(row)
		end
		if data then
			needsFocus = false
		end
	end

	function view.Open(data: Profile?)
		if open then
			view.Update(data)
			return
		end
		open, needsFocus = true, true
		root.Visible = true
		fitToScreen()
		list.CanvasPosition = Vector2.zero
		view.Update(data)
		refreshMotion()
		if not Kit.reduced() then
			pop.Scale = 0.6
			opening = Kit.tween(pop, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end

	function view.Close()
		if open then
			open = false
			root.Visible = false
			refreshMotion()
		end
	end

	function view.IsOpen(): boolean
		return open
	end

	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToScreen)
	Players.LocalPlayer:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(refreshMotion)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if open and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
			callbacks.onClose()
		end
	end)
	return view
end

return TitlesView
