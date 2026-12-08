--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Categories = require(ReplicatedStorage.Shared.Categories)
local Config = require(ReplicatedStorage.Shared.Config)

local Art = require(script.Parent.Art)
local ArenaAudio = require(script.Parent.ArenaAudio)
local CardView = require(script.Parent.CardView)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)
local C = Style.Colors

export type Boss = { card: CardView.CardInfo, stats: { [string]: number }, average: number }
export type Build = {
	card: CardView.CardInfo?,
	slots: { [string]: CardView.CardInfo },
	round: number,
	revision: number,
	endsAt: number,
	rerolls: number,
}
type Callbacks = {
	enter: () -> (),
	leave: () -> (),
	skip: () -> (),
	reroll: (number) -> (),
	place: (number, string, string) -> (),
}
local TowerView = {}

local function rect(object: GuiObject, x: number, y: number, width: number, height: number)
	object.Position = UDim2.fromScale(x, y)
	object.Size = UDim2.fromScale(width, height)
end

local function label(parent: Instance, name: string, value: string, size: number, color: Color3): TextLabel
	local item = Style.Text(parent, name, size, color)
	item.Text = value
	return item
end

local function squareArt(parent: Instance, card: CardView.CardInfo): Frame
	local item = CardView.CreatePortrait(card)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = item
	item.Parent = parent
	return item
end

