--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BotAvatar = require(ReplicatedStorage.Shared.BotAvatar)
local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local Categories = require(ReplicatedStorage.Shared.Categories)
local FreeRetries = require(ReplicatedStorage.Shared.FreeRetries)
local VersusBadge = require(script.Parent.VersusBadge)
local Tools = require(ReplicatedStorage.Shared.MatchTools)
local Art = require(script.Parent.Art)
local ArenaAudio = require(script.Parent.ArenaAudio)
local BuildMotion = require(script.Parent.BuildMotion)
local CardView = require(script.Parent.CardView)
local PopupKit = require(script.Parent.PopupKit)
local RarityCard = require(script.Parent.RarityCard)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

type Card = RarityCard.Card
type Kind = Tools.PaidBuildKind
type Stats = { [string]: number }
type Side = { userId: number, name: string, card: Card?, slots: { [string]: Card }, ready: boolean }
export type State = {
	phase: string,
	mode: string,
	sides: { Side },
	round: number,
	rollEndsAt: number,
	endsAt: number,
	rollPool: { Card }?,
	revealedStats: { [string]: Stats }?,
	used: { [Kind]: boolean }?,
	tutorial: { waitFor: string, bestSlot: string? }?,
}
type Row = {
	key: string,
	button: TextButton,
	icon: ImageLabel,
	title: TextLabel,
	note: TextLabel,
	value: TextLabel,
	slot: Frame,
	plus: TextLabel,
	flash: Frame,
	portrait: Frame?,
	card: Card?,
}
type Column = {
	own: boolean,
	user: number?,
	rows: { Row },
	headAnchor: Frame,
	head: ImageLabel,
	cardGroup: CanvasGroup,
	mount: Frame,
	art: RarityCard.View?,
	artId: string?,
	scale: UIScale,
	flash: Frame,
	streak: Frame,
	stats: TextLabel,
}

local PlacementView = {}
local C = Style.Colors
local frame, rect = Theme.MakeFrame, Theme.SetRect
local player = Players.LocalPlayer
local VS_REFERENCE = VersusBadge.Reference
local VS_SLANT = VersusBadge.Slant
local CARD_GROUP_REACH = RarityCard.MaxFrameReach + 0.02
local HEAD_RISE = 0.07
local HEAD_DRIFT = 0.04
local HEAD_RISE_PERIOD = 4
local HEAD_DRIFT_PERIOD = 6.5
local attributes = require(ReplicatedStorage.Shared.ShowdownCategories)

local function label(parent: Instance, name: string, value: string, size: number, color: Color3?): TextLabel
	local item = Style.Text(parent, name, size, color)
	item.Text = value
	return item
end

