--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Rarity = require(ReplicatedStorage.Shared.Rarity)
local ArenaAudio = require(script.Parent.ArenaAudio)
local Art = require(script.Parent.Art)
local AuctionView = require(script.Parent.AuctionView)
local RarityCard = require(script.Parent.RarityCard)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

-- Showcase beats are relative to auction end. The handoff is relative to the build deadline.
local TIMING = {
	controls = 0.25,
	stampAt = 0.15,
	stamp = 0.40,
	flightAt = 0.50,
	stagger = 0.12,
	flight = 0.30,
	holdAt = 2.10,
	count = 0.50,
	shineAt = 2.60,
	shine = 0.45,
	sweep = 0.50,
	handoffLead = 0.30,
	fade = 0.20,
	skipShowcase = 1.50,
}

type Summary = AuctionView.SummaryState
type Callbacks = {
	beginAuction: (Summary, number) -> (),
	exitControls: (number, number) -> (),
	showRails: (boolean) -> (),
	getRail: (number, string) -> GuiObject?,
	revealBuild: (number, boolean) -> (),
	getBuildSlot: (boolean, number) -> GuiObject?,
	buildVs: GuiObject,
}
export type View = { PlayAuctionToBuild: (Summary, () -> boolean) -> boolean, Stop: () -> () }

type Flight = {
	host: Frame,
	card: RarityCard.View,
	id: string,
	shine: UIGradient?,
	source: GuiObject?,
	landed: boolean,
}
type Team = {
	id: number,
	title: TextLabel,
	budget: number,
	spent: TextLabel,
	tally: TextLabel,
	flights: { Flight },
}

local PhaseTransition = {}
local C = Style.Colors
local player = Players.LocalPlayer
local rect = Theme.SetRect
local WHITE = Color3.new(1, 1, 1)

local function progress(elapsed: number, duration: number): number
	return math.clamp(elapsed / duration, 0, 1)
end

local function back(alpha: number): number
	return TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

local function box(parent: GuiObject, target: GuiObject?, fallback: Vector2, edge: number): (Vector2, number)
	if target and target.AbsoluteSize.X > 1 and target.AbsoluteSize.Y > 1 then
		local size = target.AbsoluteSize
		return target.AbsolutePosition - parent.AbsolutePosition + size / 2, math.min(size.X, size.Y)
	end
	return fallback, edge
end

local function center(item: GuiObject, at: Vector2, edge: number)
	item.AnchorPoint = Vector2.new(0.5, 0.5)
	rect(item, at.X, at.Y, edge, edge)
end

