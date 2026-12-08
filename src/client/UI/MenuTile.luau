--!strict
-- The big square lobby menu tiles (Free, Shop, Skins, Titles) on the left of the screen.
--
-- Structure: a fixed, invisible hitbox (never moves, so neighbours never shift and hover
-- is never lost) holding an inner Visual frame that grows and rocks, plus a count badge
-- and a sparkle that stay upright and are animated on their own.
--
-- Motion (tuned on the reference clip): hover grows the tile ~9% and rocks it gently
-- ±6° on a ~0.9 s cycle; leaving eases it back to neutral. Touch gives a quick
-- press-and-release bounce with no lingering hover. Idle: the icon bobs a couple of
-- pixels and the sparkle twinkles. Only one tile can be "hovered" at a time, so moving
-- the pointer quickly between tiles never leaves one tilted.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Style = require(script.Parent.Style)

local C = Style.Colors

-- Lobby icon atlas (source: assets/ui/lobby-icons.blend, built by assets/ui/lobby_icons.py).
local ATLAS = "rbxassetid://96403144128001"
local CELL = 256
local ICONS: { [string]: number } = { gift = 0, basket = 1, chair = 2, book = 3 }

local HOVER_SCALE = 1.09
local ROCK_ANGLE = 6
local ROCK_HALF_PERIOD = 0.45
local LIFT_SCALE = 1.06
local LIFT_ANGLE = 5
local LIFTED = UDim2.new(0.5, 0, 0.5, -4)

export type Options = {
	name: string,
	label: string,
	icon: string?, -- a cell of the lobby icon atlas...
	content: ((holder: Frame) -> ())?, -- ...or custom content (portrait, headshot) built here
	motion: ("rock" | "lift")?, -- hover: rocking (left rail) or a single lift and tilt (right rail)
	top: Color3,
	bottom: Color3,
	onActivate: () -> (),
}
export type Tile = { hitbox: TextButton, SetBadge: (count: number) -> () }

local MenuTile = {}

function MenuTile.Icon(parent: Instance, key: string?): ImageLabel
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Image = ATLAS
	icon.ImageRectOffset = Vector2.new((ICONS[key or "gift"] or 0) * CELL, 0)
	icon.ImageRectSize = Vector2.new(CELL, CELL)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = parent
	return icon
end

type Internal = { leave: () -> () }
local hovered: Internal? = nil -- the one tile currently rocking

local function tween(item: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?): Tween
	local t = TweenService:Create(item, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), props)
	t:Play()
	return t
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function sparkle(parent: Instance): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Sparkle"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.13, 0.12)
	holder.Size = UDim2.fromScale(0.2, 0.2)
	holder.ZIndex = 6
	for _, size in { Vector2.new(0.18, 1), Vector2.new(1, 0.18) } do
		local ray = Instance.new("Frame")
		ray.BackgroundColor3 = C.white
		ray.BorderSizePixel = 0
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(size.X, size.Y)
		ray.ZIndex = 6
		corner(ray, 6)
		ray.Parent = holder
	end
	local scale = Instance.new("UIScale")
	scale.Scale = 0.5
	scale.Parent = holder
	holder.Parent = parent
	-- Independent twinkle, offset per tile so they don't pulse together.
	task.delay(math.random() * 1.5, function()
		if holder.Parent then
			TweenService:Create(
				scale,
				TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, 0.6),
				{ Scale = 1 }
			):Play()
		end
	end)
	return holder
end

