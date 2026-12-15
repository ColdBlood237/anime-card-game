--!strict
-- Compact dark pills that sit in the Roblox top bar row (Invite, Daily Rewards, Quests).
--
-- They're meant to look at home next to the native top-bar buttons, so the motion is
-- restrained: a slight highlight on hover, a quick press on click/touch, and a small pop
-- when a badge first appears. The hitbox is fixed; only the inner Visual changes. With
-- Reduce Motion on, the press and pop are skipped (the highlight is a colour change only).
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Style = require(script.Parent.Style)

local C = Style.Colors

local PILL = Color3.fromRGB(18, 20, 24)
local PILL_TRANSPARENCY = 0.28
local PILL_HOVER_TRANSPARENCY = 0.1

-- Lobby icon atlas (MenuTile.luau): the gift is cell 0.
local ATLAS = "rbxassetid://96403144128001"
-- Invite icon: two chibi friends and a "+" bubble (assets/ui/invite_icon.py).
local FRIENDS = "rbxassetid://114392785095129"

export type Icon = "gift" | "scroll" | "friends"
export type Pill = {
	hitbox: TextButton,
	SetBadge: (count: number) -> (),
	SetMobileHeight: (height: number?) -> (),
	Width: () -> number,
}

local TopPill = {}

local function reducedMotion(): boolean
	local ok, value = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and value == true
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

-- A small rolled scroll built from UI (cream paper between two gold rolls).
local function scrollIcon(parent: Instance): Frame
	local icon = Instance.new("Frame")
	icon.Name = "ScrollIcon"
	icon.BackgroundTransparency = 1
	icon.Rotation = -12
	local paper = Instance.new("Frame")
	paper.BackgroundColor3 = Color3.fromRGB(255, 240, 200)
	paper.BorderSizePixel = 0
	paper.AnchorPoint = Vector2.new(0.5, 0.5)
	paper.Position = UDim2.fromScale(0.5, 0.5)
	paper.Size = UDim2.fromScale(0.62, 0.78)
	corner(paper, UDim.new(0, 2))
	paper.Parent = icon
	for i = 1, 3 do -- writing lines
		local line = Instance.new("Frame")
		line.BackgroundColor3 = Color3.fromRGB(190, 150, 100)
		line.BorderSizePixel = 0
		line.Position = UDim2.fromScale(0.18, 0.22 + i * 0.16)
		line.Size = UDim2.fromScale(0.64, 0.07)
		line.Parent = paper
	end
	for _, y in { 0.1, 0.9 } do
		local roll = Instance.new("Frame")
		roll.BackgroundColor3 = C.yellowDark
		roll.BorderSizePixel = 0
		roll.AnchorPoint = Vector2.new(0.5, 0.5)
		roll.Position = UDim2.fromScale(0.5, y)
		roll.Size = UDim2.fromScale(0.86, 0.2)
		corner(roll, UDim.new(1, 0))
		local rim = Instance.new("UIStroke")
		rim.Color = Color3.fromRGB(120, 70, 10)
		rim.Thickness = 1
		rim.Parent = roll
		roll.Parent = icon
	end
	icon.Parent = parent
	return icon
end