function PhaseTransition.new(parent: Instance, callbacks: Callbacks): View
	local cleanup: (() -> ())? = nil
	local lastLanding = -math.huge

	local function stop()
		if cleanup then
			cleanup()
			cleanup = nil
		end
	end

	local function play(summary: Summary, isCurrent: () -> boolean): boolean
		stop()
		local buildAt = summary.buildStartsAt
		if type(buildAt) ~= "number" or #summary.players < 2 then
			return false
		end
		local receivedAt = workspace:GetServerTimeNow()
		if receivedAt >= buildAt then
			return false
		end
		local ownIndex = 1
		for i, team in summary.players do
			if team.userId == player.UserId then
				ownIndex = i
				break
			end
		end
		local rivalIndex = BuildRules.OpponentIndex(ownIndex, #summary.players, 1)
		callbacks.beginAuction(summary, summary.players[rivalIndex].userId)
		local shortIntro = buildAt - receivedAt < TIMING.skipShowcase
		local reduced = player:GetAttribute("ReduceArenaEffects") == true
		local startAt = buildAt - Config.AuctionSummarySeconds
		local handoffAt = buildAt - TIMING.handoffLead

		local layer = Theme.MakeFrame(parent, "AuctionToBuild", nil, 0)
		layer.Size = UDim2.fromScale(1, 1)
		layer.ZIndex = 45
		local showcase = if reduced then Instance.new("CanvasGroup") else Instance.new("Frame")
		showcase.Name = "Showcase"
		showcase.BackgroundTransparency = 1
		showcase.Size = UDim2.fromScale(1, 1)
		showcase.ZIndex = 2
		showcase.Parent = layer
		local details = Theme.MakeFrame(showcase, "TeamDetails", nil, 0)
		details.Size = UDim2.fromScale(1, 1)
		details.ZIndex = 3

		local stamp = Style.Text(details, "Complete", 64, C.yellow)
		stamp.Text = "AUCTION COMPLETE!"
		stamp.AnchorPoint = Vector2.new(0.5, 0.5)
		stamp.ZIndex = 2
		local stroke = stamp:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Thickness = 5
		end
		local stampScale = Instance.new("UIScale")
		stampScale.Parent = stamp
		local flash = Theme.MakeFrame(details, "StampFlash", WHITE, 14)
		flash.AnchorPoint = stamp.AnchorPoint
		local flashGradient = Instance.new("UIGradient")
		flashGradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		flashGradient.Parent = flash

		local vs = Art.Image(showcase, "vs")
		vs.ZIndex = 4
		local band = Style.Panel(layer, "BuildSweep", C.navy, C.blue, 0)
		band.AnchorPoint = Vector2.new(0.5, 0.5)
		band.Rotation = -8
		band.ZIndex = 5
		band.Visible = false
		local fill = band:FindFirstChildOfClass("UIGradient")
		if fill then
			fill.Rotation = 0
		end
		local buildTitle = Style.Text(band, "Title", 76, C.white)
		buildTitle.Position = UDim2.fromScale(0.16, 0.08)
		buildTitle.Size = UDim2.fromScale(0.68, 0.84)
		buildTitle.Text = "BUILD YOUR FIGHTER!"

		local teams: { Team } = {}
		local hidden: { GuiObject } = {}
		if not shortIntro then
			for row, index in { rivalIndex, ownIndex } do
				local state = summary.players[index]
				local title = Style.Text(details, "Team", 30, if row == 2 then C.blueLight else C.red)
				title.Text = if row == 2 then "YOUR TEAM" else string.upper(state.name) .. " TEAM"
				local spent = Style.Text(details, "Budget", 20, C.yellow, Style.LabelFont)
				local tally = Style.Text(details, "RarityTally", 19, WHITE, Style.LabelFont)
				tally.RichText = true
				local counts: { [string]: number } = {}
				local flights: { Flight } = {}
				local bestIndex, bestRank = 0, -1
				for order, card in state.cards or {} do
					counts[card.rarity] = (counts[card.rarity] or 0) + 1
					local rank = Rarity.Rank(card.rarity)
					if rank > bestRank then
						bestIndex, bestRank = order, rank
					end
					local host = Theme.MakeFrame(showcase, "FighterFlight", nil, 0)
					host.Visible = false
					local view = RarityCard.new(host, card)
					table.insert(flights, { host = host, card = view, id = card.id, landed = false })
				end
				local highest = flights[bestIndex]
				if highest and not reduced then
					local beam = Theme.MakeFrame(highest.host, "TeamShine", WHITE, 7)
					beam.Size = UDim2.fromScale(1, 1)
					beam.ZIndex = 6
					beam.Visible = false
					local gradient = Instance.new("UIGradient")
					gradient.Rotation = 24
					gradient.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.41, 1),
						NumberSequenceKeypoint.new(0.50, 0.44),
						NumberSequenceKeypoint.new(0.59, 1),
						NumberSequenceKeypoint.new(1, 1),
					})
					gradient.Parent = beam
					highest.shine = gradient
				end
				local items = {}
				for _, rarity in Rarity.Order do
					local count = counts[rarity]
					if count then
						local info = Rarity.Get(rarity)
						table.insert(items, `<font color="#{info.color:ToHex()}">●</font> {count} {info.name}`)
					end
				end
				tally.Text = table.concat(items, "  ·  ")
				table.insert(teams, {
					id = state.userId,
					title = title,
					budget = state.budget,
					spent = spent,
					tally = tally,
					flights = flights,
				})
			end
		end

		local stamped, handedOff, railsHidden, whooshed = false, false, false, false
		local function step()
			if not isCurrent() then
				stop()
				return
			end
			local now = workspace:GetServerTimeNow()
			if now >= buildAt then
				callbacks.revealBuild(1, true)
				stop()
				return
			end
			local t = now - startAt
			local handoff = now - handoffAt
			local v = layer.AbsoluteSize
			if v.X < 1 or v.Y < 1 then
				return
			end
			local short = v.Y < 420
			local tiny = v.Y < 285
			local gap = if short then 6 else 12
			local labelH = if tiny then 13 elseif short then 15 else 24
			local lineH = if tiny then 11 elseif short then 13 else 20
			local rowGap = if tiny then 21 elseif short then 27 else 44
			local top = if tiny then 38 elseif short then 48 else 68
			local edge = math.max(
				56,
				math.floor(
					math.min(155, (v.X - 30 - 4 * gap) / 5, (v.Y - top - rowGap - 10) / 2 - labelH - 2 * lineH - 3)
				)
			)
			local rowHeight = edge + labelH + 2 * lineH + 3
			local startY = top + math.max(0, v.Y - top - 8 - rowGap - 2 * rowHeight) / 2
			local fade = if reduced then progress(handoff, TIMING.fade) else 0
			local flightOut = if reduced then 0 else progress(handoff, TIMING.handoffLead)

			if handoff >= 0 then
				if not handedOff or reduced then
					callbacks.revealBuild(if reduced then fade else 1, reduced)
					handedOff = true
				end
			end
			local noRails = if shortIntro then handoff >= -TIMING.sweep / 2 else reduced or t >= TIMING.holdAt
			if noRails and not railsHidden then
				callbacks.showRails(false)
				railsHidden = true
			end
			local exit = if reduced or shortIntro then 1 else progress(t, TIMING.controls) ^ 2
			callbacks.exitControls(exit, exit * 40)

			showcase.Visible = not shortIntro
			if showcase:IsA("CanvasGroup") then
				showcase.GroupTransparency = fade
			end
			details.Visible = reduced or handoff < 0
			local stampIntro = progress(t - TIMING.stampAt, TIMING.stamp)
			stamp.Visible = reduced or t >= TIMING.stampAt
			stampScale.Scale = if reduced then 1 else 1.6 - 0.6 * back(stampIntro)
			stamp.Rotation = if reduced then 0 else 8 - 12 * back(stampIntro)
			local stampWidth = math.max(1, math.min(730, (v.X - 288) / math.max(1, stampScale.Scale)))
			rect(stamp, v.X / 2, top * 0.47, stampWidth, top * 0.77)
			rect(flash, v.X / 2, top * 0.47, stampWidth * 1.12, top * 0.66)
			flash.Visible = not reduced and t >= TIMING.stampAt and stampIntro < 0.5
			flash.BackgroundTransparency = stampIntro * 2
			if stamp.Visible and not shortIntro and not stamped then
				stamped = true
				ArenaAudio.Play("sold")
			end

			local badgeCenter = Vector2.new(v.X / 2, startY + rowHeight + rowGap / 2)
			local badgePop = back(progress(t - TIMING.holdAt, 0.32))
			local badgeEdge = (rowGap + 2)
				* (if reduced then 1 else math.max(0.15, badgePop) * (1 + 0.045 * math.sin(t * 7)))
			vs.Visible = reduced or t >= TIMING.holdAt
			local endVs, endVsEdge = box(layer, callbacks.buildVs, v * Vector2.new(0.5, 0.53), rowGap)
			center(vs, badgeCenter:Lerp(endVs, flightOut), badgeEdge + (endVsEdge - badgeEdge) * flightOut)

			local cardNumber = 0
			for row, team in teams do
				local own = row == 2
				local y = startY + (row - 1) * (rowHeight + rowGap)
				rect(team.title, 15, y, v.X - 30, labelH)
				local cardsY = y + labelH + 1
				local infoY = cardsY + edge + 1
				rect(team.spent, 15, infoY, v.X - 30, lineH)
				rect(team.tally, 15, infoY + lineH, v.X - 30, lineH)
				team.title.Visible = reduced or t >= TIMING.flightAt
				team.spent.Visible = reduced or t >= TIMING.holdAt
				team.tally.Visible = team.spent.Visible
				local count = if reduced then 1 else progress(t - TIMING.holdAt, TIMING.count)
				local spent = math.round((Config.StartingBudget - team.budget) * count)
				local remainder = math.round(team.budget * count)
				team.spent.Text = `Spent {Theme.FormatMoney(spent)}  ·  {Theme.FormatMoney(remainder)} left`
				for order, entry in team.flights do
					local age = t - TIMING.flightAt - cardNumber * TIMING.stagger
					cardNumber += 1
					local landing = if reduced then 1 else progress(age, TIMING.flight)
					if not reduced and age < 0 then
						continue
					end
					if not entry.host.Visible then
						entry.host.Visible = true
						if not reduced then
							local source = callbacks.getRail(team.id, entry.id)
							entry.source = source
							local art = if source then source:FindFirstChild("Card") else nil
							if art and art:IsA("GuiObject") then
								table.insert(hidden, art)
								art.Visible = false
							end
							entry.card.Play()
						end
					end
					if landing >= 1 and not entry.landed then
						entry.landed = true
						if not reduced and age < TIMING.flight + 0.16 and now - lastLanding >= 0.10 then
							lastLanding = now
							ArenaAudio.Play("assign", 0.38)
						end
					end
					local x = v.X / 2 + (order - (#team.flights + 1) / 2) * (edge + gap)
					local target = Vector2.new(x, cardsY + edge / 2)
					local rail, railEdge =
						box(layer, entry.source, Vector2.new(if own then 50 else v.X - 50, target.Y), 43)
					local arrival = back(landing)
					local destination, destEdge = box(
						layer,
						callbacks.getBuildSlot(own, order),
						Vector2.new(v.X * (if own then 0.14 else 0.86), v.Y / 2),
						32
					)
					local departing = 1 - (1 - flightOut) ^ 2
					local size = railEdge + (edge - railEdge) * arrival
					center(
						entry.host,
						rail:Lerp(target, arrival):Lerp(destination, departing),
						size + (destEdge - size) * departing
					)
					local shine = entry.shine
					local shineFrame = if shine then shine.Parent else nil
					if shine and shineFrame and shineFrame:IsA("Frame") then
						local shinePosition = (t - TIMING.shineAt) / TIMING.shine
						shineFrame.Visible = shinePosition >= 0 and shinePosition < 1 and handoff < 0
						if shineFrame.Visible then
							shine.Offset = Vector2.new(-1 + shinePosition * 2, 0)
						end
					end
				end
			end
			local sweep = (handoff + TIMING.sweep / 2) / TIMING.sweep
			band.Visible = not reduced and sweep >= 0 and sweep < 1
			if band.Visible then
				if not whooshed then
					whooshed = true
					ArenaAudio.Play("whoosh")
				end
				local motion = TweenService:GetValue(sweep, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
				rect(band, (-0.75 + 2.5 * motion) * v.X, v.Y / 2, v.X * 1.34, v.Y * 0.25)
			end
		end

		local connection = RunService.RenderStepped:Connect(step)
		cleanup = function()
			connection:Disconnect()
			for _, team in teams do
				for _, entry in team.flights do
					entry.card.Stop()
				end
			end
			for _, art in hidden do
				if art.Parent then
					art.Visible = true
				end
			end
			layer:Destroy()
		end
		step()
		return true
	end

	return { PlayAuctionToBuild = play, Stop = stop }
end

return PhaseTransition
