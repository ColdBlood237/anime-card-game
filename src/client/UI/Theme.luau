--!strict
-- The shared toy-box palette and UI builders for match screens.
local Theme = {}

Theme.Colors = {
	ink = Color3.fromRGB(40, 35, 83),
	muted = Color3.fromRGB(80, 69, 122),
	outline = Color3.fromRGB(83, 58, 155),
	shadow = Color3.fromRGB(59, 39, 121),
	white = Color3.fromRGB(255, 255, 251),
	cream = Color3.fromRGB(255, 249, 226),
	sky = Color3.fromRGB(129, 223, 255),
	mint = Color3.fromRGB(144, 244, 179),
	pink = Color3.fromRGB(255, 173, 219),
	lemon = Color3.fromRGB(255, 228, 107),
	peach = Color3.fromRGB(255, 193, 139),
	lavender = Color3.fromRGB(202, 177, 255),
	blue = Color3.fromRGB(34, 79, 166),
	green = Color3.fromRGB(25, 100, 66),
	berry = Color3.fromRGB(147, 42, 102),
	disabled = Color3.fromRGB(228, 220, 247),
}

Theme.DisplayFont = Enum.Font.FredokaOne

function Theme.AddCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

function Theme.AddStroke(parent: Instance, thickness: number, color: Color3?, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Theme.Colors.outline
	stroke.Transparency = transparency or 0
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function Theme.AddGradient(parent: Instance, top: Color3, bottom: Color3)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(top, bottom)
	gradient.Rotation = 90
	gradient.Parent = parent
end

function Theme.MakeFrame(parent: Instance, name: string, color: Color3?, radius: number): Frame
	local item = Instance.new("Frame")
	item.Name = name
	item.BorderSizePixel = 0
	if color then
		item.BackgroundColor3 = color
	else
		item.BackgroundTransparency = 1
	end
	if radius > 0 then
		Theme.AddCorner(item, radius)
	end
	item.Parent = parent
	return item
end

function Theme.SetRect(item: GuiObject, x: number, y: number, width: number, height: number)
	item.Position = UDim2.fromOffset(x, y)
	item.Size = UDim2.fromOffset(math.max(0, width), math.max(0, height))
end

function Theme.MakeLabel(
	parent: Instance,
	name: string,
	font: Enum.Font,
	color: Color3,
	maxSize: number,
	left: boolean?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextColor3 = color
	label.TextScaled = true
	label.TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	label.Text = ""
	local sizeLimit = Instance.new("UITextSizeConstraint")
	sizeLimit.MaxTextSize = maxSize
	sizeLimit.Parent = label
	label.Parent = parent
	return label
end

-- Money is counted in millions everywhere: 250 displays as "$250M".
function Theme.FormatMoney(millions: number): string
	return "$" .. tostring(millions) .. "M"
end

return Theme