function TowerView.new(parent: Instance, callbacks: Callbacks)
	local root = Theme.MakeFrame(parent, "Tower", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	local rail = Style.Panel(root, "Progress", C.navySoft, C.navy, 14)
	rect(rail, 0.025, 0.14, 0.12, 0.68)
	local track = Theme.MakeFrame(rail, "Track", C.navy, 6)
	rect(track, 0.19, 0.09, 0.11, 0.82)
	local fill = Theme.MakeFrame(track, "Cleared", C.blueLight, 6)
	fill.AnchorPoint = Vector2.new(0, 1)
	fill.Position = UDim2.fromScale(0, 1)

	for _, floor in { 10, 25, 50, 75, 100 } do
		local fraction = 1 - floor / Config.TowerFloors
		local mark = Theme.MakeFrame(rail, "Mark" .. floor, C.white, 6)
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Position = UDim2.fromScale(0.25, 0.09 + 0.82 * fraction)
		mark.Size = UDim2.fromOffset(10, 10)
		local number = label(rail, "Milestone" .. floor, tostring(floor), 18, C.white)
		number.AnchorPoint = Vector2.new(0, 0.5)
		rect(number, 0.40, 0.09 + 0.82 * fraction, 0.56, 0.12)
	end
	local indicator = Theme.MakeFrame(rail, "CurrentFloor", C.yellow, 6)
	indicator.AnchorPoint = Vector2.new(0.5, 0.5)
	indicator.Size = UDim2.fromOffset(15, 15)
	Theme.AddStroke(indicator, 2, C.navy)

	local header = label(root, "Header", "BATTLE TOWER", 34, C.yellow)
	rect(header, 0.16, 0.025, 0.67, 0.10)
	local title = label(root, "Floor", "", 48, C.white)
	rect(title, 0.16, 0.125, 0.67, 0.12)
	local note = label(root, "Subtitle", "", 22, C.white)
	rect(note, 0.17, 0.245, 0.58, 0.08)

	local bossPanel = Style.Panel(root, "Boss", C.navySoft, C.navy, 14)
	rect(bossPanel, 0.76, 0.25, 0.22, 0.58)
	local bossContent = Theme.MakeFrame(bossPanel, "Content", nil, 0)
	bossContent.Size = UDim2.fromScale(1, 1)
	local middle = Theme.MakeFrame(root, "Selection", nil, 0)
	rect(middle, 0.16, 0.33, 0.58, 0.29)

	local previewActions = Theme.MakeFrame(root, "PreviewActions", nil, 0)
	previewActions.AnchorPoint = Vector2.new(0.5, 1)
	previewActions.Position = UDim2.fromScale(0.45, 0.90)
	previewActions.Size = UDim2.new(0.58, 0, 0, 50)
	local enter = Style.Button(previewActions, "Enter", "ENTER", "yellow", callbacks.enter)
	rect(enter.button, 0.00, 0, 0.32, 1)
	local skip = Style.Button(previewActions, "Skip", "SKIP FLOOR", "blue", callbacks.skip)
	rect(skip.button, 0.34, 0, 0.32, 1)
	local leave = Style.Button(previewActions, "Leave", "LEAVE", "red", callbacks.leave)
	rect(leave.button, 0.68, 0, 0.32, 1)

	local hand = Theme.MakeFrame(root, "Attributes", nil, 0)
	hand.AnchorPoint = Vector2.new(0, 1)
	hand.Position = UDim2.new(0.16, 0, 1, -56)
	hand.Size = UDim2.fromScale(0.58, 0.19)
	local minHand = Instance.new("UISizeConstraint")
	minHand.MinSize = Vector2.new(0, 47)
	minHand.Parent = hand
	local slots: { [string]: { control: Style.Button, graphic: Frame? } } = {}
	local latest: Build? = nil
	for i, category in Categories do
		local control = Style.Button(hand, category.id, category.name, "blue", function()
			local state = latest
			if state and state.card and not state.slots[category.id] then
				callbacks.place(state.revision, state.card.id, category.id)
			end
		end)
		rect(control.button, (i - 1) * 0.2 + 0.006, 0.03, 0.188, 0.94)
		local icon = Art.Image(control.button, category.id)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		rect(icon, 0.50, 0.04, 0.44, 0.53)
		control.label.AnchorPoint = Vector2.zero
		rect(control.label, 0.02, 0.60, 0.96, 0.33)
		slots[category.id] = { control = control, graphic = nil }
	end

	local reroll = Style.Button(root, "Reroll", "", "green", function()
		local state = latest
		if state and state.card and state.rerolls > 0 then
			callbacks.reroll(state.revision)
		end
	end)
	reroll.button.AnchorPoint = Vector2.new(0.5, 1)
	reroll.button.Position = UDim2.new(0.45, 0, 1, -7)
	reroll.button.Size = UDim2.fromOffset(162, 44)

	local quit = Style.Button(root, "Quit", "LEAVE", "red", callbacks.leave)
	quit.button.AnchorPoint = Vector2.new(1, 0)
	quit.button.Position = UDim2.new(1, -8, 0, 7)
	quit.button.Size = UDim2.fromOffset(84, 44)

	local activeFloor = 0
	local lastRevision: number? = nil
	local timerThread = 0

	local function showBoss(boss: Boss?)
		bossContent:ClearAllChildren()
		bossPanel.Visible = boss ~= nil
		if not boss then
			return
		end
		local name = label(bossContent, "Name", "BOSS · " .. boss.card.name, 20, C.yellow)
		rect(name, 0.04, 0.02, 0.92, 0.13)
		local face = squareArt(bossContent, boss.card)
		face.AnchorPoint = Vector2.new(0.5, 0.5)
		rect(face, 0.5, 0.33, 0.57, 0.33)
		for index, category in Categories do
			local row = label(
				bossPanel,
				category.id,
				string.format("%s   %d", category.name, boss.stats[category.id]),
				16,
				C.white
			)
			rect(row, 0.06, 0.52 + (index - 1) * 0.07, 0.88, 0.068)
		end
		local avg = label(bossContent, "Average", ("AVG SCORE  %.1f"):format(boss.average), 18, C.yellow)
		rect(avg, 0.03, 0.88, 0.94, 0.10)
	end

	local function setFloor(floor: number, cleared: number)
		activeFloor = floor
		title.Text = "FLOOR " .. floor
		fill.Size = UDim2.fromScale(1, cleared / Config.TowerFloors)
		indicator.Position = UDim2.fromScale(0.25, 0.09 + 0.82 * (1 - floor / Config.TowerFloors))
	end

	local function showPreview(state: { [string]: any })
		timerThread += 1
		lastRevision = nil
		latest = nil
		middle.Visible, hand.Visible, reroll.button.Visible, quit.button.Visible = false, false, false, false
		previewActions.Visible = true
		enter.button.Visible = not state.complete
		skip.button.Visible = not state.complete and state.floor < Config.TowerFloors
		setFloor(state.floor, state.completed)
		title.Text = if state.complete then "TOWER COMPLETE!" else "FLOOR " .. state.floor
		note.Text = if state.complete
			then ("ALL %d FLOORS COMPLETE"):format(Config.TowerFloors)
			else ("FLOOR %d / %d · BOSS: %s"):format(state.floor, Config.TowerFloors, state.boss.card.name)
		showBoss(state.boss)
	end

	local function showReady(state: { [string]: any })
		timerThread += 1
		local stamp = timerThread
		latest = nil
		lastRevision = nil
		setFloor(state.floor, state.completed)
		showBoss(state.boss)
		previewActions.Visible, middle.Visible, hand.Visible, reroll.button.Visible = false, false, false, false
		quit.button.Visible = true
		task.spawn(function()
			while stamp == timerThread do
				local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
				note.Text = if left > 0 then "GET READY · " .. left else "GO!"
				if left == 0 then
					break
				end
				task.wait(0.1)
			end
		end)
	end

	local function showBuild(state: Build)
		timerThread += 1
		local stamp = timerThread
		local previous = latest
		latest = state
		middle.Visible, hand.Visible, reroll.button.Visible = true, true, true
		reroll.label.Text = ("REROLL · %d LEFT"):format(state.rerolls)
		Style.SetEnabled(reroll, state.card ~= nil and state.rerolls > 0)
		for _, category in Categories do
			local slot = slots[category.id]
			local assigned = state.slots[category.id]
			if assigned and previous and not previous.slots[category.id] then
				ArenaAudio.Play("assign")
			end
			if slot.graphic then
				slot.graphic:Destroy()
				slot.graphic = nil
			end
			Style.SetEnabled(slot.control, assigned == nil and state.card ~= nil)
			if assigned then
				local face = squareArt(slot.control.button, assigned)
				face.AnchorPoint = Vector2.new(0.5, 0)
				rect(face, 0.5, 0.04, 0.9, 0.52)
				slot.graphic = face
			end
		end
		local card = state.card
		if lastRevision ~= state.revision then
			lastRevision = state.revision
			middle:ClearAllChildren()
			if card then
				local face = squareArt(middle, card)
				face.AnchorPoint = Vector2.new(0.5, 0.5)
				rect(face, 0.5, 0.44, 0.68, 0.84)
				local tier = Art.Image(face, "tier" .. card.tier)
				rect(tier, 0.71, 0.04, 0.25, 0.25)
				local titleLabel = label(middle, "RolledCard", "YOU ROLLED " .. string.upper(card.name), 22, C.yellow)
				rect(titleLabel, 0.03, 0.81, 0.94, 0.19)
				if Players.LocalPlayer:GetAttribute("ReduceArenaEffects") ~= true then
					Style.Pop(face, 0.86)
				end
			end
		end
		if not card then
			note.Text = ("FLOOR %d · CARD ASSIGNED"):format(activeFloor)
			return
		end
		task.spawn(function()
			while stamp == timerThread and root.Visible do
				local left = math.max(0, math.ceil(state.endsAt - workspace:GetServerTimeNow()))
				note.Text = ("ROLL %d/%d · %ds"):format(state.round, #Categories, left)
				if left == 0 then
					break
				end
				task.wait(0.10)
			end
		end)
	end

	local function rootHidden()
		timerThread += 1
	end

	return {
		root = root,
		ShowPreview = showPreview,
		ShowReady = showReady,
		ShowBuild = showBuild,
		Hide = rootHidden,
		SetSkipLabel = function(hasCredit: boolean, enabled: boolean)
			skip.label.Text = if hasCredit
				then "USE SKIP CREDIT"
				elseif enabled then "SKIP FLOOR"
				else "SKIP UNAVAILABLE"
		end,
	}
end

return TowerView
