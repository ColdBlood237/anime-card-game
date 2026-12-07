--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Categories = require(ReplicatedStorage.Shared.Categories)
local CardView = require(script.Parent.CardView)
local Theme = require(script.Parent.Theme)

local COLORS = Theme.Colors
local BattleView = {}

type Fighter = { userId: number, name: string, cards: { [string]: CardView.CardInfo } }
type Entry = { card: CardView.CardInfo, value: number }
type Clash = { categoryId: string, entries: { Entry }, winner: number? }
type Result = { totals: { number }, winner: number? }
type Actor = { body: Frame, badges: { [string]: UIStroke } }

local PARTS = {
	{ id = "iq", x = 0.30, y = 0.02, w = 0.40, h = 0.33, color = COLORS.lemon },
	{ id = "durability", x = 0.29, y = 0.37, w = 0.42, h = 0.34, color = COLORS.sky },
	{ id = "strength", x = 0.08, y = 0.40, w = 0.19, h = 0.29, color = COLORS.peach },
	{ id = "ability", x = 0.73, y = 0.40, w = 0.19, h = 0.29, color = COLORS.lavender },
	{ id = "speed", x = 0.15, y = 0.75, w = 0.70, h = 0.22, color = COLORS.mint },
}

local MOVES: { [string]: { reach: number, rise: number, tilt: number } } = {
	strength = { reach = 0.17, rise = 0.02, tilt = 14 },
	speed = { reach = 0.19, rise = 0.08, tilt = 23 },
	durability = { reach = 0.12, rise = 0, tilt = 0 },
	ability = { reach = 0.15, rise = 0.12, tilt = 18 },
	iq = { reach = 0.14, rise = 0.045, tilt = -12 },
}

local function rect(item: GuiObject, x: number, y: number, width: number, height: number)
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(width, height)
end

local function label(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	width: number,
	height: number,
	maxSize: number
): TextLabel
	local item = Theme.MakeLabel(parent, name, Theme.DisplayFont, COLORS.ink, maxSize)
	rect(item, x, y, width, height)
	return item
end

local function makeActor(stage: Frame, fighter: Fighter, side: number): Actor
	local x = if side == 1 then 0.08 else 0.60
	local body = Theme.MakeFrame(stage, "Fighter" .. side, nil, 0)
	rect(body, x, 0.12, 0.32, 0.74)

	local badges = {}
	for _, part in PARTS do
		local tile = Theme.MakeFrame(body, part.id, part.color, 8)
		rect(tile, part.x, part.y, part.w, part.h)
		badges[part.id] = Theme.AddStroke(tile, 2)
		local art = CardView.CreatePortrait(fighter.cards[part.id])
		rect(art, 0.07, 0.08, 0.86, 0.84)
		art.Parent = tile
	end
	return { body = body, badges = badges }
end

