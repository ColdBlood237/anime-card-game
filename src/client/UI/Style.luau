--!strict
-- The game's look (see "Look & feel" in game.md): palette, outlined text, chunky
-- buttons and panels. New and restyled screens build their UI from these helpers so the
-- whole game stays consistent. (Theme.luau is the older style; screens move off it as
-- they are restyled.)
local TweenService = game:GetService("TweenService")

local Style = {}

Style.Colors = {
	blue = Color3.fromRGB(31, 107, 255), -- primary, "you"
	blueLight = Color3.fromRGB(79, 163, 255),
	yellow = Color3.fromRGB(255, 210, 31), -- accent: money, wins, call to action
	yellowDark = Color3.fromRGB(242, 169, 0),
	navy = Color3.fromRGB(11, 22, 64), -- outlines and text strokes
	navySoft = Color3.fromRGB(24, 38, 96),
	green = Color3.fromRGB(61, 220, 74), -- confirm / bid
	greenDark = Color3.fromRGB(26, 160, 44),
	red = Color3.fromRGB(255, 59, 59), -- pass / leave / "opponent"
	redDark = Color3.fromRGB(200, 28, 48),
	purple = Color3.fromRGB(139, 92, 246),
	purpleDark = Color3.fromRGB(96, 54, 200),
	white = Color3.fromRGB(255, 255, 255),
	grey = Color3.fromRGB(128, 136, 160),
	greyDark = Color3.fromRGB(84, 90, 112),
}

Style.TitleFont = Enum.Font.FredokaOne
Style.LabelFont = Enum.Font.GothamBlack

export type Kind = "yellow" | "green" | "red" | "blue" | "purple"

-- Top and bottom of each button kind's gradient.
local KINDS: { [string]: { Color3 } } = {
	yellow = { Color3.fromRGB(255, 232, 102), Style.Colors.yellowDark },
	green = { Color3.fromRGB(128, 240, 120), Style.Colors.greenDark },
	red = { Color3.fromRGB(255, 120, 110), Style.Colors.redDark },
	blue = { Style.Colors.blueLight, Style.Colors.blue },
	purple = { Color3.fromRGB(178, 140, 255), Style.Colors.purpleDark },
	disabled = { Style.Colors.grey, Style.Colors.greyDark },
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, mode: Enum.ApplyStrokeMode): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = Style.Colors.navy
	s.Thickness = thickness
	s.ApplyStrokeMode = mode
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function gradient(parent: Instance, top: Color3, bottom: Color3): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = parent
	return g
end

-- White (or tinted) text with a thick navy outline. Scales to fit, up to maxSize.
function Style.Text(
	parent: Instance,
	name: string,
	maxSize: number,
	color: Color3?,
	font: Enum.Font?,
	align: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font or Style.TitleFont
	label.TextColor3 = color or Style.Colors.white
	label.TextScaled = true
	label.TextXAlignment = align or Enum.TextXAlignment.Center
	label.Text = ""
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize
	limit.Parent = label
	stroke(label, if maxSize >= 30 then 3 else 2, Enum.ApplyStrokeMode.Contextual)
	label.Parent = parent
	return label
end

-- A rounded panel with a navy outline; with a second colour it gets a vertical gradient.
function Style.Panel(parent: Instance, name: string, top: Color3, bottom: Color3?, radius: number?): Frame
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.BorderSizePixel = 0
	panel.BackgroundColor3 = Style.Colors.white
	corner(panel, radius or 12)
	stroke(panel, 3, Enum.ApplyStrokeMode.Border)
	gradient(panel, top, bottom or top)
	panel.Parent = parent
	return panel
end

export type Button = { button: TextButton, label: TextLabel, gradient: UIGradient, kind: string }

-- A chunky button: navy outline, gradient by kind, outlined text, grows on hover and
-- squashes on press. onActivate only runs while the button is enabled.
function Style.Button(parent: Instance, name: string, text: string, kind: Kind, onActivate: () -> ()): Button
	local item = Instance.new("TextButton")
	item.Name = name
	item.Text = ""
	item.AutoButtonColor = false
	item.BorderSizePixel = 0
	item.BackgroundColor3 = Style.Colors.white
	corner(item, 12)
	stroke(item, 3, Enum.ApplyStrokeMode.Border)
	local colors = KINDS[kind]
	local fill = gradient(item, colors[1], colors[2])
	-- Shine on the top half
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = Style.Colors.white
	shine.BackgroundTransparency = 0.78
	shine.BorderSizePixel = 0
	shine.Position = UDim2.fromOffset(4, 3)
	shine.Size = UDim2.new(1, -8, 0.42, 0)
	corner(shine, 9)
	shine.Parent = item

	local label = Style.Text(item, "Label", 32, nil, Style.TitleFont)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.new(1, -12, 1, -10)
	label.Text = text
	label.ZIndex = 2

	local scale = Instance.new("UIScale")
	scale.Parent = item
	local function to(size: number)
		TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = size }):Play()
	end
	item.MouseEnter:Connect(function()
		if item.Interactable then
			to(1.05)
		end
	end)
	item.MouseLeave:Connect(function()
		to(1)
	end)
	item.MouseButton1Down:Connect(function()
		if item.Interactable then
			to(0.94)
		end
	end)
	item.MouseButton1Up:Connect(function()
		to(1)
	end)
	item.Activated:Connect(function()
		if item.Interactable then
			onActivate()
		end
	end)
	item.Parent = parent
	return { button = item, label = label, gradient = fill, kind = kind }
end

function Style.SetEnabled(b: Button, enabled: boolean)
	b.button.Interactable = enabled
	b.button.Selectable = enabled
	local colors = KINDS[if enabled then b.kind else "disabled"]
	b.gradient.Color = ColorSequence.new(colors[1], colors[2])
	b.label.TextTransparency = if enabled then 0 else 0.35
end

-- Pops an element in with a little bounce.
function Style.Pop(item: GuiObject, startingScale: number?)
	local scale = item:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = item
	end
	local s = scale :: UIScale
	s.Scale = startingScale or 0.6
	TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

return Style
