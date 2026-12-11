--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Tools = require(ReplicatedStorage.Shared.MatchTools)
local PopupKit = require(script.Parent.PopupKit)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

local TowerGateView = {}
local C = Style.Colors
local INK = Color3.fromHex("101022")
local PINK = Color3.fromHex("FF65D2")
local MILESTONES = { 10, 25, 50, 75, 100 }

type Actions = { enter: () -> (), skip: () -> (), leave: () -> () }

local function rect(object: GuiObject, x: number, y: number, w: number, h: number)
	object.Position = UDim2.fromScale(x, y)
	object.Size = UDim2.fromScale(w, h)
end

local function caption(parent: Instance, name: string, size: number, ink: number): TextLabel
	local text = PopupKit.text(parent, name, size, C.white, ink)
	local stroke = text:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = INK
	end
	return text
end

local function square(parent: Instance, name: string, x: number, y: number, edge: number): Frame
	local mark = Theme.MakeFrame(parent, name, nil, 0)
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.SizeConstraint = Enum.SizeConstraint.RelativeYY
	rect(mark, x, y, edge, edge)
	return mark
end

local function sword(parent: GuiObject, x: number, tilt: number)
	local emblem = square(parent, "Sword", x, 0.5, 0.88)
	emblem.Rotation = tilt
	local blade = Theme.MakeFrame(emblem, "Blade", C.white, 1)
	rect(blade, 0.38, 0.17, 0.24, 0.49)
	PopupKit.gradient(blade, Color3.fromHex("F4FEFF"), Color3.fromHex("91C6E8"))
	PopupKit.stroke(blade, 1, INK)
	local tip = Theme.MakeFrame(emblem, "Tip", Color3.fromHex("F4FEFF"), 1)
	rect(tip, 0.413, 0.09, 0.174, 0.174)
	tip.Rotation = 45
	local grip = Theme.MakeFrame(emblem, "Grip", Color3.fromHex("7D4A67"), 2)
	rect(grip, 0.425, 0.61, 0.15, 0.26)
	PopupKit.stroke(grip, 1, INK)
	local crossbar = Theme.MakeFrame(emblem, "GoldGuard", C.yellow, 2)
	rect(crossbar, 0.22, 0.56, 0.56, 0.14)
	PopupKit.stroke(crossbar, 1, INK)
end

local function gem(parent: GuiObject, name: string, y: number, edge: number): UIGradient
	local frame = square(parent, name, 0.29, y, edge)
	local collar = Theme.MakeFrame(frame, "Setting", Color3.fromHex("49205E"), 3)
	rect(collar, 0, 0.28, 1, 0.44)
	PopupKit.stroke(collar, 2, INK)
	local stone = Theme.MakeFrame(frame, "Stone", C.white, 3)
	rect(stone, 0.19, 0.19, 0.62, 0.62)
	stone.Rotation = 45
	PopupKit.stroke(stone, 2, Color3.fromHex("CF9CE3"))
	return PopupKit.gradient(stone, Color3.fromHex("9757BC"), Color3.fromHex("30174E"))
end

local function group(parent: Instance, name: string): CanvasGroup
	local item = Instance.new("CanvasGroup")
	item.Name = name
	item.BackgroundTransparency = 1
	item.Parent = parent
	return item
end

local function bevelButton(
	parent: GuiObject,
	name: string,
	text: string,
	colors: { Color3 },
	size: number,
	action: () -> ()
)
	local button = PopupKit.chunky(parent, name, text, colors, size, {
		scale = 1.07,
		tilt = if name == "SkipFloor" then 3 else -3,
		seconds = 0.10,
		pressSeconds = 0.12,
		preferredInput = true,
	}, action)
	local corner = button.visual:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0, 5)
	end
	local lip = PopupKit.stroke(button.visual, 1.5, colors[1]:Lerp(C.white, 0.64))
	lip.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	lip.Transparency = 0.30
	return button
end

