--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local WinnerRadar = {}
local AXES = {
	{ id = "ability", label = "ABL" },
	{ id = "iq", label = "IQ" },
	{ id = "durability", label = "DUR" },
	{ id = "strength", label = "STR" },
	{ id = "speed", label = "SPD" },
}
local CENTER = Vector2.new(0.5, 0.54)
local RADIUS = 0.414
local RING_COUNT = 5
local MAX_FILL_BANDS = 192
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromHex("C9A227")
local GOLD_SPOKE = Color3.fromHex("F2D46B")
local player = Players.LocalPlayer

local function reduced(): boolean
	return player:GetAttribute("ReduceArenaEffects") == true
end

local function pointAt(point: Vector2): UDim2
	return UDim2.fromScale(point.X, point.Y)
end

local function newLine(parent: GuiObject, name: string, color: Color3, transparency: number): Frame
	local line = Theme.MakeFrame(parent, name, color, 0)
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.BackgroundTransparency = transparency
	return line
end

local function positionLine(line: Frame, a: Vector2, b: Vector2, thickness: number)
	local delta = b - a
	line.Position = pointAt(a:Lerp(b, 0.5))
	line.Size = UDim2.new(delta.Magnitude, 0, 0, thickness)
	line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
end

local function reveal(instance: GuiObject, delay: number, transparency: number)
	instance.BackgroundTransparency = if reduced() then transparency else 1
	if instance.BackgroundTransparency == transparency then
		return
	end
	task.delay(delay, function()
		if instance.Parent then
			local duration = if reduced() then 0 else 0.25
			TweenService:Create(instance, TweenInfo.new(duration), { BackgroundTransparency = transparency }):Play()
		end
	end)
end