function MenuTile.new(parent: Instance, options: Options): Tile
	-- Fixed hitbox: the caller sizes and positions it; it never animates.
	local hitbox = Instance.new("TextButton")
	hitbox.Name = options.name
	hitbox.Text = ""
	hitbox.AutoButtonColor = false
	hitbox.BackgroundTransparency = 1
	hitbox.BorderSizePixel = 0
	hitbox.Parent = parent

	-- Everything that grows and rocks lives in Visual.
	local visual = Instance.new("Frame")
	visual.Name = "Visual"
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.Position = UDim2.fromScale(0.5, 0.5)
	visual.Size = UDim2.fromScale(1, 1)
	visual.BackgroundColor3 = C.white
	visual.BorderSizePixel = 0
	corner(visual, 16)
	local outline = Instance.new("UIStroke")
	outline.Color = C.navy
	outline.Thickness = 3.5
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Parent = visual
	local fill = Instance.new("UIGradient")
	fill.Color = ColorSequence.new(options.top, options.bottom)
	fill.Rotation = 90
	fill.Parent = visual
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	visual.Parent = hitbox

	-- Glossy bevel: a bright inner rim on top and a darker band at the bottom.
	local bevel = Instance.new("Frame")
	bevel.Name = "Bevel"
	bevel.BackgroundTransparency = 1
	bevel.Position = UDim2.fromOffset(4, 4)
	bevel.Size = UDim2.new(1, -8, 1, -8)
	corner(bevel, 13)
	local rim = Instance.new("UIStroke")
	rim.Color = C.white
	rim.Transparency = 0.55
	rim.Thickness = 2
	rim.Parent = bevel
	bevel.Parent = visual
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.BackgroundColor3 = C.navy
	shade.BackgroundTransparency = 0.72
	shade.BorderSizePixel = 0
	shade.Position = UDim2.fromScale(0, 0.7)
	shade.Size = UDim2.fromScale(1, 0.3)
	corner(shade, 16)
	shade.Parent = visual
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.BackgroundColor3 = C.white
	gloss.BackgroundTransparency = 0.8
	gloss.BorderSizePixel = 0
	gloss.Position = UDim2.fromScale(0.07, 0.05)
	gloss.Size = UDim2.fromScale(0.86, 0.3)
	corner(gloss, 12)
	gloss.Parent = visual

	-- Oversized icon that spills past the top edge (or custom content in a framed window).
	local icon = MenuTile.Icon(visual, options.icon)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.4)
	icon.Size = UDim2.fromScale(1.12, 1.12)
	icon.ZIndex = 3
	if options.content then
		icon.Image = ""
		local window = Instance.new("Frame")
		window.Name = "Window"
		window.AnchorPoint = Vector2.new(0.5, 0)
		window.Position = UDim2.fromScale(0.5, 0.08)
		window.Size = UDim2.fromScale(0.78, 0.62)
		window.BackgroundColor3 = C.navySoft
		window.BorderSizePixel = 0
		window.ClipsDescendants = true
		window.ZIndex = 3
		corner(window, 10)
		local frameStroke = Instance.new("UIStroke")
		frameStroke.Color = C.navy
		frameStroke.Thickness = 3
		frameStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		frameStroke.Parent = window
		window.Parent = visual
		options.content(window)
	end

	local label = Style.Text(visual, "Label", 30, C.white)
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 0.97)
	label.Size = UDim2.fromScale(0.94, 0.3)
	label.ZIndex = 4
	label.Text = string.upper(options.label)
	local labelStroke = label:FindFirstChildOfClass("UIStroke")
	if labelStroke then
		labelStroke.Thickness = 3
	end

	-- Upright extras (not inside Visual, so they don't tilt).
	sparkle(hitbox)
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(0.9, 0.08)
	badge.Size = UDim2.fromScale(0.36, 0.36)
	badge.BackgroundColor3 = C.red
	badge.BorderSizePixel = 0
	badge.ZIndex = 8
	badge.Visible = false
	corner(badge, 9)
	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Color = C.navy
	badgeStroke.Thickness = 3
	badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	badgeStroke.Parent = badge
	local badgeFill = Instance.new("UIGradient")
	badgeFill.Color = ColorSequence.new(Color3.fromRGB(255, 110, 110), C.redDark)
	badgeFill.Rotation = 90
	badgeFill.Parent = badge
	local count = Style.Text(badge, "Count", 26, C.white)
	count.Size = UDim2.fromScale(1, 1)
	count.ZIndex = 9
	local badgeScale = Instance.new("UIScale")
	badgeScale.Parent = badge
	badge.Parent = hitbox

	-- Idle: the icon bobs a little.
	task.delay(math.random() * 1.2, function()
		if icon.Parent then
			TweenService:Create(
				icon,
				TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Position = UDim2.new(0.5, 0, 0.4, -2) }
			):Play()
		end
	end)

	-- Hover and press. All motion tweens go through these two slots, so a new one
	-- always replaces the old one cleanly.
	local rockTween: Tween? = nil
	local scaleTween: Tween? = nil
	local function setRock(t: Tween?)
		if rockTween then
			rockTween:Cancel()
		end
		rockTween = t
	end
	local function setScale(t: Tween?)
		if scaleTween then
			scaleTween:Cancel()
		end
		scaleTween = t
	end

	local self: Internal = { leave = function() end }
	local function leave()
		if hovered == self then
			hovered = nil
		end
		setRock(tween(visual, 0.2, { Rotation = 0, Position = UDim2.fromScale(0.5, 0.5) }))
		setScale(tween(scale, 0.2, { Scale = 1 }))
	end
	self.leave = leave

	local function enter()
		if UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
			return -- touch never hovers
		end
		if hovered and hovered ~= self then
			hovered.leave()
		end
		hovered = self
		if options.motion == "lift" then
			-- Right rail: lift up a little, tilt once, hold until the pointer leaves.
			setScale(tween(scale, 0.18, { Scale = LIFT_SCALE }, Enum.EasingStyle.Back))
			setRock(tween(visual, 0.18, { Rotation = -LIFT_ANGLE, Position = LIFTED }, Enum.EasingStyle.Back))
			return
		end
		setScale(tween(scale, 0.18, { Scale = HOVER_SCALE }, Enum.EasingStyle.Back))
		-- Lean one way first, then rock back and forth until the pointer leaves.
		local lean = tween(visual, ROCK_HALF_PERIOD / 2, { Rotation = -ROCK_ANGLE }, Enum.EasingStyle.Sine)
		setRock(lean)
		lean.Completed:Connect(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed and rockTween == lean and hovered == self then
				local rock = TweenService:Create(
					visual,
					TweenInfo.new(ROCK_HALF_PERIOD, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Rotation = ROCK_ANGLE }
				)
				setRock(rock)
				rock:Play()
			end
		end)
	end

	local function bounce()
		-- Quick press-and-release, then back to the hover size (mouse) or neutral (touch).
		local rest = if hovered == self then HOVER_SCALE else 1
		local press = tween(scale, 0.07, { Scale = rest * 0.9 })
		setScale(press)
		press.Completed:Connect(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed and scaleTween == press then
				setScale(tween(scale, 0.22, { Scale = rest }, Enum.EasingStyle.Back))
			end
		end)
	end

	hitbox.MouseEnter:Connect(enter)
	hitbox.MouseLeave:Connect(leave)
	hitbox.SelectionGained:Connect(enter)
	hitbox.SelectionLost:Connect(leave)
	hitbox.Activated:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			leave()
		end
		bounce()
		options.onActivate()
	end)

	local shown = 0
	local function setBadge(n: number)
		if n == shown then
			return
		end
		shown = n
		badge.Visible = n > 0
		count.Text = if n > 9 then "9+" else tostring(n)
		if n > 0 then
			badgeScale.Scale = 0.5
			tween(badgeScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end

	return { hitbox = hitbox, SetBadge = setBadge }
end

return MenuTile
