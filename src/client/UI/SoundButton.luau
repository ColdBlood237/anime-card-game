--!strict
local GuiService = game:GetService("GuiService")

local ArenaAudio = require(script.Parent.ArenaAudio)
local PopupKit = require(script.Parent.PopupKit)

local SPEAKERS = "rbxassetid://108779138895608" -- assets/ui/speaker-icons.png
local CELL = 192
local TARGET = 44
local EDGE = 3

local SoundButton = { ReservedWidth = TARGET + 4 * EDGE }

function SoundButton.mount(parent: PlayerGui)
	local gui = Instance.new("ScreenGui")
	gui.Name = "ArenaSoundButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.DisplayOrder = 40

	local button = Instance.new("TextButton")
	button.Name = "GameSound"
	button.Text = ""
	button.BackgroundTransparency = 1
	button.AutoButtonColor = false
	button.Selectable = true
	button.Parent = gui

	local circle = PopupKit.frame(button, "Circle", UDim2.new(), UDim2.fromOffset(TARGET, TARGET))
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.BackgroundColor3 = Color3.fromRGB(9, 11, 16)
	circle.BackgroundTransparency = 0.36
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = circle
	local hoverScale = Instance.new("UIScale")
	hoverScale.Parent = circle

	local art = Instance.new("ImageLabel")
	art.Name = "Speaker"
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.Size = UDim2.fromScale(0.60, 0.60)
	art.BackgroundTransparency = 1
	art.ScaleType = Enum.ScaleType.Fit
	art.Image = SPEAKERS
	art.ImageRectSize = Vector2.new(CELL, CELL)
	art.Parent = circle
	local iconPop = Instance.new("UIScale")
	iconPop.Parent = art

	local fallback = Instance.new("TextLabel")
	fallback.Name = "SpeakerPlaceholder"
	fallback.Size = UDim2.fromScale(1, 1)
	fallback.BackgroundTransparency = 1
	fallback.TextSize = 19
	fallback.TextColor3 = Color3.new(1, 1, 1)
	fallback.Font = Enum.Font.GothamMedium
	fallback.Parent = circle
	art:GetPropertyChangedSignal("IsLoaded"):Connect(function()
		fallback.Visible = not art.IsLoaded
	end)

	local tooltip = Instance.new("TextLabel")
	tooltip.Name = "SoundStatus"
	tooltip.AnchorPoint = Vector2.new(0.5, 0)
	tooltip.Position = UDim2.new(0.5, 0, 1, 3)
	tooltip.Size = UDim2.fromOffset(84, 26)
	tooltip.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	tooltip.BackgroundTransparency = 0.12
	tooltip.Font = Enum.Font.GothamMedium
	tooltip.TextColor3 = Color3.new(1, 1, 1)
	tooltip.TextSize = 13
	tooltip.Visible = false
	tooltip.ZIndex = 5
	tooltip.Parent = button
	PopupKit.corner(tooltip, 7)

	local hovered, selected = false, false
	local tooltipVersion = 0
	local hoverTween: Tween? = nil
	local iconTween: Tween? = nil

	local function showTooltip()
		tooltipVersion += 1
		local version = tooltipVersion
		tooltip.Visible = hovered or selected
		if tooltip.Visible then
			task.delay(1, function()
				if version == tooltipVersion then
					tooltip.Visible = false
				end
			end)
		end
	end

	local function refreshFocus()
		local focused = hovered or selected
		circle.BackgroundTransparency = if focused then 0.24 else 0.36
		if hoverTween then
			hoverTween:Cancel()
		end
		if PopupKit.reduced() then
			hoverScale.Scale = 1
		else
			hoverTween = PopupKit.tween(hoverScale, 0.1, { Scale = if focused then 1.05 else 1 })
		end
		showTooltip()
	end

	local function refreshState(on: boolean, animate: boolean)
		art.ImageRectOffset = Vector2.new(if on then 0 else CELL, 0)
		fallback.Text = if on then "🔊" else "🔇"
		fallback.Visible = not art.IsLoaded
		tooltip.Text = if on then "Sound on" else "Sound off"
		if iconTween then
			iconTween:Cancel()
		end
		iconPop.Scale = 1
		if animate then
			if not PopupKit.reduced() then
				iconPop.Scale = 0.9
				iconTween = PopupKit.tween(iconPop, 0.1, { Scale = 1 })
			end
			showTooltip()
		end
	end

	local function layout()
		local inset = GuiService.TopbarInset
		local width = math.min(gui.AbsoluteSize.X, inset.Width)
		local height = math.min(gui.AbsoluteSize.Y, inset.Height)
		button.Visible = width > 0 and height > 0
		if not button.Visible then
			return
		end
		local left = math.min(EDGE, math.max(0, width - TARGET))
		local hitWidth = math.min(TARGET, width - left)
		local centerY = height * 0.5
		local top = math.max(0, centerY - TARGET * 0.5)
		local diameter = math.min(hitWidth, math.max(1, height - 8))
		button.Position = UDim2.fromOffset(left, top)
		button.Size = UDim2.fromOffset(hitWidth, TARGET)
		circle.Position = UDim2.fromOffset(hitWidth * 0.5, centerY - top)
		circle.Size = UDim2.fromOffset(diameter, diameter)
	end

	button.MouseEnter:Connect(function()
		hovered = true
		refreshFocus()
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		refreshFocus()
	end)
	button.SelectionGained:Connect(function()
		selected = true
		refreshFocus()
	end)
	button.SelectionLost:Connect(function()
		selected = false
		refreshFocus()
	end)
	button.Activated:Connect(ArenaAudio.Toggle)
	ArenaAudio.Changed:Connect(function(on: boolean)
		refreshState(on, true)
	end)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(layout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	refreshState(ArenaAudio.IsOn(), false)
	gui.Parent = parent
	layout()
end

return SoundButton
