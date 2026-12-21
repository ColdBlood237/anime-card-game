--!strict
-- An input-safe spotlight over the existing match views.
local RunService = game:GetService("RunService")
local Style = require(script.Parent.Style)

export type Step = { step: number, text: string, target: string, waitFor: string, bestSlot: string?, reward: boolean? }
export type View = { root: Frame, Show: (Step?, GuiObject?) -> (), Destroy: () -> () }

local TutorialOverlay = {}

local function text(parent: Instance, name: string, value: string, size: number): TextLabel
	local label = Style.Text(parent, name, size, Color3.new(1, 1, 1), Style.TitleFont)
	label.Text = value
	label.TextWrapped = true
	label.ZIndex = 103
	return label
end

local function button(parent: Instance, name: string, value: string, color: Color3, callback: () -> ()): TextButton
	local hit = Instance.new("TextButton")
	hit.Name = name
	hit.Text = value
	hit.Font = Style.TitleFont
	hit.TextScaled = true
	hit.TextColor3 = Color3.new(1, 1, 1)
	hit.BackgroundColor3 = color
	hit.BorderSizePixel = 0
	hit.ZIndex = 105
	hit.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = hit
	local stroke = Instance.new("UIStroke")
	stroke.Color = Style.Colors.navy
	stroke.Thickness = 4
	stroke.Parent = hit
	hit.Activated:Connect(callback)
	return hit
end

