--!strict
-- The controls a seated player sees while their table waits for a match (screen space,
-- like the reference): a centred stack of CHANGE MODE, INVITE FRIENDS and LEAVE over the
-- near side of the table, and a "TIRED OF WAITING? / FIGHT WITH AI / PLAY!" callout to
-- its right. The mode, seat count and reward stay on the table's own floating HUD
-- (TableService), so nothing jumps when someone sits.
--
-- Motion, from the reference clip (table_hud_player_waiting.mp4, 60 fps): the controls
-- stay fixed on screen while the player orbits the camera freely (no scripted camera),
-- and nothing slides in or out or animates while idle; the one flash at 6.50 s is a
-- whole-screen haze from the recording, not UI. So the controls appear and disappear at
-- once, and the only motion is a short press squash on the button's art (fixed hitbox),
-- skipped with reduced effects.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Style = require(script.Parent.Style)

local me = Players.LocalPlayer
local OUTLINE = Style.Colors.navy

-- Sizes measured on the reference (846 x 535 screenshot), in its pixels.
local DESIGN_HEIGHT = 535
local STACK = Vector2.new(280, 214)
local STACK_BOTTOM = 46 -- gap under LEAVE
local CALLOUT = Vector2.new(250, 128)
local CALLOUT_X = 0.851 -- centre of the callout, share of the screen width
local CALLOUT_Y = 0.342 -- top of the callout, share of the screen height
local MIN_SCALE = 0.66 -- keeps the smallest button ~33 px tall on a small phone
local MAX_SCALE = 1.3

local COLORS: { [string]: { Color3 } } = {
	blue = { Color3.fromRGB(70, 150, 255), Color3.fromRGB(24, 92, 230) },
	yellow = { Color3.fromRGB(255, 232, 80), Color3.fromRGB(245, 178, 0) },
	red = { Color3.fromRGB(255, 84, 110), Color3.fromRGB(214, 26, 60) },
	lime = { Color3.fromRGB(176, 240, 70), Color3.fromRGB(88, 184, 16) },
}

export type Callbacks = {
	onMode: () -> (),
	onInvite: () -> (),
	onLeave: () -> (),
	onPractice: () -> (),
}
export type Show = {
	visible: boolean,
	canChangeMode: boolean, -- server rule: alone at a two-seat table
	canPractice: boolean, -- server rule: alone at a two-seat table
}
export type View = {
	root: Frame,
	Set: (show: Show) -> (),
}

local TableWaitView = {}

local function reduced(): boolean
	return me:GetAttribute("ReduceArenaEffects") == true
end