local function makeColumn(parent: Frame, own: boolean, onPlace: (string) -> ()): Column
	local headAnchor = frame(parent, if own then "YourAvatarAnchor" else "RivalAvatarAnchor", nil, 0)
	headAnchor.Visible = false
	headAnchor.ZIndex = 4
	local head = Instance.new("ImageLabel")
	head.Name = if own then "YourAvatar" else "RivalAvatar"
	head.BackgroundTransparency = 1
	head.ScaleType = Enum.ScaleType.Fit
	head.Size = UDim2.fromScale(1, 1)
	head.Parent = headAnchor
	-- CanvasGroup always clips, so reserve room around the card for its animated border.
	local cardGroup = Instance.new("CanvasGroup")
	cardGroup.Name = "CurrentFighterEffects"
	cardGroup.BackgroundTransparency = 1
	cardGroup.AnchorPoint = Vector2.new(0.5, 0.5)
	cardGroup.ZIndex = 3
	cardGroup.Parent = parent
	local scale = Instance.new("UIScale")
	scale.Parent = cardGroup
	local mount = frame(cardGroup, "CurrentFighter", C.navy, 9)
	mount.AnchorPoint = Vector2.new(0.5, 0.5)
	mount.Position = UDim2.fromScale(0.5, 0.5)
	mount.Size = UDim2.fromScale(1 / CARD_GROUP_REACH, 1 / CARD_GROUP_REACH)
	local flash = frame(mount, "LandingFlash", C.white, 8)
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundTransparency = 1
	flash.ZIndex = 10
	local streak = frame(mount, "RollStreak", C.white, 0)
	streak.Size = UDim2.fromScale(0.43, 1)
	streak.BackgroundTransparency = 1
	streak.ZIndex = 9
	local trail = Instance.new("UIGradient")
	trail.Transparency = NumberSequence.new(1, 0)
	trail.Parent = streak
	local stats = label(parent, "FighterStats", "", 15, C.yellow)
	local rows: { Row } = {}
	for _, attribute in attributes do
		local button = Instance.new("TextButton")
		button.Name = attribute.id
		button.Text = ""
		button.BackgroundTransparency = 1
		button.AutoButtonColor = false
		button.Parent = parent
		local glow = frame(button, "AssignedFlash", C.yellow, 4)
		glow.Size = UDim2.fromScale(1, 1)
		glow.BackgroundTransparency = 1
		local icon = Art.Image(button, attribute.id)
		local title = label(button, "Attribute", if attribute.id == "ability" then "Abilities" else attribute.name, 30)
		title.TextXAlignment = if own then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		local note = label(button, "Assignment", "", 16, C.white)
		note.TextXAlignment = title.TextXAlignment
		note.TextTruncate = Enum.TextTruncate.AtEnd
		local value = label(button, "BaseStat", "", 14, C.yellow)
		local slot = frame(button, "Slot", Color3.fromHex("8C92A1"), 5)
		slot.BackgroundTransparency = 0.18
		local border = Theme.AddStroke(slot, 2, C.white, 0.18)
		border.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		local plus = label(slot, "Open", "+", 42)
		plus.Position = UDim2.fromScale(0.18, 0.18)
		plus.Size = UDim2.fromScale(0.64, 0.64)
		button.Activated:Connect(function()
			onPlace(attribute.id)
		end)
		table.insert(rows, {
			key = attribute.id,
			button = button,
			icon = icon,
			title = title,
			note = note,
			value = value,
			slot = slot,
			plus = plus,
			flash = glow,
		})
	end
	return {
		own = own,
		rows = rows,
		headAnchor = headAnchor,
		head = head,
		cardGroup = cardGroup,
		mount = mount,
		scale = scale,
		flash = flash,
		streak = streak,
		stats = stats,
	}
end

local function setCard(column: Column, card: Card?, rolling: boolean)
	if not card then
		if column.art then
			column.art.Destroy()
			column.art = nil
		end
		column.artId = nil
		return
	end
	if column.artId == card.id and column.art then
		return
	end
	if column.art then
		column.art.SetCard(card)
	else
		column.art = RarityCard.new(column.mount, card)
	end
	column.artId = card.id
	if rolling then
		column.art.Stop()
	else
		column.art.Play()
	end
end

local function statsLine(stats: Stats?): string
	if not stats then
		return ""
	end
	local values = {}
	for _, stat in Categories do
		table.insert(values, stat.short .. " " .. tostring(stats[stat.id]))
	end
	return table.concat(values, "   ")
end

