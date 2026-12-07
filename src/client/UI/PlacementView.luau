--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Categories = require(ReplicatedStorage.Shared.Categories)
local CardView = require(script.Parent.CardView)
local Theme = require(script.Parent.Theme)

local COLORS = Theme.Colors
local STAT_COLORS = { COLORS.peach, COLORS.mint, COLORS.sky, COLORS.lavender, COLORS.lemon }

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
	return Theme.MakeLabel(parent, name, Theme.DisplayFont, color, size)
end

local function portrait(parent: Instance, card: CardView.CardInfo, x: number, y: number, w: number, h: number)
	local art = CardView.CreatePortrait(card)
	rect(art, x, y, w, h)
	art.Parent = parent
end

function PlacementView.new(parent: Instance, onPlace: (string, string) -> ())
	local root = Theme.MakeFrame(parent, "Placement", nil, 0)
	rect(root, 0.025, 0.28, 0.95, 0.68)

	local vs = label(root, "Versus", COLORS.berry, 44)
	rect(vs, 0.45, 0.26, 0.10, 0.45)
	vs.Text = "VS"

	local timer = label(root, "Timer", COLORS.ink, 24)
	rect(timer, 0.30, 0.85, 0.40, 0.15)

	local layout = Theme.MakeFrame(root, "Lineups", nil, 0)
	rect(layout, 0, 0, 1, 0.85)
	local currentRound = 0

	local function showSide(side: Side, ownSide: boolean, picking: boolean, newRound: boolean)
		local rail = Theme.MakeFrame(layout, "Attributes", nil, 0)
		rect(rail, if ownSide then 0 else 0.76, 0.04, 0.24, 0.92)

		for order, category in Categories do
			local assigned = side.slots[category.id]
			local button = Instance.new("TextButton")
			button.Name = category.id
			button.Text = ""
			button.BackgroundColor3 = STAT_COLORS[order]
			button.AutoButtonColor = ownSide and picking and assigned == nil
			button.Selectable = button.AutoButtonColor
			rect(button, 0.03, (order - 1) * 0.20, 0.94, 0.18)
			Theme.AddCorner(button, 8)
			Theme.AddStroke(button, 1)
			button.Parent = rail

			local caption = label(button, "Stat", COLORS.ink, 18)
			rect(caption, 0.06, 0.09, 0.57, 0.82)
			caption.Text = category.name
			if assigned then
				portrait(button, assigned, 0.68, 0.08, 0.28, 0.84)
			else
				local mark = label(button, "Empty", COLORS.muted, 22)
				rect(mark, 0.68, 0.08, 0.28, 0.84)
				mark.Text = if button.AutoButtonColor then "+" else "–"
			end
			if button.AutoButtonColor then
				button.Activated:Connect(function()
					onPlace(side.card.id, category.id)
				end)
			end
		end

		local focus = Theme.MakeFrame(layout, "CurrentCard", if ownSide then COLORS.sky else COLORS.pink, 12)
		rect(focus, if ownSide then 0.25 else 0.56, 0.06, 0.19, 0.88)
		Theme.AddStroke(focus, 2)
		local name = label(focus, "Player", COLORS.ink, 18)
		rect(name, 0.04, 0.02, 0.92, 0.15)
		name.Text = if ownSide then "YOU" else side.name
		portrait(focus, side.card, 0.06, 0.19, 0.88, 0.58)
		local cardName = label(focus, "Character", COLORS.ink, 20)
		rect(cardName, 0.05, 0.79, 0.9, 0.19)
		cardName.TextWrapped = true
		cardName.Text = side.card.name

		if newRound then
			local scale = Instance.new("UIScale")
			scale.Scale = 0.85
			scale.Parent = focus
			TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
	end

	local function show(state: State, isCurrent: () -> boolean): (string, string)
		local mySide = if state.sides[1].userId == Players.LocalPlayer.UserId then 1 else 2
		local you, opponent = state.sides[mySide], state.sides[3 - mySide]
		local choosing = state.phase == "Placement"
		local newRound = choosing and currentRound ~= state.round
		currentRound = if state.phase == "PlacementDone" then 0 else state.round
		layout:ClearAllChildren()
		showSide(you, true, choosing and not you.ready, newRound)
		showSide(opponent, false, false, newRound)

		if not choosing then
			local done = state.phase == "PlacementDone"
			timer.TextColor3 = COLORS.green
			timer.Text = if done then "Showdown next!" else "Assigned!"
			return if done then "Fighters Ready!" else "Build Your Fighter", `Card {state.round} / {#Categories}`
		end

		task.spawn(function()
			while isCurrent() do
				local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
				timer.Text = `{left}s`
				timer.TextColor3 = if left <= 5 then COLORS.berry else COLORS.ink
				if left == 0 then
					break
				end
				task.wait(0.1)
			end
		end)
		local hint = if you.ready
			then "Assigned! Waiting for your opponent."
			else "Tap an open attribute to assign your card."
		return "Build Your Fighter", `Card {state.round} / {#Categories}   ·   {hint}`
	end

	return { Show = show }
end

return PlacementView