local function outlinedText(parent: Instance, name: string, color: Color3, thickness: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = Style.TitleFont
	label.TextScaled = true
	label.TextColor3 = color
	local outline = Instance.new("UIStroke")
	outline.Color = OUTLINE
	outline.Thickness = thickness
	outline.LineJoinMode = Enum.LineJoinMode.Round
	outline.Parent = label
	label.Parent = parent
	return label
end

-- A glossy rectangular button. The hitbox stays still; its art squashes on press.
local function button(
	parent: Instance,
	name: string,
	text: string,
	colors: { Color3 },
	position: UDim2,
	size: Vector2,
	onActivate: () -> ()
): TextButton
	local hitbox = Instance.new("TextButton")
	hitbox.Name = name
	hitbox.Text = ""
	hitbox.AutoButtonColor = false
	hitbox.BackgroundTransparency = 1
	hitbox.AnchorPoint = Vector2.new(0.5, 0)
	hitbox.Position = position
	hitbox.Size = UDim2.fromOffset(size.X, size.Y)
	hitbox.Parent = parent
	local art = Instance.new("Frame")
	art.Name = "Art"
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.Size = UDim2.fromScale(1, 1)
	art.BackgroundColor3 = Color3.new(1, 1, 1)
	art.BorderSizePixel = 0
	art.Parent = hitbox
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = art
	local edge = Instance.new("UIStroke")
	edge.Color = OUTLINE
	edge.Thickness = 3
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = art
	local fill = Instance.new("UIGradient")
	fill.Color = ColorSequence.new(colors[1], colors[2])
	fill.Rotation = 90
	fill.Parent = art
	local gloss = Instance.new("Frame") -- glossy top band
	gloss.Name = "Gloss"
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.Position = UDim2.fromOffset(4, 3)
	gloss.Size = UDim2.new(1, -8, 0.4, 0)
	gloss.Parent = art
	local glossCorner = Instance.new("UICorner")
	glossCorner.CornerRadius = UDim.new(0, 3)
	glossCorner.Parent = gloss
	local label = outlinedText(art, "Label", Color3.new(1, 1, 1), 3)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.52)
	label.Size = UDim2.new(1, -16, 0.62, 0)
	label.Text = text
	label.ZIndex = 2
	local squash = Instance.new("UIScale")
	squash.Parent = art
	local motion: Tween? = nil
	hitbox.Activated:Connect(function()
		if not reduced() then
			if motion then
				motion:Cancel()
			end
			squash.Scale = 0.92
			motion = TweenService:Create(
				squash,
				TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			if motion then
				motion:Play()
			end
		end
		onActivate()
	end)
	return hitbox
end

function TableWaitView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "TableWait"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.Parent = parent

	-- Main stack, centred over the near side of the table.
	local stack = Instance.new("Frame")
	stack.Name = "Stack"
	stack.BackgroundTransparency = 1
	stack.AnchorPoint = Vector2.new(0.5, 1)
	stack.Size = UDim2.fromOffset(STACK.X, STACK.Y)
	stack.Parent = root
	local stackScale = Instance.new("UIScale")
	stackScale.Parent = stack
	local mode = button(
		stack,
		"ChangeMode",
		"CHANGE MODE",
		COLORS.blue,
		UDim2.fromScale(0.5, 0),
		Vector2.new(206, 50),
		callbacks.onMode
	)
	button(
		stack,
		"Invite",
		"INVITE FRIENDS",
		COLORS.yellow,
		UDim2.new(0.5, 0, 0, 72),
		Vector2.new(274, 62),
		callbacks.onInvite
	)
	button(stack, "Leave", "LEAVE", COLORS.red, UDim2.new(0.5, 0, 0, 154), Vector2.new(228, 60), callbacks.onLeave)

	-- Practice callout, to the right of the stack.
	local callout = Instance.new("Frame")
	callout.Name = "Practice"
	callout.BackgroundTransparency = 1
	callout.AnchorPoint = Vector2.new(0.5, 0)
	callout.Size = UDim2.fromOffset(CALLOUT.X, CALLOUT.Y)
	callout.Parent = root
	local calloutScale = Instance.new("UIScale")
	calloutScale.Parent = callout
	local tired = outlinedText(callout, "Tired", Color3.new(1, 1, 1), 3)
	tired.Size = UDim2.new(1, 0, 0, 26)
	tired.Text = "TIRED OF WAITING?"
	local fight = outlinedText(callout, "Fight", Color3.fromRGB(255, 150, 30), 3)
	fight.Position = UDim2.fromOffset(0, 26)
	fight.Size = UDim2.new(1, 0, 0, 34)
	fight.Text = "FIGHT WITH AI"
	button(callout, "Play", "PLAY!", COLORS.lime, UDim2.new(0.5, 0, 0, 66), Vector2.new(206, 62), callbacks.onPractice)

	-- Fit to the screen: reference proportions, scaled by height, with a floor so every
	-- action stays tappable on a small landscape phone.
	local function layout()
		local size = root.AbsoluteSize
		if size.Y < 1 then
			return
		end
		local s = math.clamp(size.Y / DESIGN_HEIGHT, MIN_SCALE, MAX_SCALE)
		stackScale.Scale = s
		calloutScale.Scale = s
		stack.Position = UDim2.new(0.5, 0, 1, -math.floor(STACK_BOTTOM * s))
		-- Keep the callout clear of the stack: centre it in the space to the stack's right
		-- when the screen is too narrow for the reference spot.
		local stackRight = size.X / 2 + STACK.X * s / 2
		local wanted = size.X * CALLOUT_X
		local half = CALLOUT.X * s / 2
		local x = if wanted - half < stackRight + 8 then (stackRight + size.X) / 2 else wanted
		callout.Position = UDim2.new(0, math.floor(x), CALLOUT_Y, 0)
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	local view = {} :: View
	view.root = root
	function view.Set(show: Show)
		root.Visible = show.visible
		mode.Visible = show.canChangeMode
		callout.Visible = show.canPractice
		if show.visible then
			layout()
		end
	end
	return view
end

return TableWaitView
