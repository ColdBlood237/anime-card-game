--!strict
-- Controls for players waiting at a table.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local LobbyCatalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Style = require(script.Parent.Style)

local me = Players.LocalPlayer
local OUTLINE = Style.Colors.navy

-- Sizes measured on the reference (846 x 535 screenshot), in its pixels.
local DESIGN_HEIGHT = 535
local STACK = Vector2.new(280, 142)
local STACK_BOTTOM = 46 -- gap under LEAVE
local AI_BUTTON = Vector2.new(222, 62)
local MIN_SCALE = 0.66 -- keeps the smallest button ~33 px tall on a small phone
local MAX_SCALE = 1.3

local COLORS: { [string]: { Color3 } } = {
	yellow = { Color3.fromRGB(255, 232, 80), Color3.fromRGB(245, 178, 0) },
	red = { Color3.fromRGB(255, 84, 110), Color3.fromRGB(214, 26, 60) },
	lime = { Color3.fromRGB(176, 240, 70), Color3.fromRGB(88, 184, 16) },
}

export type Callbacks = {
	onPlayWithAi: () -> (),
	onHowToPlay: () -> (),
	onInvite: () -> (),
	onLeave: () -> (),
}
export type View = {
	root: Frame,
	Set: (visible: boolean, canPlayWithAi: boolean) -> (),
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
	onActivate: () -> (),
	subtitle: string?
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
	if subtitle then
		label.Position = UDim2.fromScale(0.5, 0.31)
		label.Size = UDim2.new(1, -16, 0.43, 0)
		local reward = outlinedText(art, "Reward", Style.Colors.yellow, 2)
		reward.AnchorPoint = Vector2.new(0.5, 0.5)
		reward.Position = UDim2.fromScale(0.5, 0.73)
		reward.Size = UDim2.new(1, -16, 0.33, 0)
		reward.Text = subtitle
		reward.ZIndex = 2
	end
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
	button(
		stack,
		"Invite",
		"INVITE FRIENDS",
		COLORS.yellow,
		UDim2.fromScale(0.5, 0),
		Vector2.new(274, 62),
		callbacks.onInvite
	)
	button(stack, "Leave", "LEAVE", COLORS.red, UDim2.new(0.5, 0, 0, 82), Vector2.new(228, 60), callbacks.onLeave)

	local ai = button(
		root,
		"PlayWithAi",
		"PLAY WITH AI",
		COLORS.lime,
		UDim2.fromScale(0.85, 0.47),
		AI_BUTTON,
		callbacks.onPlayWithAi,
		"WIN +$" .. LobbyCatalog.Settings.botWinCash
	)
	local aiScale = Instance.new("UIScale")
	aiScale.Parent = ai
	local howTo = button(
		root,
		"HowToPlay",
		"HOW TO PLAY",
		COLORS.yellow,
		UDim2.fromScale(0.85, 0.60),
		Vector2.new(186, 48),
		callbacks.onHowToPlay
	)
	local howScale = Instance.new("UIScale")
	howScale.Parent = howTo

	-- Fit to the screen: reference proportions, scaled by height, with a floor so every
	-- action stays tappable on a small landscape phone.
	local function layout()
		local size = root.AbsoluteSize
		if size.Y < 1 then
			return
		end
		local s = math.clamp(size.Y / DESIGN_HEIGHT, MIN_SCALE, MAX_SCALE)
		stackScale.Scale = s
		aiScale.Scale = s
		howScale.Scale = s
		ai.Position = UDim2.new(0, math.min(size.X * 0.85, size.X - AI_BUTTON.X * s / 2 - 8), 0.47, 0)
		local aiX = math.min(size.X * 0.85, size.X - AI_BUTTON.X * s / 2 - 8)
		local howX = math.max(186 * s / 2 + 8, aiX - (AI_BUTTON.X + 186) * s / 2 - 8)
		howTo.Position = UDim2.new(0, howX, 0.47, 0)
		stack.Position = UDim2.new(0.5, 0, 1, -math.floor(STACK_BOTTOM * s))
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	local view = {} :: View
	view.root = root
	function view.Set(visible: boolean, canPlayWithAi: boolean)
		root.Visible = visible
		ai.Visible = canPlayWithAi
		howTo.Visible = canPlayWithAi
		if visible then
			layout()
		end
	end
	return view
end

return TableWaitView
