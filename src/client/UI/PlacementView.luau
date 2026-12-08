--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Categories = require(ReplicatedStorage.Shared.Categories)
local Art = require(script.Parent.Art)
local ArenaAudio = require(script.Parent.ArenaAudio)
local CardView = require(script.Parent.CardView)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

local C = Style.Colors
-- Side colours (see "Look & feel"): you = blue, opponent = red.
local SIDE = {
	[true] = { top = C.blueLight, bottom = C.blue },
	[false] = { top = Color3.fromRGB(255, 120, 110), bottom = C.redDark },
}

type Side = {
	userId: number,
	name: string,
	card: CardView.CardInfo,
	slots: { [string]: CardView.CardInfo },
	ready: boolean,
}
export type State = { phase: string, sides: { Side }, round: number, endsAt: number }

local PlacementView = {}

local function rect(object: GuiObject, x: number, y: number, w: number, h: number)
	object.Position = UDim2.fromScale(x, y)
	object.Size = UDim2.fromScale(w, h)
end

local function label(parent: Instance, name: string, color: Color3, size: number): TextLabel
	return Style.Text(parent, name, size, color)
end

local function portrait(parent: Instance, card: CardView.CardInfo, x: number, y: number, w: number, h: number)
	local art = CardView.CreatePortrait(card)
	rect(art, x, y, w, h)
	art.Parent = parent
end

function PlacementView.new(parent: Instance, onPlace: (string, string) -> ())
	local root = Theme.MakeFrame(parent, "Placement", nil, 0)
	rect(root, 0.01, 0.2, 0.98, 0.79)

	local vs = Art.Image(root, "vs")
	vs.AnchorPoint = Vector2.new(0.5, 0.5)
	vs.Position = UDim2.fromScale(0.5, 0.42)
	vs.Size = UDim2.fromScale(0.11, 0.42)
	vs.ZIndex = 3

	local timer = label(root, "Timer", C.yellow, 34)
	rect(timer, 0.3, 0.9, 0.4, 0.1)

	local layout = Theme.MakeFrame(root, "Lineups", nil, 0)
	rect(layout, 0, 0, 1, 0.97)
	local currentRound = 0
	local shown: { [number]: { [string]: CardView.CardInfo } } = {}

	local function showSide(side: Side, ownSide: boolean, picking: boolean, newRound: boolean)
		local rail = Theme.MakeFrame(layout, "Attributes", nil, 0)
		rect(rail, if ownSide then 0 else 0.73, 0, 0.27, 1)
		local colors = SIDE[ownSide]
		local placed = false

		for order, category in Categories do
			local assigned = side.slots[category.id]
			local previous = shown[side.userId] and shown[side.userId][category.id]
			local open = ownSide and picking and assigned == nil
			local button = Instance.new("TextButton")
			button.Name = category.id
			button.Text = ""
			button.AutoButtonColor = false
			button.Selectable = open
			button.BackgroundColor3 = C.white
			rect(button, 0.02, (order - 1) * 0.2 + 0.003, 0.96, 0.194)
			Theme.AddCorner(button, 12)
			Theme.AddStroke(button, 3, if open then C.yellow else C.navy)
			local fill = Instance.new("UIGradient")
			fill.Rotation = 90
			fill.Color = if assigned or open
				then ColorSequence.new(colors.top, colors.bottom)
				else ColorSequence.new(C.navySoft, C.navy)
			fill.Parent = button
			button.Parent = rail

			local icon = Art.Image(button, category.id)
			icon.Position = UDim2.fromScale(0.02, 0.04)
			icon.Size = UDim2.fromScale(0.92, 0.92)
			icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
			local caption = label(button, "Stat", C.white, 22)
			caption.TextXAlignment = Enum.TextXAlignment.Left
			rect(caption, 0.26, 0.12, 0.44, 0.76)
			caption.Text = category.name
			if assigned then
				portrait(button, assigned, 0.72, 0.08, 0.26, 0.84)
				if ownSide and shown[side.userId] and not previous then
					placed = true
				end
				if
					shown[side.userId]
					and (not previous or previous.id ~= assigned.id)
					and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true
				then
					Style.Pop(button, 0.9)
				end
			else
				local mark = label(button, "Empty", if open then C.yellow else C.grey, 30)
				rect(mark, 0.72, 0.08, 0.26, 0.84)
				mark.Text = if open then "+" else "?"
			end
			if open then
				local scale = Instance.new("UIScale")
				scale.Parent = button
				button.MouseEnter:Connect(function()
					TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
				end)
				button.MouseLeave:Connect(function()
					TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
				end)
				button.Activated:Connect(function()
					onPlace(side.card.id, category.id)
				end)
			end
		end

		if placed then
			ArenaAudio.Play("assign")
		end
		shown[side.userId] = side.slots
		local focus = Style.Panel(layout, "CurrentCard", colors.top, colors.bottom, 16)
		rect(focus, if ownSide then 0.285 else 0.555, 0.02, 0.16, 0.91)
		local name = label(focus, "Player", C.white, 22)
		rect(name, 0.04, 0.02, 0.92, 0.13)
		name.Text = if ownSide then "YOU" else side.name
		portrait(focus, side.card, 0.06, 0.16, 0.88, 0.62)
		local cardName = label(focus, "Character", C.yellow, 22)
		rect(cardName, 0.05, 0.8, 0.9, 0.18)
		cardName.TextWrapped = true
		cardName.Text = side.card.name

		if newRound and Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true then
			local scale = Instance.new("UIScale")
			scale.Scale = 0.85
			scale.Parent = focus
			TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
	end

	local function show(state: State, isCurrent: () -> boolean): (string, string)
		local mySide = 1
		for i, side in state.sides do
			if side.userId == Players.LocalPlayer.UserId then
				mySide = i
				break
			end
		end
		local opponentIndex = (mySide - 1 + (state.round - 1) % (#state.sides - 1) + 1) % #state.sides + 1
		local you, opponent = state.sides[mySide], state.sides[opponentIndex]
		local choosing = state.phase == "Placement"
		local newRound = choosing and currentRound ~= state.round
		currentRound = if state.phase == "PlacementDone" then 0 else state.round
		layout:ClearAllChildren()
		showSide(you, true, choosing and not you.ready, newRound)
		showSide(opponent, false, false, newRound)
		if state.phase == "PlacementDone" then
			table.clear(shown)
		end

		if not choosing then
			local done = state.phase == "PlacementDone"
			timer.TextColor3 = C.green
			timer.Text = if done then "Showdown next!" else "Assigned!"
			return if done then "FIGHTERS READY!" else "BUILD YOUR FIGHTER!", `Card {state.round} / {#Categories}`
		end

		task.spawn(function()
			while isCurrent() do
				local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
				timer.Text = `{left}s`
				timer.TextColor3 = if left <= 5 then C.red else C.yellow
				if left == 0 then
					break
				end
				task.wait(0.1)
			end
		end)
		local hint = if you.ready
			then "Assigned! Waiting for your opponent."
			else "Tap an open attribute to assign your card."
		return "BUILD YOUR FIGHTER!", `Card {state.round} / {#Categories}   ·   {hint}`
	end

	return { Show = show }
end

return PlacementView