function BattleView.new(parent: Instance)
	local root = Theme.MakeFrame(parent, "Battle", COLORS.cream, 20)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromScale(0.94, 0.86)
	root.Visible = false
	Theme.AddStroke(root, 3)

	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(900, 600)
	limit.Parent = root

	local title = label(root, "Title", 0.04, 0.02, 0.92, 0.11, 42)
	local scoreboard = label(root, "Score", 0.04, 0.14, 0.92, 0.08, 25)

	local stage = Theme.MakeFrame(root, "Arena", COLORS.sky, 14)
	rect(stage, 0.04, 0.24, 0.92, 0.48)
	Theme.AddGradient(stage, COLORS.sky, COLORS.lavender)
	Theme.AddStroke(stage, 2)
	local actorsLayer = Theme.MakeFrame(stage, "Fighters", nil, 0)
	rect(actorsLayer, 0, 0, 1, 1)

	local breakdown = Theme.MakeFrame(stage, "Breakdown", nil, 0)
	rect(breakdown, 0.025, 0.035, 0.95, 0.93)
	breakdown.Visible = false

	local burst = label(stage, "Impact", 0.38, 0.31, 0.24, 0.32, 52)
	burst.ZIndex = 5
	burst.TextColor3 = COLORS.berry

	local leftName = label(root, "LeftName", 0.04, 0.73, 0.43, 0.08, 24)
	local rightName = label(root, "RightName", 0.53, 0.73, 0.43, 0.08, 24)
	local leftStat = label(root, "LeftStat", 0.04, 0.81, 0.43, 0.08, 21)
	local rightStat = label(root, "RightStat", 0.53, 0.81, 0.43, 0.08, 21)
	local status = label(root, "Status", 0.04, 0.90, 0.92, 0.08, 22)

	local fighters: { Fighter } = {}
	local actors: { Actor } = {}
	local statLabels = { leftStat, rightStat }
	local revealed: { Clash } = {}
	local runningTotals = { 0, 0 }

	local function showAverages(totals: { number }, count: number)
		scoreboard.Text = ("AVG   %.1f  —  %.1f"):format(totals[1] / count, totals[2] / count)
	end

	local function clearStats()
		for _, stat in statLabels do
			stat.Text = ""
			stat.TextColor3 = COLORS.ink
		end
	end

	local function showIntro(lineup: { Fighter })
		actorsLayer:ClearAllChildren()
		actorsLayer.Visible = true
		breakdown:ClearAllChildren()
		breakdown.Visible = false
		burst.Visible = true
		revealed = {}
		runningTotals = { 0, 0 }
		fighters = lineup
		actors = { makeActor(actorsLayer, fighters[1], 1), makeActor(actorsLayer, fighters[2], 2) }
		title.Text = "Fighter Showdown"
		scoreboard.Text = "0  —  0"
		burst.Text = "VS"
		leftName.Text = fighters[1].name
		rightName.Text = fighters[2].name
		status.Text = "Five attributes. Five clashes."
		clearStats()
	end

	local function showClash(index: number, clash: Clash, isCurrent: () -> boolean)
		local category = Categories[index]
		local move = MOVES[clash.categoryId]
		revealed[index] = clash
		for side, entry in clash.entries do
			runningTotals[side] += entry.value
		end
		title.Text = `{category.name}  ·  {index}/{#Categories}`
		for side, actor in actors do
			for id, badge in actor.badges do
				badge.Color = if id == clash.categoryId then COLORS.white else COLORS.outline
				badge.Thickness = if id == clash.categoryId then 4 else 2
			end
			local direction = if side == 1 then 1 else -1
			local home = UDim2.fromScale(if side == 1 then 0.08 else 0.60, 0.12)
			actor.body.Position = home
			actor.body.Rotation = 0
			TweenService:Create(actor.body, TweenInfo.new(0.32, Enum.EasingStyle.Quad), {
				Position = home + UDim2.fromScale(move.reach * direction, -move.rise),
				Rotation = move.tilt * direction,
			}):Play()
		end
		burst.Text = ""
		status.Text = ""
		clearStats()

		task.delay(0.32, function()
			if not isCurrent() then
				return
			end
			burst.Text = "CLASH!"
			showAverages(runningTotals, index)
			local winner = clash.winner
			status.Text = if winner then `{fighters[winner].name} takes {category.name}!` else "Clash tied!"
			for side, actor in actors do
				local direction = if side == 1 then 1 else -1
				local lost = winner ~= nil and winner ~= side
				local entry = clash.entries[side]
				statLabels[side].Text = `{entry.card.name}  ·  {entry.value}`
				statLabels[side].TextColor3 = if lost then COLORS.berry else COLORS.green
				TweenService:Create(actor.body, TweenInfo.new(0.45, Enum.EasingStyle.Back), {
					Position = UDim2.fromScale(if side == 1 then 0.08 else 0.60, if lost then 0.19 else 0.12),
					Rotation = if lost then -14 * direction else 0,
				}):Play()
			end
		end)
	end

	local function showResult(result: Result, userId: number)
		local winner = result.winner
		title.Text = if not winner then "Draw!" elseif fighters[winner].userId == userId then "You win!" else "You lost!"
		showAverages(result.totals, #Categories)
		clearStats()
		actorsLayer.Visible = false
		burst.Visible = false
		breakdown.Visible = true
		status.Text = if winner
			then `{fighters[winner].name} has the higher average!`
			else "Both fighters have the same average"
		for index, clash in revealed do
			local category = Categories[index]
			local row = Theme.MakeFrame(breakdown, category.name, COLORS.cream, 6)
			rect(row, 0, (index - 1) / #Categories, 1, 0.18)
			local caption = label(row, "Attribute", 0.39, 0.05, 0.22, 0.90, 16)
			caption.Text = category.name
			for side, entry in clash.entries do
				local x = if side == 1 then 0.02 else 0.63
				local art = CardView.CreatePortrait(entry.card)
				rect(art, x, 0.06, 0.065, 0.88)
				local aspect = Instance.new("UIAspectRatioConstraint")
				aspect.AspectRatio = 1
				aspect.Parent = art
				art.Parent = row
				local value = label(row, "Card", x + 0.07, 0.05, 0.28, 0.90, 17)
				value.Text = `{entry.card.name}  ·  {entry.value}`
				value.TextColor3 = if clash.winner == side then COLORS.green else COLORS.ink
			end
		end
	end

	return { root = root, ShowIntro = showIntro, ShowClash = showClash, ShowResult = showResult }
end

return BattleView