function WinnerRadar.new(parent: Frame): ({ [string]: number }) -> ()
	reveal(parent, 0, 0.35)
	local area = Theme.MakeFrame(parent, "Radar", nil, 0)
	area.AnchorPoint = Vector2.new(0.5, 0.5)
	area.Position = UDim2.fromScale(0.5, 0.5)
	area.Size = UDim2.fromScale(0.98, 0.98)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = area

	local directions = {}
	for index in AXES do
		local angle = math.rad(-90 + (index - 1) * 360 / #AXES)
		directions[index] = Vector2.new(math.cos(angle), math.sin(angle))
	end

	for ring = 1, RING_COUNT do
		local radius = RADIUS * ring / RING_COUNT
		for index, direction in directions do
			local nextDirection = directions[index % #AXES + 1]
			local line = newLine(area, "GridRing", WHITE, 0.75)
			positionLine(line, CENTER + direction * radius, CENTER + nextDirection * radius, 1)
			reveal(line, 0.10 + (ring - 1) * 0.04, 0.75)
		end
	end

	for index, axis in AXES do
		local direction = directions[index]
		local tip = CENTER + direction * (RADIUS * 1.08)
		local spoke = newLine(area, "GridSpoke", WHITE, 0.50)
		positionLine(spoke, CENTER, tip, 1)
		reveal(spoke, 0.10, 0.50)
		local perpendicular = Vector2.new(-direction.Y, direction.X)
		for _, side in { -1, 1 } do
			local wing = newLine(area, "Arrowhead", WHITE, 0.25)
			positionLine(wing, tip, tip - direction * 0.017 + perpendicular * (side * 0.010), 1)
			reveal(wing, 0.26, 0.25)
		end

		local text = Theme.MakeLabel(area, axis.label, Theme.DisplayFont, WHITE, 44)
		local labelPoint = CENTER + direction * (RADIUS + 0.060)
		-- The upper side labels sit above the arrows to leave room for their lettering.
		local y = labelPoint.Y - (if index == 2 or index == 5 then 0.037 else 0)
		text.AnchorPoint = Vector2.new(0.5, 0.5)
		text.Position = UDim2.fromScale(math.clamp(labelPoint.X, 0.086, 0.914), y)
		text.Size = UDim2.fromScale(0.18, 0.088)
		text.Text = axis.label
		text.ZIndex = 5
		local stroke = Theme.AddStroke(text, 3, Color3.new())
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		if not reduced() then
			local scale = Instance.new("UIScale")
			scale.Scale = 0.6
			scale.Parent = text
			text.Visible = false
			task.delay(0.43 + (index - 1) * 0.04, function()
				if text.Parent then
					text.Visible = true
					local duration = if reduced() then 0 else 0.2
					TweenService:Create(scale, TweenInfo.new(duration, Enum.EasingStyle.Back), { Scale = 1 }):Play()
				end
			end)
		end
	end

	local shape = Theme.MakeFrame(area, "Shape", nil, 0)
	shape.Size = UDim2.fromScale(1, 1)
	shape.ZIndex = 2
	local fill = Theme.MakeFrame(shape, "Fill", nil, 0)
	fill.Size = UDim2.fromScale(1, 1)
	local spans: { Frame } = {}
	local inner, edges, dots = {}, {}, {}
	local amounts = table.create(#AXES, 0)
	local points = table.create(#AXES, CENTER)
	local crossings: { number } = {}

	for index in AXES do
		inner[index] = newLine(shape, "GoldSpoke", GOLD_SPOKE, 0.30)
		inner[index].ZIndex = 2
		edges[index] = newLine(shape, "WhiteOutline", WHITE, 0)
		edges[index].ZIndex = 3
		local dot = Theme.MakeFrame(shape, "Vertex", WHITE, 100)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Size = UDim2.fromScale(0.045, 0.045)
		dot.ZIndex = 4
		dots[index] = dot
	end

	local function draw()
		local height = math.round(area.AbsoluteSize.Y)
		if height < 1 then
			return
		end
		for index, direction in directions do
			points[index] = CENTER + direction * (RADIUS * amounts[index])
		end

		-- Snap band boundaries to the same pixel edges so adjacent translucent spans meet once.
		local bandCount = math.min(height, MAX_FILL_BANDS)
		local used = 0
		for band = 0, bandCount - 1 do
			local top = math.round(band * height / bandCount)
			local bottom = math.round((band + 1) * height / bandCount)
			local y = (top + bottom) / (2 * height)
			table.clear(crossings)
			for index, a in points do
				local b = points[index % #AXES + 1]
				if y >= math.min(a.Y, b.Y) and y < math.max(a.Y, b.Y) then
					table.insert(crossings, a.X + (b.X - a.X) * (y - a.Y) / (b.Y - a.Y))
				end
			end
			table.sort(crossings)
			for index = 1, #crossings - 1, 2 do
				used += 1
				local span = spans[used]
				if not span then
					span = Theme.MakeFrame(fill, "Span", GOLD, 0)
					span.BackgroundTransparency = 0.30
					spans[used] = span
				end
				span.Position = UDim2.new(crossings[index], 0, 0, top)
				span.Size = UDim2.new(crossings[index + 1] - crossings[index], 0, 0, bottom - top)
				span.Visible = true
			end
		end
		for index = used + 1, #spans do
			spans[index].Visible = false
		end

		local thickness = math.clamp(height * 0.014, 2, 5)
		for index, point in points do
			positionLine(inner[index], CENTER, point, 1)
			positionLine(edges[index], point, points[index % #AXES + 1], thickness)
			dots[index].Position = pointAt(point)
		end
	end

	local motion: RBXScriptConnection? = nil
	local started = false
	local function stopMotion()
		if motion then
			motion:Disconnect()
			motion = nil
		end
	end
	area.Destroying:Connect(stopMotion)
	area:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)

	return function(values: { [string]: number })
		stopMotion()
		local target = {}
		for index, axis in AXES do
			target[index] = math.clamp(values[axis.id], 0, 100) / 100
		end
		local first = not started
		started = true
		if reduced() then
			amounts = target
			shape.Visible = true
			draw()
			return
		end

		shape.Visible = not first
		local from = table.clone(amounts)
		local duration = if first then 0.5 else 0.3
		local elapsed = if first then -0.43 else 0
		motion = RunService.RenderStepped:Connect(function(dt: number)
			if not area.Parent then
				stopMotion()
				return
			end
			elapsed += dt
			local snap = reduced()
			if elapsed < 0 and not snap then
				return
			end
			shape.Visible = true
			local finished = true
			for index in AXES do
				local delay = if first then (index - 1) * 0.06 else 0
				local progress = if snap then 1 else math.clamp((elapsed - delay) / duration, 0, 1)
				local easing = if first then Enum.EasingStyle.Back else Enum.EasingStyle.Quad
				local alpha = if progress == 0 or progress == 1
					then progress
					else TweenService:GetValue(progress, easing, Enum.EasingDirection.Out)
				amounts[index] = from[index] + (target[index] - from[index]) * alpha
				finished = finished and progress == 1
			end
			draw()
			if finished then
				stopMotion()
			end
		end)
	end
end

return WinnerRadar