function TutorialOverlay.new(parent: ScreenGui, onNext: () -> (), onSkip: () -> ()): View
	local root = Instance.new("Frame")
	root.Name = "TutorialOverlay"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 100
	root.Visible = false
	root.Parent = parent
	local shades = {}
	for i = 1, 4 do
		local shade = Instance.new("Frame")
		shade.Name = "Shade" .. i
		shade.BackgroundColor3 = Color3.fromRGB(4, 8, 24)
		shade.BackgroundTransparency = 0.38
		shade.BorderSizePixel = 0
		shade.Active = true
		shade.ZIndex = 100
		shade.Parent = root
		shades[i] = shade
	end
	local outline = Instance.new("Frame")
	outline.Name = "Spotlight"
	outline.BackgroundTransparency = 1
	outline.ZIndex = 101
	outline.Parent = root
	local line = Instance.new("UIStroke")
	line.Color = Color3.fromRGB(255, 215, 54)
	line.Thickness = 5
	line.Parent = outline
	local pointer = text(root, "Pointer", "➜", 42)
	pointer.TextColor3 = Color3.fromRGB(255, 215, 54)
	local speech = Instance.new("Frame")
	speech.Name = "Speech"
	speech.AnchorPoint = Vector2.new(0.5, 0)
	speech.BackgroundColor3 = Color3.fromRGB(22, 38, 81)
	speech.BorderSizePixel = 0
	speech.ZIndex = 102
	speech.Parent = root
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = speech
	local border = Instance.new("UIStroke")
	border.Color = Color3.fromRGB(255, 215, 54)
	border.Thickness = 3
	border.Parent = speech
	local message = text(speech, "Message", "", 24)
	message.Position = UDim2.fromOffset(15, 10)
	message.Size = UDim2.new(1, -30, 0, 68)
	local nextButton = button(speech, "Next", "NEXT", Color3.fromRGB(67, 196, 74), onNext)
	local confirm: Frame
	local skipButton = button(root, "Skip", "SKIP TUTORIAL", Color3.fromRGB(226, 57, 78), function()
		confirm.Visible = true
	end)
	skipButton.AnchorPoint = Vector2.new(1, 0)
	confirm = Instance.new("Frame")
	confirm.Name = "Confirm"
	confirm.BackgroundColor3 = Color3.fromRGB(22, 38, 81)
	confirm.AnchorPoint = Vector2.new(0.5, 0.5)
	confirm.Position = UDim2.fromScale(0.5, 0.5)
	confirm.Size = UDim2.fromOffset(330, 160)
	confirm.ZIndex = 110
	confirm.Visible = false
	confirm.Parent = root
	local confirmCorner = Instance.new("UICorner")
	confirmCorner.CornerRadius = UDim.new(0, 14)
	confirmCorner.Parent = confirm
	local confirmText = text(confirm, "Question", "Skip the tutorial?", 25)
	confirmText.Position = UDim2.fromOffset(15, 12)
	confirmText.Size = UDim2.new(1, -30, 0, 58)
	confirmText.ZIndex = 112
	local yes = button(confirm, "Yes", "YES", Color3.fromRGB(226, 57, 78), function()
		confirm.Visible = false
		onSkip()
	end)
	yes.Position = UDim2.new(0.06, 0, 0, 95)
	yes.Size = UDim2.new(0.40, 0, 0, 50)
	yes.ZIndex = 112
	local no = button(confirm, "No", "NO", Color3.fromRGB(45, 136, 224), function()
		confirm.Visible = false
	end)
	no.Position = UDim2.new(0.54, 0, 0, 95)
	no.Size = UDim2.new(0.40, 0, 0, 50)
	no.ZIndex = 112
	local current: Step? = nil
	local content: GuiObject? = nil
	local tick = 0
	local function shown(item: GuiObject): boolean
		local cursor: Instance? = item
		while cursor and cursor ~= root do
			if cursor:IsA("GuiObject") and not cursor.Visible then
				return false
			end
			cursor = cursor.Parent
		end
		return true
	end
	local function findTarget(): GuiObject?
		local step = current
		if not step or not content then
			return nil
		end
		local name: string? = nil
		if step.target == "budget" then
			local compact = content:FindFirstChild("MyBudget", true)
			if compact and compact:IsA("GuiObject") and shown(compact) then
				return compact
			end
			local team = content:FindFirstChild("YourTeam", true)
			local cash = team and team:FindFirstChild("Budget")
			return if cash and cash:IsA("GuiObject") and shown(cash) then cash else nil
		elseif step.target == "team" then
			name = "YourTeam"
		elseif step.target == "card" then
			name = "LotCard"
		elseif step.target == "pass" then
			name = "Pass"
		elseif step.target == "bid:10" then
			name = "Bid10"
		elseif step.target == "bid:5" then
			name = "Bid5"
		elseif step.target == "slot:best" then
			name = step.bestSlot
		elseif step.target == "slot:any" then
			for _, category in { "strength", "speed", "durability", "ability", "iq" } do
				local found = content:FindFirstChild(category, true)
				if found and found:IsA("GuiObject") and found:IsA("TextButton") and found.Interactable then
					return found
				end
			end
		end
		local found = if name then content:FindFirstChild(name, true) else nil
		return if found and found:IsA("GuiObject") and shown(found) then found else nil
	end
	local function rect(frame: Frame, x: number, y: number, width: number, height: number)
		frame.Position = UDim2.fromOffset(math.max(0, x), math.max(0, y))
		frame.Size = UDim2.fromOffset(math.max(0, width), math.max(0, height))
	end
	local function layout()
		if not root.Visible then
			return
		end
		local size = root.AbsoluteSize
		local freePlay = current ~= nil
			and (current.waitFor == "" and current.step ~= -1 or current.step == 15 or current.step == 0)
		if confirm.Visible then
			rect(shades[1], 0, 0, size.X, size.Y)
			shades[1].Visible = true
			for i = 2, 4 do
				shades[i].Visible = false
			end
			outline.Visible, pointer.Visible = false, false
			return
		end
		if freePlay then
			for _, shade in shades do
				shade.Visible = false
			end
			-- A free-play hint may point at a control, without dimming or blocking anything.
			local hint = if current and current.target ~= "none" then findTarget() else nil
			if hint and hint.AbsoluteSize.X > 0 then
				local p = hint.AbsolutePosition - root.AbsolutePosition
				local x, y = math.max(0, p.X - 5), math.max(0, p.Y - 5)
				rect(outline, x, y, hint.AbsoluteSize.X + 10, hint.AbsoluteSize.Y + 10)
				pointer.Position = UDim2.fromOffset(
					math.clamp(x - 45, 0, size.X - 45),
					math.clamp(y + hint.AbsoluteSize.Y / 2 - 20, 0, size.Y - 50)
				)
				pointer.Size = UDim2.fromOffset(42, 48)
				outline.Visible, pointer.Visible = true, true
			else
				outline.Visible, pointer.Visible = false, false
			end
			speech.Visible = current ~= nil and (current.text ~= "" or current.step == 15 or current.step == 0)
			speech.Size = UDim2.fromOffset(math.min(size.X - 20, 520), 50)
			speech.Position = UDim2.new(0.5, 0, 0, 62)
			message.Size = UDim2.new(1, -30, 1, -18)
			nextButton.Visible = false
			skipButton.Position = UDim2.new(1, -12, 0, 12)
			skipButton.Size = UDim2.fromOffset(160, 40)
			return
		end
		for _, shade in shades do
			shade.Visible = true
		end
		speech.Visible = true
		local compact = size.Y < 440
		local width = math.min(size.X - 20, if compact then 550 else 620)
		local height = if compact then 90 else 126
		speech.Size = UDim2.fromOffset(width, height)
		message.Size = UDim2.new(
			1,
			-30,
			1,
			if current and current.waitFor == "next"
					or current and current.waitFor == "continue"
					or current and current.waitFor == "retry"
				then -52
				else -18
		)
		message.TextSize = if compact then 18 else 24
		nextButton.Visible = current ~= nil
			and (current.waitFor == "next" or current.waitFor == "continue" or current.waitFor == "retry")
		nextButton.Text = if current and current.waitFor == "continue"
			then "CONTINUE"
			elseif current and current.waitFor == "retry" then "TRY AGAIN"
			else "NEXT"
		nextButton.AnchorPoint = Vector2.new(0.5, 1)
		nextButton.Position = UDim2.new(0.5, 0, 1, -7)
		nextButton.Size = UDim2.fromOffset(if compact then 130 else 160, if compact then 33 else 40)
		skipButton.Position = UDim2.new(1, -12, 0, 12)
		skipButton.Size = UDim2.fromOffset(if compact then 140 else 185, if compact then 35 else 45)
		local target = findTarget()
		if target and target.AbsoluteSize.X > 0 then
			local p = target.AbsolutePosition - root.AbsolutePosition
			local inset = 5
			local x, y = math.max(0, p.X - inset), math.max(0, p.Y - inset)
			local w, h =
				math.min(size.X - x, target.AbsoluteSize.X + 2 * inset),
				math.min(size.Y - y, target.AbsoluteSize.Y + 2 * inset)
			rect(shades[1], 0, 0, size.X, y)
			rect(shades[2], 0, y, x, h)
			rect(shades[3], x + w, y, size.X - x - w, h)
			rect(shades[4], 0, y + h, size.X, size.Y - y - h)
			outline.Visible, pointer.Visible = true, true
			rect(outline, x, y, w, h)
			pointer.Position =
				UDim2.fromOffset(math.clamp(x - 45, 0, size.X - 45), math.clamp(y + h / 2 - 25, 0, size.Y - 50))
			pointer.Size = UDim2.fromOffset(42, 48)
			speech.Position = UDim2.new(0.5, 0, 0, if y > size.Y * 0.45 then 58 else size.Y - height - 12)
		else
			rect(shades[1], 0, 0, size.X, size.Y)
			for i = 2, 4 do
				rect(shades[i], 0, 0, 0, 0)
			end
			outline.Visible, pointer.Visible = false, false
			speech.Position = UDim2.new(0.5, 0, 0.5, -height / 2)
		end
	end
	RunService.RenderStepped:Connect(function(dt)
		if not root.Visible then
			return
		end
		tick += dt
		if tick >= 0.1 then
			tick = 0
			layout()
		end
		line.Transparency = 0.2 + 0.35 * (0.5 + 0.5 * math.sin(os.clock() * 5))
		pointer.Rotation = 7 * math.sin(os.clock() * 6)
	end)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	local view = {} :: View
	view.root = root
	function view.Show(step: Step?, area: GuiObject?)
		current, content = step, area
		root.Visible = step ~= nil
		confirm.Visible = false
		if step then
			message.Text = if step.step == 15
				then (if step.reward then "Tutorial complete! +$250" else "Tutorial complete!")
				elseif step.step == 0 then "ALMOST! Try again to beat the bot."
				elseif step.step == -1 then "Finding a table for your first match…"
				else step.text
			layout()
		end
	end
	function view.Destroy()
		root:Destroy()
	end
	return view
end

return TutorialOverlay
