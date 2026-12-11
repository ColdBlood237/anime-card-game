--!strict
local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Style).Colors
local frame = Theme.MakeFrame
local Badge = { Reference = Vector2.new(150, 100), Slant = 21 }

function Badge.create(root: GuiObject)
	local slash = frame(root, "VersusSlash", C.white, 0)
	slash.AnchorPoint = Vector2.new(0.5, 0.5)
	slash.Rotation = Badge.Slant
	slash.ZIndex = 2
	local silver = Instance.new("UIGradient")
	silver.Rotation = 85
	silver.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex("B7BDCB")),
		ColorSequenceKeypoint.new(0.42, C.white),
		ColorSequenceKeypoint.new(0.62, Color3.fromHex("F4F7FF")),
		ColorSequenceKeypoint.new(1, Color3.fromHex("8590A4")),
	})
	silver.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.17, 0.07),
		NumberSequenceKeypoint.new(0.81, 0.07),
		NumberSequenceKeypoint.new(1, 1),
	})
	silver.Parent = slash

	local vs = frame(root, "Versus", nil, 0)
	vs.AnchorPoint = Vector2.new(0.5, 0.5)
	vs.ZIndex = 4
	local letters = frame(vs, "Lettering", nil, 0)
	letters.AnchorPoint = Vector2.new(0.5, 0.5)
	letters.Position = UDim2.fromScale(0.5, 0.5)
	letters.Size = UDim2.fromOffset(Badge.Reference.X, Badge.Reference.Y)
	letters.Rotation = -6
	local vsScale = Instance.new("UIScale")
	vsScale.Parent = letters

	local badgeInk = Color3.fromHex("110F1A")
	local upright = Font.fromEnum(Enum.Font.GothamBlack)
	local italic = Font.new(upright.Family, upright.Weight, Enum.FontStyle.Italic)
	local function lettering(
		name: string,
		offset: Vector2,
		color: Color3,
		strokeWidth: number,
		layer: number
	): TextLabel
		local text = Instance.new("TextLabel")
		text.Name = name
		text.Text = "VS"
		text.FontFace = italic
		text.TextSize = 103
		text.TextColor3 = color
		text.BackgroundTransparency = 1
		text.Position = UDim2.fromOffset(offset.X, offset.Y)
		text.Size = UDim2.fromScale(1, 1)
		text.ZIndex = layer
		text.Parent = letters
		if strokeWidth > 0 then
			local stroke = Instance.new("UIStroke")
			stroke.Color = badgeInk
			stroke.Thickness = strokeWidth
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
			stroke.LineJoinMode = Enum.LineJoinMode.Round
			stroke.Parent = text
		end
		return text
	end
	lettering("Shadow", Vector2.new(5, 6), badgeInk, 5, 1)
	lettering("Outline", Vector2.zero, badgeInk, 6, 2)
	local face = lettering("Gold", Vector2.zero, C.white, 0, 3)
	local fill = Instance.new("UIGradient")
	fill.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex("FFF8C6")),
		ColorSequenceKeypoint.new(0.38, Color3.fromHex("FFDB36")),
		ColorSequenceKeypoint.new(0.49, Color3.fromHex("F6A700")),
		ColorSequenceKeypoint.new(0.53, Color3.fromHex("FFF4A2")),
		ColorSequenceKeypoint.new(0.68, Color3.fromHex("FFF9D1")),
		ColorSequenceKeypoint.new(1, Color3.fromHex("F5B517")),
	})
	fill.Rotation = 90
	fill.Parent = face
	return vs, slash, vsScale
end

return Badge
