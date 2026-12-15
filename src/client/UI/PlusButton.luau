--!strict
-- The small square "+" buttons next to the wallet (Friends Boost, cash).
--
-- Like MenuTile, the hitbox is fixed and only an inner Visual moves: hover scales it up
-- ~12% and tilts it −10° (held until the pointer leaves), leaving returns it to neutral,
-- touch gives a quick press-and-release. Only one PlusButton is "hovered" at a time, so
-- moving quickly between them never leaves one tilted or enlarged.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Style = require(script.Parent.Style)

local C = Style.Colors

local HOVER_SCALE = 1.12
local HOVER_ANGLE = -10

export type Kind = "yellow" | "green"
export type Button = { hitbox: TextButton, visual: Frame }

local PlusButton = {}

type Internal = { leave: () -> () }
local hovered: Internal? = nil

local COLORS: { [string]: { Color3 } } = {
	yellow = { Color3.fromRGB(255, 232, 102), C.yellowDark },
	green = { Color3.fromRGB(110, 240, 110), C.greenDark },
}

local function tween(item: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?): Tween
	local t = TweenService:Create(item, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), props)
	t:Play()
	return t
end

function PlusButton.new(parent: Instance, name: string, kind: Kind, onActivate: () -> ()): Button
	local hitbox = Instance.new("TextButton")
	hitbox.Name = name
	hitbox.Text = ""
	hitbox.AutoButtonColor = false
	hitbox.BackgroundTransparency = 1
	hitbox.BorderSizePixel = 0
	hitbox.Parent = parent

	local visual = Instance.new("Frame")
	visual.Name = "Visual"
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.Position = UDim2.fromScale(0.5, 0.5)
	visual.Size = UDim2.fromScale(1, 1)
	visual.BackgroundColor3 = C.white
	visual.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.14, 0)
	corner.Parent = visual
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.navy
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = visual
	local fill = Instance.new("UIGradient")
	fill.Color = ColorSequence.new(COLORS[kind][1], COLORS[kind][2])
	fill.Rotation = 90
	fill.Parent = visual
	local gloss = Instance.new("Frame")
	gloss.BackgroundColor3 = C.white
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.Position = UDim2.fromScale(0.1, 0.07)
	gloss.Size = UDim2.fromScale(0.8, 0.36)
	local glossCorner = Instance.new("UICorner")
	glossCorner.CornerRadius = UDim.new(0.3, 0)
	glossCorner.Parent = gloss
	gloss.Parent = visual
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	visual.Parent = hitbox

	-- The plus sign is live UI: a white "+" with a heavy navy outline.
	local plus = Style.Text(visual, "Plus", 60, C.white)
	plus.AnchorPoint = Vector2.new(0.5, 0.5)
	plus.Position = UDim2.fromScale(0.5, 0.47)
	plus.Size = UDim2.fromScale(1.05, 1.05)
	plus.Text = "+"
	plus.ZIndex = 2
	local plusStroke = plus:FindFirstChildOfClass("UIStroke")
	if plusStroke then
		plusStroke.Thickness = 3
	end

	local motion: Tween? = nil
	local function animate(props: { [string]: any }, seconds: number, style: Enum.EasingStyle?)
		if motion then
			motion:Cancel()
		end
		local t = tween(visual, seconds, props, style)
		motion = t
		return t
	end
	local scaleTween: Tween? = nil
	local function animateScale(to: number, seconds: number, style: Enum.EasingStyle?): Tween
		if scaleTween then
			scaleTween:Cancel()
		end
		local t = tween(scale, seconds, { Scale = to }, style)
		scaleTween = t
		return t
	end

	local self: Internal = { leave = function() end }
	local function leave()
		if hovered == self then
			hovered = nil
		end
		animate({ Rotation = 0 }, 0.15)
		animateScale(1, 0.15)
	end
	self.leave = leave
	local function enter()
		if UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
			return
		end
		if hovered and hovered ~= self then
			hovered.leave()
		end
		hovered = self
		animate({ Rotation = HOVER_ANGLE }, 0.15, Enum.EasingStyle.Back)
		animateScale(HOVER_SCALE, 0.15, Enum.EasingStyle.Back)
	end

	hitbox.MouseEnter:Connect(enter)
	hitbox.MouseLeave:Connect(leave)
	hitbox.SelectionGained:Connect(enter)
	hitbox.SelectionLost:Connect(leave)
	hitbox.Activated:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			leave()
		end
		local rest = if hovered == self then HOVER_SCALE else 1
		local press = animateScale(rest * 0.85, 0.06)
		press.Completed:Connect(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed and scaleTween == press then
				animateScale(rest, 0.2, Enum.EasingStyle.Back)
			end
		end)
		onActivate()
	end)

	return { hitbox = hitbox, visual = visual }
end

return PlusButton
