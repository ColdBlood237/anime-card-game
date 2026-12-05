--!strict
-- Shared colors and small builders for the code-built UI, so every screen looks alike.
-- Restyling the match screens starts here.

local Theme = {}

Theme.Colors = {
	panel = Color3.fromRGB(22, 17, 30),
	gold = Color3.fromRGB(232, 190, 90),
	text = Color3.fromRGB(242, 238, 230),
	muted = Color3.fromRGB(165, 155, 175),
	button = Color3.fromRGB(46, 38, 60),
	selected = Color3.fromRGB(122, 88, 32),
	disabled = Color3.fromRGB(34, 30, 42),
	pass = Color3.fromRGB(110, 48, 56),
	warning = Color3.fromRGB(235, 95, 85),
}

function Theme.AddCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

function Theme.AddStroke(parent: Instance, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.gold
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

-- A transparent, auto-sized text label (text shrinks to fit, up to maxSize).
function Theme.MakeLabel(parent: Instance, name: string, font: Enum.Font, color: Color3, maxSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextColor3 = color
	label.TextScaled = true
	label.Text = ""
	local sizeLimit = Instance.new("UITextSizeConstraint")
	sizeLimit.MaxTextSize = maxSize
	sizeLimit.Parent = label
	label.Parent = parent
	return label
end

-- Money is counted in millions everywhere: 250 -> "$250M".
function Theme.FormatMoney(millions: number): string
	return `${millions}M`
end

return Theme