function TopPill.new(parent: Instance, name: string, text: string, iconKind: Icon, onActivate: () -> ()): Pill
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
	visual.BackgroundColor3 = PILL
	visual.BackgroundTransparency = PILL_TRANSPARENCY
	visual.BorderSizePixel = 0
	corner(visual, UDim.new(1, 0))
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	visual.Parent = hitbox

	local icon: GuiObject
	if iconKind == "gift" then
		local image = Instance.new("ImageLabel")
		image.Name = "GiftIcon"
		image.BackgroundTransparency = 1
		image.Image = ATLAS
		image.ImageRectOffset = Vector2.zero
		image.ImageRectSize = Vector2.new(256, 256)
		image.ScaleType = Enum.ScaleType.Fit
		image.Parent = visual
		icon = image
	elseif iconKind == "friends" then
		local image = Instance.new("ImageLabel")
		image.Name = "FriendsIcon"
		image.BackgroundTransparency = 1
		image.Image = FRIENDS
		image.ScaleType = Enum.ScaleType.Fit
		image.Parent = visual
		icon = image
	else
		icon = scrollIcon(visual)
	end
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 12, 0.5, 0)
	icon.Size = UDim2.fromOffset(24, 24)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextColor3 = C.white
	label.TextSize = 17
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.new(0, 42, 0.5, 0)
	label.Size = UDim2.new(1, -54, 1, 0)
	label.Parent = visual

	-- Red count badge on the upper-right edge (upright, outside Visual, so it never scales
	-- with the press).
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(1, -6, 0, 2)
	badge.Size = UDim2.fromOffset(24, 24)
	badge.BackgroundColor3 = Color3.fromRGB(226, 35, 26)
	badge.BorderSizePixel = 0
	badge.Visible = false
	badge.ZIndex = 3
	corner(badge, UDim.new(0, 6))
	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Color = Color3.fromRGB(18, 20, 24)
	badgeStroke.Thickness = 2
	badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	badgeStroke.Parent = badge
	local count = Instance.new("TextLabel")
	count.BackgroundTransparency = 1
	count.Font = Enum.Font.BuilderSansExtraBold
	count.TextColor3 = C.white
	count.TextSize = 16
	count.Size = UDim2.fromScale(1, 1)
	count.ZIndex = 4
	count.Parent = badge
	local badgeScale = Instance.new("UIScale")
	badgeScale.Parent = badge
	badge.Parent = hitbox

	local function tween(item: Instance, seconds: number, props: { [string]: any }): Tween
		local t = TweenService:Create(item, TweenInfo.new(seconds, Enum.EasingStyle.Quad), props)
		t:Play()
		return t
	end

	local hovering = false
	local function highlight(on: boolean)
		hovering = on
		tween(visual, 0.12, { BackgroundTransparency = if on then PILL_HOVER_TRANSPARENCY else PILL_TRANSPARENCY })
	end
	hitbox.MouseEnter:Connect(function()
		highlight(true)
	end)
	hitbox.MouseLeave:Connect(function()
		highlight(false)
	end)
	hitbox.SelectionGained:Connect(function()
		highlight(true)
	end)
	hitbox.SelectionLost:Connect(function()
		highlight(false)
	end)

	local pressTween: Tween? = nil
	hitbox.Activated:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch and hovering then
			highlight(false) -- no lingering highlight after a tap
		end
		if not reducedMotion() then
			if pressTween then
				pressTween:Cancel()
			end
			scale.Scale = 0.94
			pressTween = TweenService:Create(scale, TweenInfo.new(0.14, Enum.EasingStyle.Back), { Scale = 1 })
			if pressTween then
				pressTween:Play()
			end
		end
		onActivate()
	end)

	local shown = 0
	return {
		hitbox = hitbox,
		SetBadge = function(n: number)
			if n == shown then
				return
			end
			local appearing = shown == 0 and n > 0
			shown = n
			badge.Visible = n > 0
			count.Text = if n > 9 then "9+" else tostring(n)
			if appearing and not reducedMotion() then
				badgeScale.Scale = 0.4
				TweenService:Create(badgeScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			else
				badgeScale.Scale = 1
			end
		end,
		SetMobileHeight = function(height: number?)
			local edge = if height then math.round(math.clamp(height * 0.38, 17, 26)) else 24
			local left = if height then math.round(math.clamp(height * 0.17, 7, 12)) else 12
			local lead = if height then left + edge + 6 else 42
			icon.Position = UDim2.new(0, left, 0.5, 0)
			icon.Size = UDim2.fromOffset(edge, edge)
			label.Position = UDim2.new(0, lead, 0.5, 0)
			label.Size = UDim2.new(1, -lead - (if height then left else 12), 1, 0)
			label.TextSize = if height then math.round(math.clamp(height * 0.32, 13, 22)) else 17
			label.TextTruncate = if height then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None
			local badgeEdge = if height then math.round(math.clamp(height * 0.55, 18, 30)) else 24
			badge.Size = UDim2.fromOffset(badgeEdge, badgeEdge)
			badge.Position = if height then UDim2.new(1, -8, 0, 7) else UDim2.new(1, -6, 0, 2)
			count.TextSize = if height then math.round(badgeEdge * 0.67) else 16
		end,
		Width = function()
			local size = TextService:GetTextSize(text, label.TextSize, label.Font, Vector2.new(1000, 100))
			return 42 + math.ceil(size.X) + 16
		end,
	}
end

return TopPill
