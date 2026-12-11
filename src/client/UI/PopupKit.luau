--!strict
-- Shared building blocks for the lobby popups (Rewards, Shop) so they look and move as one
-- family: outlined text, gradients, the tiled header texture, the Robux price badge and
-- the chunky button (fixed hitbox; the art grows and tilts on hover, stays tilted while
-- hovered, and squashes on press). Reduced effects (ReduceArenaEffects) turns motion off.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Style = require(script.Parent.Style)

local C = Style.Colors
local NAVY = C.navy
local WHITE = Color3.new(1, 1, 1)
local me = Players.LocalPlayer

local PopupKit = {}

local function reduced(): boolean
	return me:GetAttribute("ReduceArenaEffects") == true
end

local function tween(
	item: Instance,
	seconds: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local t = TweenService:Create(
		item,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or NAVY
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function gradient(parent: Instance, a: Color3, b: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(a, b)
	g.Rotation = rotation or 90
	g.Parent = parent
	return g
end

local function frame(parent: Instance, name: string, position: UDim2, size: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = WHITE
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function text(parent: Instance, name: string, maxSize: number, color: Color3, outline: number?): TextLabel
	local label = Style.Text(parent, name, maxSize, color)
	label.ZIndex = 3
	local s = label:FindFirstChildOfClass("UIStroke")
	if s and outline then
		s.Thickness = outline
	end
	return label
end

local function spin(image: GuiObject, list: { Tween })
	if reduced() then
		image.Rotation = 0
		return
	end
	image.Rotation = 0
	local t = TweenService:Create(
		image,
		TweenInfo.new(9, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
		{ Rotation = 360 }
	)
	t:Play()
	table.insert(list, t)
end

-- The faint raised-tile texture used on popup headers and bodies.
local function tiles(parent: Instance, count: number?, transparency: number?): Frame
	local holder = frame(parent, "Tiles", UDim2.fromOffset(6, 6), UDim2.new(1, -12, 1, -12))
	holder.BackgroundTransparency = 1
	holder.ClipsDescendants = true
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(20, 20)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.Parent = holder
	for _ = 1, count or 33 * 3 do
		local tile = frame(holder, "Tile", UDim2.new(), UDim2.new())
		tile.BackgroundTransparency = transparency or 0.88
		corner(tile, 4)
	end
	return holder
end

export type Hover = { scale: number, tilt: number, seconds: number?, preferredInput: boolean?, pressSeconds: number? }
export type Chunky = {
	hitbox: TextButton,
	visual: Frame,
	label: TextLabel,
	SetEnabled: (boolean) -> (),
	SetColors: ({ Color3 }) -> (),
	SetText: (string) -> (),
	outline: UIStroke,
	Rest: () -> (),
}

-- A chunky button: the hitbox never moves; its art grows (and tilts) on hover, stays
-- tilted while hovered, and squashes on press.
local function chunky(
	parent: Instance,
	name: string,
	label: string,
	colors: { Color3 },
	maxText: number,
	hover: Hover,
	onActivate: () -> ()
): Chunky
	local hitbox = Instance.new("TextButton")
	hitbox.Name = name
	hitbox.Text = ""
	hitbox.AutoButtonColor = false
	hitbox.BackgroundTransparency = 1
	hitbox.Parent = parent
	local visual = frame(hitbox, "Visual", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	corner(visual, 8)
	local outline = stroke(visual, 4)
	local fill = gradient(visual, colors[1], colors[2])
	local gloss = frame(visual, "Gloss", UDim2.fromOffset(5, 4), UDim2.new(1, -10, 0.38, 0))
	gloss.BackgroundTransparency = 0.75
	corner(gloss, 5)
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	local caption = text(visual, "Label", maxText, WHITE)
	caption.AnchorPoint = Vector2.new(0.5, 0.5)
	caption.Position = UDim2.fromScale(0.5, 0.52)
	caption.Size = UDim2.new(1, -14, 1, -12)
	caption.Text = label

	local enabled, hovering, focused, base = true, false, false, colors
	local rotate: Tween?, grow: Tween?
	local function isHovering(): boolean
		if not hover.preferredInput then
			return hovering
		end
		local input = UserInputService.PreferredInput
		return (input == Enum.PreferredInput.KeyboardAndMouse and hovering)
			or ((input == Enum.PreferredInput.Gamepad or input == Enum.PreferredInput.MicroGamepad) and focused)
	end
	local function to(s: number, r: number, seconds: number)
		if rotate then
			rotate:Cancel()
		end
		if grow then
			grow:Cancel()
		end
		if reduced() then
			visual.Rotation, scale.Scale = 0, 1
			return
		end
		if seconds == 0 then
			visual.Rotation, scale.Scale = r, s
			return
		end
		rotate = tween(visual, seconds, { Rotation = r })
		grow = tween(scale, seconds, { Scale = s })
	end
	local function refreshHover()
		if enabled and isHovering() then
			to(hover.scale, hover.tilt, hover.seconds or 0.08)
		else
			to(1, 0, hover.seconds or 0.08)
		end
	end
	hitbox.MouseEnter:Connect(function()
		hovering = true
		if enabled then
			refreshHover()
		end
	end)
	hitbox.MouseLeave:Connect(function()
		hovering = false
		refreshHover()
	end)
	if hover.preferredInput then
		hitbox.SelectionGained:Connect(function()
			focused = true
			refreshHover()
		end)
		hitbox.SelectionLost:Connect(function()
			focused = false
			refreshHover()
		end)
		local inputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshHover)
		hitbox.Destroying:Connect(function()
			inputChanged:Disconnect()
		end)
	end
	hitbox.Activated:Connect(function(input: InputObject)
		if not enabled then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			hovering = false
		end
		if not reduced() then
			if grow then
				grow:Cancel()
			end
			scale.Scale = 0.92
			local keepHover = input.UserInputType ~= Enum.UserInputType.Touch and isHovering()
			grow = tween(scale, hover.pressSeconds or 0.14, { Scale = if keepHover then hover.scale else 1 })
			if not keepHover and not hover.preferredInput then
				to(1, 0, hover.pressSeconds or 0.1)
			end
		end
		onActivate()
	end)
	local item = {} :: Chunky
	item.hitbox, item.visual, item.label, item.outline = hitbox, visual, caption, outline
	function item.Rest()
		hovering = false
		focused = false
		if rotate then
			rotate:Cancel()
		end
		if grow then
			grow:Cancel()
		end
		visual.Rotation, scale.Scale = 0, 1
	end
	function item.SetColors(newColors: { Color3 })
		base = newColors
		if enabled then
			fill.Color = ColorSequence.new(newColors[1], newColors[2])
		end
	end
	function item.SetEnabled(on: boolean)
		enabled = on
		hitbox.Interactable = on
		if hover.preferredInput then
			hitbox.Selectable = on
		end
		fill.Color = if on then ColorSequence.new(base[1], base[2]) else ColorSequence.new(C.grey, C.greyDark)
		if not on then
			to(1, 0, if hover.preferredInput then 0 else 0.08)
		end
	end
	function item.SetText(value: string)
		caption.Text = value
	end
	return item
end

local GREEN = { Color3.fromRGB(150, 250, 90), Color3.fromRGB(60, 180, 40) }
local BLUE = { Color3.fromRGB(80, 160, 255), Color3.fromRGB(30, 95, 230) }
local YELLOW = { Color3.fromRGB(255, 232, 90), Color3.fromRGB(242, 170, 20) }
local RED = { Color3.fromRGB(255, 90, 100), C.redDark }
local TAB_ON = { Color3.fromRGB(150, 245, 110), Color3.fromRGB(50, 180, 60) }
local TAB_OFF = { Color3.fromRGB(46, 130, 60), Color3.fromRGB(20, 84, 36) }
local BUTTON_HOVER = { scale = 1.08, tilt = -4 }

-- A Robux price badge on a button's top-right corner.
local function priceBadge(button: Chunky, robux: number): TextLabel
	local badge = frame(button.hitbox, "Price", UDim2.new(1, -8, 0, -14), UDim2.fromOffset(70, 30))
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.BackgroundColor3 = Color3.fromRGB(30, 190, 90)
	badge.ZIndex = 4
	corner(badge, 15)
	stroke(badge, 3)
	local t = text(badge, "Robux", 22, WHITE)
	t.Size = UDim2.fromScale(1, 1)
	t.Text = "R$" .. robux
	t.ZIndex = 5
	return t
end

PopupKit.reduced = reduced
PopupKit.tween = tween
PopupKit.corner = corner
PopupKit.stroke = stroke
PopupKit.gradient = gradient
PopupKit.frame = frame
PopupKit.text = text
PopupKit.spin = spin
PopupKit.tiles = tiles
PopupKit.chunky = chunky
PopupKit.priceBadge = priceBadge
PopupKit.GREEN = GREEN
PopupKit.BLUE = BLUE
PopupKit.YELLOW = YELLOW
PopupKit.RED = RED
PopupKit.TAB_ON = TAB_ON
PopupKit.TAB_OFF = TAB_OFF
PopupKit.BUTTON_HOVER = BUTTON_HOVER

return PopupKit