function TowerGateView.new(root: Frame, actions: Actions)
	local header = Theme.MakeFrame(root, "GateTitle", nil, 0)
	header.Size = UDim2.fromScale(1, 1)
	local heading = Theme.MakeFrame(header, "TitleAndSwords", nil, 0)
	heading.AnchorPoint = Vector2.new(0.5, 0.5)
	rect(heading, 0.5, 0.095, 0.42, 0.059)
	local headingLimit = Instance.new("UISizeConstraint")
	headingLimit.MaxSize = Vector2.new(416, 62)
	headingLimit.Parent = heading
	local title = caption(heading, "BattleTower", 52, 4)
	title.Text = "BATTLE TOWER"
	rect(title, 0.105, 0, 0.79, 1)
	local titleFill = PopupKit.gradient(title, Color3.fromHex("FFED77"), Color3.fromHex("FF9224"))
	local leftSword = Theme.MakeFrame(heading, "LeftSwordMount", nil, 0)
	local rightSword = Theme.MakeFrame(heading, "RightSwordMount", nil, 0)
	rect(leftSword, 0, 0, 0.13, 1)
	rect(rightSword, 0.87, 0, 0.13, 1)
	sword(leftSword, 0.5, -33)
	sword(rightSword, 0.5, 33)

	local floorTitle = caption(header, "Floor", 58, 4)
	rect(floorTitle, 0.22, 0.125, 0.56, 0.066)
	local boss = caption(header, "Boss", 32, 3)
	rect(boss, 0.24, 0.192, 0.52, 0.046)
	local count = caption(header, "Countdown", 74, 4)
	count.AnchorPoint = Vector2.new(0.5, 0.5)
	rect(count, 0.5, 0.187, 0.28, 0.105)
	local counterScale = Instance.new("UIScale")
	counterScale.Parent = count
	count.Visible = false

	local rail = group(root, "TowerProgress")
	rail.SizeConstraint = Enum.SizeConstraint.RelativeYY
	rect(rail, 0.014, 0.126, 0.23, 0.79)
	local function railY(floor: number): number
		return 0.91 - 0.81 * math.clamp(floor / Config.TowerFloors, 0, 1)
	end
	local track = Style.Panel(rail, "Pillar", Color3.fromHex("281442"), Color3.fromHex("120B2C"), 5)
	rect(track, 0.235, railY(100), 0.11, railY(0) - railY(100))
	local trim = Theme.MakeFrame(track, "Edge", Color3.fromHex("C173EA"), 4)
	rect(trim, 0.20, 0, 0.12, 1)
	local fill = Theme.MakeFrame(track, "Cleared", Color3.fromHex("B564E9"), 4)
	fill.AnchorPoint = Vector2.new(0.5, 1)
	fill.Position = UDim2.fromScale(0.54, 1)
	PopupKit.gradient(fill, Color3.fromHex("F8ABFF"), Color3.fromHex("8B4ADB"))
	for _, y in { railY(100) - 0.039, railY(0) + 0.043 } do
		local cap = Style.Panel(rail, "PillarCap", Color3.fromHex("8150AC"), Color3.fromHex("321B55"), 3)
		cap.AnchorPoint = Vector2.new(0.5, 0.5)
		rect(cap, 0.29, y, 0.25, 0.022)
	end
	local gems = {}
	for _, floor in MILESTONES do
		local y = railY(floor)
		gems[floor] = gem(rail, "Gem" .. floor, y, 0.062)
		local number = caption(rail, "Milestone" .. floor, 24, 2.5)
		number.Text = tostring(floor)
		number.TextXAlignment = Enum.TextXAlignment.Left
		number.AnchorPoint = Vector2.new(0, 0.5)
		rect(number, 0.49, y, 0.48, 0.066)
	end
	local start = gem(rail, "StartGem", railY(0) + 0.053, 0.051)
	start.Color = ColorSequence.new(Color3.fromHex("FFC5F3"), PINK)
	local marker = square(rail, "YourMarker", 0.29, railY(1), 0.084)
	marker.BackgroundColor3, marker.BackgroundTransparency = C.navy, 0
	PopupKit.corner(marker, 60)
	PopupKit.stroke(marker, 2.5, Color3.fromHex("FFDD7C"))
	local headshot = Instance.new("ImageLabel")
	headshot.Name = "YourHeadshot"
	headshot.BackgroundTransparency = 1
	headshot.Size = UDim2.fromScale(1, 1)
	headshot.ScaleType = Enum.ScaleType.Crop
	headshot.Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(Players.LocalPlayer.UserId)
	PopupKit.corner(headshot, 60)
	headshot.Parent = marker
	marker.ZIndex, headshot.ZIndex = 5, 6

	local buttons = group(root, "GateActions")
	buttons.AnchorPoint = Vector2.new(0.5, 1)
	rect(buttons, 0.5, 0.91, 0.56, 0.27)
	local buttonsLimit = Instance.new("UISizeConstraint")
	buttonsLimit.MinSize, buttonsLimit.MaxSize = Vector2.new(290, 104), Vector2.new(690, 220)
	buttonsLimit.Parent = buttons
	local lime = { Color3.fromHex("B4FB40"), Color3.fromHex("60BE14") }
	local enter = bevelButton(buttons, "Enter", "ENTER", lime, 46, actions.enter)
	local skip = bevelButton(buttons, "SkipFloor", "SKIP FLOOR", PopupKit.BLUE, 33, actions.skip)
	local leave = bevelButton(buttons, "Leave", "LEAVE", PopupKit.RED, 30, actions.leave)
	local function placeAction(button: TextButton, x: number, y: number, w: number, h: number)
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		rect(button, x, y, w, h)
		local limit = Instance.new("UISizeConstraint")
		limit.MinSize = Vector2.new(0, 44)
		limit.Parent = button
	end
	placeAction(enter.hitbox, 0.285, 0.35, 0.39, 0.40)
	placeAction(skip.hitbox, 0.715, 0.35, 0.39, 0.40)
	placeAction(leave.hitbox, 0.5, 0.76, 0.32, 0.28)

	local nextArrow = square(skip.visual, "Next", 0.88, 0.51, 0.42)
	for _, spec in { { 0.40, 0.38, 42 }, { 0.40, 0.62, -42 } } do
		local arm = Theme.MakeFrame(nextArrow, "Chevron", C.white, 1)
		arm.AnchorPoint = Vector2.new(0.5, 0.5)
		rect(arm, spec[1], spec[2], 0.62, 0.15)
		arm.Rotation = spec[3]
		PopupKit.stroke(arm, 1, INK)
	end
	local stop = Theme.MakeFrame(nextArrow, "Stop", C.white, 1)
	rect(stop, 0.73, 0.24, 0.13, 0.52)
	PopupKit.stroke(stop, 1, INK)
	local badge = Style.Panel(skip.visual, "Price", Color3.fromHex("1D3D7C"), Color3.fromHex("101A4C"), 8)
	badge.AnchorPoint = Vector2.new(1, 0.5)
	badge.Position, badge.Size = UDim2.new(1, -3, 0, 1), UDim2.fromOffset(48, 22)
	badge.ZIndex = 4
	local robux = Instance.new("ImageLabel")
	robux.Name = "Robux"
	robux.BackgroundTransparency = 1
	robux.Image = Tools.RobuxIcon
	robux.ZIndex = 5
	rect(robux, 0.10, 0.19, 0.29, 0.62)
	robux.Parent = badge
	local price = caption(badge, "Amount", 19, 2)
	price.Text = tostring(Tools.TowerSkipPrice)
	price.ZIndex = 5
	rect(price, 0.40, 0, 0.52, 1)

	local version = 0
	local fades: { Tween } = {}
	local pop: Tween? = nil
	local ready = false

	local function resetFades()
		for _, tween in fades do
			tween:Cancel()
		end
		table.clear(fades)
	end

	local function setFloor(floor: number, completed: number)
		floorTitle.Text = "FLOOR " .. floor
		fill.Size = UDim2.fromScale(0.64, math.clamp(completed / Config.TowerFloors, 0, 1))
		marker.Position = UDim2.fromScale(0.29, railY(floor))
		for milestone, color in gems do
			color.Color = if milestone <= floor
				then ColorSequence.new(Color3.fromHex("F9BDFF"), Color3.fromHex("C047DA"))
				else ColorSequence.new(Color3.fromHex("9757BC"), Color3.fromHex("30174E"))
		end
	end

	local function setHeading(isReady: boolean)
		header.Visible, boss.Visible = true, not isReady
		titleFill.Enabled = not isReady
		leftSword.Visible, rightSword.Visible = not isReady, not isReady
		rect(
			heading,
			0.5,
			if isReady then 0.061 else 0.095,
			if isReady then 0.27 else 0.42,
			if isReady then 0.040 else 0.059
		)
		rect(floorTitle, 0.22, if isReady then 0.086 else 0.125, 0.56, if isReady then 0.053 else 0.066)
	end

	local function cancelReady()
		ready = false
		version += 1
		if pop then
			pop:Cancel()
			pop = nil
		end
		count.Visible = false
	end

	return {
		ShowPreview = function(floor: number, completed: number, bossName: string?, complete: boolean)
			cancelReady()
			resetFades()
			setHeading(false)
			setFloor(floor, completed)
			if complete then
				floorTitle.Text = "TOWER COMPLETE!"
			end
			boss.Text = if complete
				then ("ALL %d FLOORS COMPLETE"):format(Config.TowerFloors)
				elseif bossName then "BOSS: " .. string.upper(bossName)
				else ""
			rail.Visible, buttons.Visible = true, true
			rail.GroupTransparency, buttons.GroupTransparency = 0, 0
			local canSkip = not complete and floor < Config.TowerFloors
			enter.hitbox.Visible, skip.hitbox.Visible = not complete, canSkip
			enter.SetEnabled(not complete)
			leave.SetEnabled(true)
			enter.hitbox.Position = UDim2.fromScale(if canSkip then 0.285 else 0.5, 0.35)
		end,
		ShowReady = function(floor: number, completed: number, endsAt: number)
			cancelReady()
			resetFades()
			ready = true
			local stamp = version
			setHeading(true)
			setFloor(floor, completed)
			enter.SetEnabled(false)
			skip.SetEnabled(false)
			leave.SetEnabled(false)
			for _, panel in { rail, buttons } do
				if PopupKit.reduced() then
					panel.Visible = false
				else
					local fade = PopupKit.tween(panel, Config.TowerGateTransitionSeconds, { GroupTransparency = 1 })
					table.insert(fades, fade)
					fade.Completed:Once(function()
						if ready and stamp == version then
							panel.Visible = false
						end
					end)
				end
			end
			count.Visible = true
			task.spawn(function()
				local previous = -1
				while ready and stamp == version do
					local remaining = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
					if remaining ~= previous then
						previous = remaining
						count.Text = if remaining == 0 then "GO!" else tostring(remaining)
						count.TextColor3 = if remaining == 0 then C.yellow else C.white
						if pop then
							pop:Cancel()
						end
						counterScale.Scale = if PopupKit.reduced() then 1 else 1.6
						if not PopupKit.reduced() then
							pop = PopupKit.tween(
								counterScale,
								Config.TowerCountdownPopSeconds,
								{ Scale = 1 },
								Enum.EasingStyle.Back
							)
						end
					end
					if remaining == 0 then
						break
					end
					task.wait(0.04)
				end
			end)
		end,
		ShowBuild = function()
			cancelReady()
			resetFades()
			header.Visible, buttons.Visible, rail.Visible = false, false, true
			rail.GroupTransparency = 0
		end,
		Hide = function()
			cancelReady()
			resetFades()
			header.Visible, buttons.Visible, rail.Visible = false, false, false
		end,
		SetSkip = function(hasCredit: boolean, enabled: boolean)
			skip.SetText(if hasCredit then "USE SKIP CREDIT" else "SKIP FLOOR")
			skip.label.Position = UDim2.fromScale(if hasCredit then 0.5 else 0.45, 0.5)
			skip.label.Size = UDim2.new(if hasCredit then 1 else 0.82, -8, 1, -8)
			nextArrow.Visible = not hasCredit
			badge.Visible = not hasCredit
			skip.SetEnabled(not ready and (hasCredit or enabled))
		end,
	}
end

return TowerGateView