function PlacementView.new(parent: GuiObject, onPlace: (string, string) -> (), onBuy: (Kind, number?) -> ())
	local root = frame(parent, "Build", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	local caption = label(root, "Mode", "", 19, C.white)
	local title = label(root, "Heading", "BUILD YOUR FIGHTER!", 61, C.white)
	local timer = label(root, "Countdown", "", 72)
	local timerStroke = timer:FindFirstChildOfClass("UIStroke") :: UIStroke
	timerStroke.Thickness = 4
	local status = label(root, "Status", "", 34, C.white)
	local vs, slash, vsScale = VersusBadge.create(root)
	local dim = frame(root, "PurchaseShade", C.navy, 0)
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundTransparency = 0.33
	dim.Active = true
	dim.Visible = false
	dim.ZIndex = 30
	local flights = frame(root, "Assignments", nil, 0)
	flights.Size = UDim2.fromScale(1, 1)
	flights.ZIndex = 20

	local state: State? = nil
	local you: Side? = nil
	local rival: Side? = nil
	local pending: Kind? = nil
	local rollPool: { Card } = {}
	local motion: RBXScriptConnection? = nil
	local headFloatStartedAt: number? = nil
	local rollIndexAt = 0
	local lastTick = -1
	local laidOutRound = 0
	local requestedSlot = false
	local exitingAt: number? = nil
	local rollRandom = Random.new()
	local function canChoose(current: State): boolean
		return current.phase == "Placement" and workspace:GetServerTimeNow() < current.endsAt
	end

	local own = makeColumn(root, true, function(key)
		if
			state
			and you
			and you.card
			and not you.ready
			and not you.slots[key]
			and not requestedSlot
			and canChoose(state)
			and not pending
		then
			requestedSlot = true
			onPlace(you.card.id, key)
		end
	end)
	local other = makeColumn(root, false, function() end)
	local columns = { own, other }

	-- A saved free retry of this action (from an earlier purchase that couldn't apply).
	local function hasFreeRetry(kind: Kind): boolean
		return FreeRetries.Count(player, kind) > 0
	end

	local function unavailable(kind: Kind): string?
		local current = state
		if current and current.used and current.used[kind] then
			return "Used this match"
		end
		local product = if kind == "shuffle" then Tools.ShuffleProductId else Tools.RevealAllProductId
		if product <= 0 or game.GameId ~= Tools.UniverseId or RunService:IsStudio() then
			return "Robux purchases are unavailable here."
		end
		if pending or player:GetAttribute("PaidMatchPurchasePending") then
			return "A purchase is pending."
		end
		if kind == "shuffle" and rival then
			local filled = 0
			for _ in rival.slots do
				filled += 1
			end
			if filled < 2 then
				return "Nothing to shuffle yet"
			end
		end
		return if current and canChoose(current) then nil else "Wait for the reveal."
	end

	local buttons = {}
	local function addPurchase(kind: Kind, name: string, hint: string, colors: { Color3 }, price: number, ink: Color3)
		local button = PopupKit.chunky(root, kind, name, colors, 26, {
			scale = 1.06,
			tilt = -6,
			seconds = 0.10,
			pressSeconds = 0.10,
			preferredInput = true,
		}, function()
			if not unavailable(kind) then
				pending = kind
				dim.Visible = true
				onBuy(kind, if rival then rival.userId else nil)
			end
		end)
		button.outline.Color = ink
		button.outline.Thickness = 3
		local badge = label(button.visual, "Price", "", 11, C.white)
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, -3, 0, 1)
		badge.Size = UDim2.fromOffset(53, 12)
		badge.ZIndex = 5
		button.label.Position = UDim2.fromScale(0.5, 0.62)
		button.label.Size = UDim2.new(1, -8, 0.69, 0)
		local tip = label(button.hitbox, "Tooltip", hint, 15, C.navy)
		tip.BackgroundColor3 = C.white
		tip.BackgroundTransparency = 0
		local stroke = tip:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Enabled = false
		end
		Theme.AddCorner(tip, 6)
		tip.Size = UDim2.new(1, 22, 0, 29)
		tip.Position = UDim2.fromOffset(-11, -34)
		tip.ZIndex = 8
		tip.Visible = false
		local function showTip()
			tip.Text = unavailable(kind) or hint
			tip.Visible = true
		end
		button.hitbox.MouseEnter:Connect(showTip)
		button.hitbox.SelectionGained:Connect(showTip)
		button.hitbox.MouseLeave:Connect(function()
			tip.Visible = false
		end)
		button.hitbox.SelectionLost:Connect(function()
			tip.Visible = false
		end)
		button.hitbox.Activated:Connect(function()
			if unavailable(kind) and not pending then
				showTip()
				task.delay(1.7, function()
					tip.Visible = false
				end)
			end
		end)
		table.insert(buttons, {
			kind = kind,
			button = button,
			tip = tip,
			hint = hint,
			badge = badge,
			price = price,
			enabled = nil :: boolean?,
		})
	end
	addPurchase(
		"revealAll",
		"◉  REVEAL ALL",
		"See everyone's stats!",
		{ Color3.fromHex("9C8CFF"), Color3.fromHex("6F5BE0") },
		Tools.RevealAllPrice,
		Color3.fromHex("332165")
	)
	addPurchase(
		"shuffle",
		"⇄  SHUFFLE",
		"Scramble your rival's build!",
		{ Color3.fromHex("5CC8FF"), Color3.fromHex("2F8FE0") },
		Tools.ShufflePrice,
		C.navy
	)

	local function layout()
		local w, h = root.AbsoluteSize.X, root.AbsoluteSize.Y
		if w < 1 or h < 1 then
			return
		end
		local compact = h < 440
		local footerHeight = if compact then 44 else 59
		local footerY = h - footerHeight - (if compact then 6 else 13)
		local statusY = footerY - (if compact then 38 else 36)
		local centerY = h * 0.52
		local cardEdge = math.min(w * (if compact then 0.195 else 0.18), h * 0.43, 255)
		local cardCenterY = centerY
		local cardGap = cardEdge * 0.39
		local statsY = centerY + cardEdge / 2 + 3
		if compact then
			-- Fit the entire rarity frame above the message, including revealed stats.
			local hasStats = own.stats.Text ~= "" or other.stats.Text ~= ""
			local bottom = statusY - (if hasStats then 36 else 14)
			local top = math.min(centerY - cardEdge / 2, 88)
			local frameEdge = math.clamp(bottom - top, 1, math.max(1, cardEdge * CARD_GROUP_REACH))
			cardEdge = frameEdge / CARD_GROUP_REACH
			cardCenterY = bottom - frameEdge / 2
			statsY = bottom + 3
		end
		local titleY, titleH = if compact then 12 else 23, if compact then 27 else 55
		local timerSideRoom = (cardEdge + cardGap) / 2 - w * 0.14 * (0.5 + 0.12) - 4
		-- Bound the full motion between the title, the pulsing countdown and the card's reveal pop.
		local headBottom = cardCenterY - cardEdge * 0.56 - 4
		local headEdge = math.max(
			1,
			math.min(
				math.clamp(h * 0.103, 26, 72),
				timerSideRoom / (0.5 + HEAD_DRIFT),
				(headBottom - titleY - titleH - 2) / (1 + 2 * HEAD_RISE)
			)
		)
		local rowH = math.clamp(math.floor(h * 0.195), 44, 94)
		local rowsH = rowH * #attributes
		local rowTop = math.clamp(centerY - rowsH / 2, 0, math.max(0, h - rowsH - 4))
		local slotEdge = math.floor(math.min(rowH * 0.75, (rowH - 3) / CardView.SlotEffectReach))
		local iconEdge = math.clamp(math.floor(slotEdge * 0.52), 17, 33)
		local railWidth = math.floor(w * 0.252)
		local headY = headBottom - headEdge * (1 + HEAD_RISE)
		local railInset = 5
		local halfButtonGap = 5
		local purchaseWidth = math.min(w * 0.24, 215)
		if compact then
			-- Keep both button outlines clear of the outermost rarity effects.
			local sideGap = 18
			local available = w / 2 - halfButtonGap - (railInset + railWidth + sideGap)
			purchaseWidth = math.clamp(available, 1, math.max(1, purchaseWidth))
		end

		rect(caption, w * 0.31, 2, w * 0.38, if compact then 12 else 22)
		rect(title, w * 0.21, titleY, w * 0.58, titleH)
		rect(timer, w * 0.43, if compact then 37 else 73, w * 0.14, if compact then 35 else 65)
		local badgeWidth = cardEdge * (if compact then 0.45 else 0.51)
		local badgeScale = badgeWidth / VS_REFERENCE.X
		vsScale.Scale = badgeScale
		rect(vs, w / 2, cardCenterY, badgeWidth, VS_REFERENCE.Y * badgeScale)
		local slashWidth = cardEdge * 0.112
		local angle = math.rad(VS_SLANT)
		local slashLength = (cardEdge * 1.09 - slashWidth * math.sin(angle)) / math.cos(angle)
		rect(slash, w / 2, cardCenterY, slashWidth, slashLength)
		rect(status, w * 0.255, statusY, w * 0.49, if compact then 20 else 32)
		for index, action in buttons do
			local x = w / 2 + (if index == 1 then -purchaseWidth - halfButtonGap else halfButtonGap)
			rect(action.button.hitbox, x, footerY, purchaseWidth, footerHeight)
		end
		for _, column in columns do
			local sign = if column.own then -1 else 1
			local center = w / 2 + sign * (cardEdge + cardGap) / 2
			rect(column.headAnchor, center - headEdge / 2, headY, headEdge, headEdge)
			local exit = exitingAt
			local slide = if exit and not PopupKit.reduced()
				then math.clamp((os.clock() - exit - 0.28) / 0.45, 0, 1)
				else 0
			local effectsEdge = cardEdge * CARD_GROUP_REACH
			rect(column.cardGroup, center + sign * slide * w * 0.32, cardCenterY, effectsEdge, effectsEdge)
			column.cardGroup.GroupTransparency = slide
			rect(column.stats, center - cardEdge * 0.59, statsY, cardEdge * 1.18, 19)
			for index, row in column.rows do
				local x = if column.own then railInset else w - railWidth - railInset
				rect(row.button, x, rowTop + (index - 1) * rowH, railWidth, rowH)
				local padding = CardView.SlotEffectPadding(slotEdge)
				local tileX = if column.own then railWidth - slotEdge - padding else padding
				rect(row.slot, tileX, (rowH - slotEdge) / 2, slotEdge, slotEdge)
				local iconX = if column.own then tileX - padding - iconEdge - 2 else tileX + slotEdge + padding + 2
				rect(row.icon, iconX, rowH * 0.46 - iconEdge / 2, iconEdge, iconEdge)
				local textX = if column.own then 4 else iconX + iconEdge + 3
				local textW = if column.own then iconX - 7 else railWidth - textX - 4
				rect(row.title, textX, rowH * 0.16, textW, rowH * 0.39)
				rect(row.note, textX, rowH * 0.54, textW, rowH * 0.25)
				rect(row.value, tileX, (rowH + slotEdge) / 2 - 15, slotEdge, 13)
				row.value.ZIndex = 6
			end
		end
	end

	local function updateRows(column: Column, side: Side?, snapshot: State?, animate: boolean)
		local previousUser = column.user
		local userId = if side then side.userId else nil
		column.user = userId
		column.headAnchor.Visible = side ~= nil
		BotAvatar.SetHeadshot(column.head, userId, "focused")
		local stats = if snapshot then snapshot.revealedStats else nil
		column.stats.Text = statsLine(if stats and side and side.card then stats[side.card.id] else nil)
		for order, row in column.rows do
			local before, assigned = row.card, if side then side.slots[row.key] else nil
			local open = snapshot ~= nil
				and side ~= nil
				and column.own
				and not side.ready
				and not assigned
				and canChoose(snapshot)
			if
				open
				and snapshot
				and snapshot.tutorial
				and snapshot.tutorial.waitFor == "place:best"
				and row.key ~= snapshot.tutorial.bestSlot
			then
				open = false
			end
			row.button.Interactable = open
			row.button.Selectable = open
			row.plus.Visible = assigned == nil
			row.plus.Text = if open then "+" else "?"
			row.plus.TextColor3 = if open then C.white else C.grey
			local outline = row.slot:FindFirstChildOfClass("UIStroke")
			if outline then
				local highlighted = snapshot ~= nil
					and snapshot.tutorial ~= nil
					and snapshot.tutorial.waitFor == "place:best"
					and row.key == snapshot.tutorial.bestSlot
				outline.Color = if highlighted then C.yellow else C.white
				outline.Thickness = if highlighted then 4 else 2
			end
			row.note.Text = if assigned then assigned.name elseif open then "Please Select…" else ""
			row.note.TextColor3 = if assigned then C.white else Color3.fromHex("B7BACC")
			local base = if stats and assigned then stats[assigned.id] else nil
			row.value.Text = if base then tostring(base[row.key]) else ""
			if (if assigned then assigned.id else nil) == (if before then before.id else nil) then
				continue
			end
			row.card = assigned
			if row.portrait then
				row.portrait:Destroy()
				row.portrait = nil
			end
			if not assigned then
				continue
			end
			local portrait = CardView.CreatePortrait(assigned, C.white)
			portrait.Size = UDim2.fromScale(1, 1)
			portrait.Parent = row.slot
			row.portrait = portrait
			if not animate or previousUser ~= userId then
				continue
			end
			if before then
				local out = CardView.CreatePortrait(before, C.white)
				out.Size = UDim2.fromScale(1, 1)
				out.ZIndex = 4
				out.Parent = row.slot
				portrait.Size = UDim2.fromScale(0, 1)
				portrait.Position = UDim2.fromScale(0.5, 0)
				local delay = (order - 1) * 0.035
				PopupKit.tween(out, 0.13, { Size = UDim2.fromScale(0, 1), Position = UDim2.fromScale(0.5, 0) })
				task.delay(0.13 + delay, function()
					if portrait.Parent then
						PopupKit.tween(
							portrait,
							0.20,
							{ Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0, 0) }
						)
					end
					out:Destroy()
				end)
			else
				if not column.own then
					ArenaAudio.Play("assign", 0.5)
				end
				portrait.Visible = false
				BuildMotion.Fly(flights, assigned, column.mount, row.slot, function()
					if portrait.Parent then
						portrait.Visible = true
						row.flash.BackgroundTransparency = 0.61
						PopupKit.tween(row.flash, 0.4, { BackgroundTransparency = 1 })
					end
				end)
			end
		end
	end

	local function updateButtons()
		for _, action in buttons do
			local reason = unavailable(action.kind)
			local enabled = reason == nil
			if action.enabled ~= enabled then
				action.enabled = enabled
				action.button.SetEnabled(enabled)
				action.button.hitbox.Interactable = true
				action.button.hitbox.Selectable = true
			end
			action.badge.Text = if state
					and state.used
					and state.used[action.kind]
				then "USED"
				elseif hasFreeRetry(action.kind) then "FREE"
				else "R$" .. action.price
			if action.tip.Visible then
				action.tip.Text = reason or action.hint
			end
		end
	end

	local function resetHeadFloat()
		if not headFloatStartedAt then
			return
		end
		headFloatStartedAt = nil
		for _, column in columns do
			column.head.Position = UDim2.fromScale(0, 0)
		end
	end

	local function stopMotion()
		if motion then
			motion:Disconnect()
			motion = nil
		end
		resetHeadFloat()
		flights:ClearAllChildren()
		for _, column in columns do
			if column.art then
				column.art.Stop()
			end
		end
	end

	local function prepare(mode: string?)
		stopMotion()
		state, you, rival, pending = nil, nil, nil, nil
		table.clear(rollPool)
		lastTick, laidOutRound = -1, 0
		exitingAt = nil
		caption.Text = if mode then string.upper(mode) .. " MODE" else ""
		timer.Text, status.Text = "", ""
		dim.Visible = false
		for _, column in columns do
			setCard(column, nil, false)
			column.mount.Visible = false
			column.flash.BackgroundTransparency, column.streak.BackgroundTransparency = 1, 1
			column.scale.Scale = 1
			updateRows(column, nil, nil, false)
		end
		for _, action in buttons do
			action.button.hitbox.Visible = false
			action.tip.Visible = false
		end
		layout()
	end

	local function update()
		local current = state
		if not current then
			return
		end
		local reduced = PopupKit.reduced()
		if reduced or current.phase == "PlacementDone" then
			resetHeadFloat()
		else
			local now = os.clock()
			local start = headFloatStartedAt or now
			headFloatStartedAt = start
			local elapsed = now - start
			local rise = math.sin(elapsed * math.pi * 2 / HEAD_RISE_PERIOD) * HEAD_RISE
			local drift = math.sin(elapsed * math.pi * 2 / HEAD_DRIFT_PERIOD) * HEAD_DRIFT
			for _, column in columns do
				local direction = if column.own then 1 else -1
				column.head.Position = UDim2.fromScale(direction * drift, -direction * rise)
			end
		end
		local rightNow = workspace:GetServerTimeNow()
		if current.phase == "PlacementRolling" then
			for _, column in columns do
				column.mount.Visible = not reduced
			end
			local timeLeft = current.rollEndsAt - rightNow
			if not reduced and #rollPool > 0 and rightNow >= rollIndexAt and timeLeft > 0 then
				rollIndexAt = rightNow + BuildMotion.SpinInterval(timeLeft)
				for _, column in columns do
					local index = rollRandom:NextInteger(1, #rollPool)
					local card = rollPool[index]
					setCard(column, card, true)
					local art = column.art
					if art then
						BuildMotion.SpinStep(art, column.streak)
					end
				end
			end
		elseif current.phase == "Placement" then
			if current.tutorial and current.tutorial.waitFor ~= "" then
				timer.Text = "PAUSED"
				return
			end
			local seconds = math.max(0, math.ceil(current.endsAt - rightNow))
			if seconds ~= lastTick then
				lastTick = seconds
				timer.Text = tostring(seconds)
				timer.TextColor3 = if seconds <= 5 then Color3.fromHex("FF583A") else C.white
				timerStroke.Color = if seconds <= 5 then C.white else Color3.fromHex("D92940")
				if not reduced then
					Style.Pop(timer, 1.12)
				end
				updateButtons()
			end
		end
		if exitingAt and not reduced then
			layout()
		end
	end

	local function show(nextState: State)
		state = nextState
		if nextState.rollPool then
			rollPool = nextState.rollPool
		end
		local myIndex = 1
		for index, side in nextState.sides do
			if side.userId == player.UserId then
				myIndex = index
				break
			end
		end
		local selected = nextState.sides[myIndex]
		local opponent = nextState.sides[BuildRules.OpponentIndex(myIndex, #nextState.sides, nextState.round)]
		you, rival = selected, opponent
		requestedSlot = false
		caption.Text = string.upper(nextState.mode) .. " MODE"
		local rolling = nextState.phase == "PlacementRolling"
		local firstReveal = not rolling and laidOutRound ~= nextState.round
		local reduced = PopupKit.reduced()
		if not rolling then
			laidOutRound = nextState.round
		end
		if rolling then
			rollIndexAt = 0
			lastTick, timer.Text = -1, ""
		elseif nextState.phase ~= "Placement" then
			timer.Text = ""
		end
		local done = nextState.phase == "PlacementDone"
		status.Text = if rolling
			then "ROLLING…"
			elseif done then "FIGHTERS READY!"
			elseif selected.ready then "WAITING FOR OPPONENT…"
			elseif selected.card then "YOU GOT " .. string.upper(selected.card.name)
			else ""
		if done and not exitingAt then
			exitingAt = os.clock()
		end
		for index, side in { selected, opponent } do
			local column = columns[index]
			column.mount.Visible = if done and reduced then false else not (rolling and reduced)
			if not rolling or reduced then
				setCard(column, side.card, false)
				if column.art then
					column.art.root.Position = UDim2.fromScale(0, 0)
					column.art.Play()
				end
			end
			updateRows(column, side, nextState, not reduced and not rolling)
			if firstReveal then
				BuildMotion.Land(column.scale, column.flash, if reduced then 1.05 else 1.12)
			end
		end
		for _, action in buttons do
			action.button.hitbox.Visible = not done and nextState.mode ~= "Tutorial"
		end
		updateButtons()
		layout()
		update()
		if not motion then
			motion = RunService.RenderStepped:Connect(update)
		end
	end

	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	parent:GetPropertyChangedSignal("Visible"):Connect(function()
		if not parent.Visible then
			prepare(nil)
		end
	end)
	player:GetAttributeChangedSignal("PaidMatchPurchasePending"):Connect(updateButtons)
	FreeRetries.Changed(player):Connect(updateButtons)
	return {
		Show = show,
		Prepare = prepare,
		PurchaseResult = function(kind: Kind)
			if pending == kind then
				pending = nil
				dim.Visible = false
				updateButtons()
			end
		end,
		GetFlightTarget = function(ownSide: boolean, order: number): GuiObject?
			local row = (if ownSide then own else other).rows[order]
			return if row then row.slot else nil
		end,
		Vs = vs,
		SetVsVisible = function(visible: boolean)
			vs.Visible, slash.Visible = visible, visible
		end,
	}
end

return PlacementView
