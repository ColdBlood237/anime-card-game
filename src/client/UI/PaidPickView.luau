--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rarity = require(ReplicatedStorage.Shared.Rarity)
local Tools = require(ReplicatedStorage.Shared.MatchTools)
local CardView = require(script.Parent.CardView)
local PopupKit = require(script.Parent.PopupKit)
local PurchaseView = require(script.Parent.PurchaseView)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

type Card = CardView.CardInfo
type Team = PurchaseView.PlayerCards
type Tile = { box: GuiObject, card: Card, owner: number }
type Bounds = { position: Vector2, edge: number }
type Kind = Tools.PaidAuctionKind
export type Request = { kind: Kind, give: string?, get: string, rival: number }
export type Exchange = { kind: Kind, buyer: number, rival: number, give: Card?, get: Card }
export type View = {
	Toggle: (Kind) -> (),
	Hide: () -> (),
	GetMode: () -> Kind?,
	Update: (teams: { Team }, lotOpen: boolean) -> (),
	PurchaseResult: (kind: Kind, status: string, message: string?) -> (),
	Exchange: (result: Exchange, source: Bounds?) -> (),
	CaptureSource: (Exchange) -> Bounds?,
}

local PaidPickView = {}
local C = Style.Colors
local BLUE = ColorSequence.new(Color3.fromHex("7CC8F5"), Color3.fromHex("4FA3E0"))
local PURPLE = ColorSequence.new(Color3.fromHex("A884F0"), Color3.fromHex("7B4FD6"))
local WARM = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromHex("FF5A3C")),
	ColorSequenceKeypoint.new(0.5, Color3.fromHex("FFB02E")),
	ColorSequenceKeypoint.new(1, Color3.fromHex("9B4DFF")),
})
local RED = { Color3.fromHex("FF4D5E"), Color3.fromHex("D11F33") }
local GOLD = { Color3.fromHex("FFE87B"), Color3.fromHex("E99B14") }
local BODY = Color3.fromHex("0B0B12")
local BORDER = Color3.fromHex("11111A")
local player = Players.LocalPlayer
local rect = Theme.SetRect

local function tileArt(parent: Instance, card: Card, selected: boolean): (Frame, UIStroke)
	local plate = Theme.MakeFrame(parent, "Fighter", C.navy, 5)
	plate.Size = UDim2.fromScale(1, 1)
	local image = Instance.new("ImageLabel")
	image.Name = "Portrait"
	image.Image = if card.image == "PLACEHOLDER" then "" else card.image
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Crop
	local crop = card.imageRect
	if crop then
		image.ImageRectOffset = Vector2.new(crop.x, crop.y)
		image.ImageRectSize = Vector2.new(crop.size, crop.size)
	end
	Theme.AddCorner(image, 5)
	image.Parent = plate
	local strip = Theme.MakeFrame(plate, "NameStrip", BODY, 4)
	strip.Position = UDim2.fromScale(0, 0.77)
	strip.Size = UDim2.fromScale(1, 0.23)
	strip.ZIndex = 2
	local title = Style.Text(strip, "Name", 14, C.white, Style.LabelFont)
	title.Size = UDim2.new(1, -6, 1, 0)
	title.Position = UDim2.fromOffset(3, 0)
	title.Text = string.upper(card.name)
	title.ZIndex = 3
	return plate,
		Theme.AddStroke(plate, if selected then 3 else 2, if selected then C.yellow else Rarity.Get(card.rarity).color)
end

local function cardIn(teams: { Team }, owner: number, cardId: string): Card?
	for _, team in teams do
		if team.userId == owner then
			for _, card in team.cards or {} do
				if card.id == cardId then
					return card
				end
			end
		end
	end
	return nil
end

function PaidPickView.new(
	parent: GuiObject,
	getSlot: (number, string) -> Frame?,
	submit: (Request) -> (),
	openChanged: (Kind?) -> ()
): View
	local shade = Theme.MakeFrame(parent, "PaidPickBackdrop", BODY, 0)
	shade.Size = UDim2.fromScale(1, 1)
	shade.ZIndex = 18
	shade.Visible = false
	local panel = Instance.new("CanvasGroup")
	panel.Name = "PaidPickPopup"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.47)
	panel.BackgroundColor3 = BODY
	panel.BackgroundTransparency = 0.05
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.ZIndex = 22
	panel.Visible = false
	panel.Parent = parent
	Theme.AddCorner(panel, 9)
	local trim = Theme.AddStroke(panel, 4, BORDER)
	trim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local panelScale = Instance.new("UIScale")
	panelScale.Parent = panel
	local heading = Theme.MakeFrame(panel, "Header", C.white, 8)
	local headingFill = Instance.new("UIGradient")
	headingFill.Color = BLUE
	headingFill.Rotation = 90
	headingFill.Parent = heading
	PopupKit.tiles(heading, 58, 0.89)
	local title = Style.Text(heading, "Title", 32, C.white, Style.TitleFont)
	local icon = Style.Text(heading, "SwapArrows", 31, C.white, Style.LabelFont)
	icon.Text = "⇄"
	local progress = Style.Text(heading, "Step", 20, C.white, Style.LabelFont)
	title.ZIndex, icon.ZIndex, progress.ZIndex = 3, 3, 3
	local content = Theme.MakeFrame(panel, "Fighters", nil, 0)
	local instruction = Style.Text(panel, "Instruction", 15, C.white, Style.LabelFont, Enum.TextXAlignment.Left)
	local flights = Theme.MakeFrame(parent, "PaidPickFlights", nil, 0)
	flights.Size = UDim2.fromScale(1, 1)
	flights.ZIndex = 25
	local open, pending, lotOpen = false, false, false
	local step = 1
	local kind: Kind = "swap"
	local teams: { Team } = {}
	local tiles: { Tile } = {}
	local chosen: Request? = nil
	local outgoing: Card? = nil
	local incoming: Card? = nil
	local purchaseMessage: string? = nil
	local signature = ""
	local generation = 0
	local render: (boolean) -> ()
	local view = {} :: View

	local function bounds(item: GuiObject): Bounds
		local size = item.AbsoluteSize
		return { position = item.AbsolutePosition - parent.AbsolutePosition + size / 2, edge = math.min(size.X, size.Y) }
	end

	local function railBounds(owner: number, cardId: string): Bounds
		local slot = getSlot(owner, cardId)
		if slot and slot.AbsoluteSize.X > 0 then
			return bounds(slot)
		end
		local size = parent.AbsoluteSize
		return { position = Vector2.new(if owner == player.UserId then 32 else size.X - 32, size.Y * 0.46), edge = 37 }
	end

	local function fly(card: Card, from: Bounds, to: Bounds, seconds: number, delay: number, onLand: (() -> ())?)
		local token = generation
		task.delay(delay, function()
			if token ~= generation then
				return
			end
			if PopupKit.reduced() then
				if onLand then
					onLand()
				end
				return
			end
			local ghost = Theme.MakeFrame(flights, "MovingFighter", nil, 0)
			ghost.AnchorPoint = Vector2.new(0.5, 0.5)
			rect(ghost, from.position.X, from.position.Y, from.edge, from.edge)
			tileArt(ghost, card, false)
			local move = PopupKit.tween(ghost, seconds, {
				Position = UDim2.fromOffset(to.position.X, to.position.Y),
				Size = UDim2.fromOffset(to.edge, to.edge),
			})
			move.Completed:Once(function(playback)
				ghost:Destroy()
				if playback == Enum.PlaybackState.Completed and token == generation and onLand then
					onLand()
				end
			end)
		end)
	end

	local function capture(): { [string]: { tile: Tile, at: Bounds } }
		local result: { [string]: { tile: Tile, at: Bounds } } = {}
		for _, tile in tiles do
			local at = bounds(tile.box)
			local scrolling = tile.box:FindFirstAncestorOfClass("ScrollingFrame")
			if
				at.edge > 0
				and (
					not scrolling
					or (
						tile.box.AbsolutePosition.Y + at.edge > scrolling.AbsolutePosition.Y
						and tile.box.AbsolutePosition.Y < scrolling.AbsolutePosition.Y + scrolling.AbsoluteSize.Y
					)
				)
			then
				result[tile.card.id] = { tile = tile, at = at }
			end
		end
		return result
	end

	local function stopFlights()
		generation += 1
		flights:ClearAllChildren()
	end

	local closeMotion: Tween? = nil
	local shadeMotion: Tween? = nil
	local popMotion: Tween? = nil
	local headerMotion: Tween? = nil
	local function animateShade(target: number, animate: boolean)
		if shadeMotion then
			shadeMotion:Cancel()
		end
		if animate then
			shadeMotion = PopupKit.tween(shade, 0.15, { BackgroundTransparency = target })
		else
			shade.BackgroundTransparency = target
		end
	end

	local function close(returnCards: boolean, animate: boolean)
		if not open then
			return
		end
		local prior = if returnCards and animate then capture() else {}
		stopFlights()
		open, pending = false, false
		openChanged(nil)
		animateShade(1, animate)
		for _, entry in prior do
			local tile = entry.tile
			fly(tile.card, entry.at, railBounds(tile.owner, tile.card.id), 0.2, 0, nil)
		end
		if popMotion then
			popMotion:Cancel()
		end
		if animate then
			local token = generation
			closeMotion = PopupKit.tween(panel, 0.15, { GroupTransparency = 1 })
			task.delay(0.15, function()
				if token == generation then
					panel.Visible, shade.Visible = false, false
				end
			end)
		else
			panel.Visible, shade.Visible = false, false
		end
	end

	local cancel = PopupKit.chunky(panel, "Cancel", "CANCEL", RED, 18, { scale = 1.06, tilt = 0 }, function()
		if not pending then
			close(true, not PopupKit.reduced())
		end
	end)
	cancel.hitbox.ZIndex = 4
	local confirm: PopupKit.Chunky
	confirm = PopupKit.chunky(
		panel,
		"Confirm",
		"CONFIRM · " .. Tools.SwapPrice .. " ROBUX",
		GOLD,
		17,
		{ scale = 1.06, tilt = 0 },
		function()
			if chosen and lotOpen and not pending then
				pending = true
				purchaseMessage = nil
				confirm.SetEnabled(false)
				cancel.SetEnabled(false)
				instruction.Text = "WAITING FOR ROBLOX…"
				submit(chosen)
			end
		end
	)
	confirm.hitbox.ZIndex = 4

	local function label(
		holder: Instance,
		name: string,
		value: string,
		color: Color3,
		x: number,
		y: number,
		w: number,
		h: number
	)
		local item = Style.Text(holder, name, 16, color, Style.LabelFont)
		item.Text = value
		rect(item, x, y, w, h)
	end

	local function addTile(
		holder: GuiObject,
		card: Card,
		owner: number,
		x: number,
		y: number,
		edge: number,
		selected: boolean,
		onPick: (() -> ())?
	)
		local box = Theme.MakeFrame(holder, card.id, nil, 0)
		rect(box, x, y, edge, edge)
		if onPick then
			local button = PopupKit.chunky(
				box,
				"Pick",
				"",
				{ BODY, BODY },
				15,
				{ scale = 1.06, tilt = 0, preferredInput = true },
				onPick
			)
			button.hitbox.Size = UDim2.fromScale(1, 1)
			button.outline.Enabled = false
			local _, outline = tileArt(button.visual, card, selected)
			button.hitbox.MouseEnter:Connect(function()
				outline.Color = Rarity.Get(card.rarity).color:Lerp(C.white, 0.65)
			end)
			button.hitbox.MouseLeave:Connect(function()
				outline.Color = Rarity.Get(card.rarity).color
			end)
		else
			tileArt(box, card, selected)
		end
		table.insert(tiles, { box = box, card = card, owner = owner })
	end

	function view.GetMode(): Kind?
		return if open then kind else nil
	end

	local function footer()
		confirm.hitbox.Visible = step == 3
		confirm.SetEnabled(lotOpen and not pending)
		cancel.SetEnabled(not pending)
		instruction.Text = if pending
			then "WAITING FOR ROBLOX…"
			elseif purchaseMessage then purchaseMessage
			elseif step == 1 then "TAP ONE OF YOUR FIGHTERS"
			elseif step == 2 then "TAP THE FIGHTER YOU WANT"
			elseif not lotOpen then "WAITING FOR THE NEXT LOT"
			else "CONFIRM THE PURCHASE"
	end

	function render(animate: boolean)
		local before = if animate then capture() else {}
		stopFlights()
		local token = generation
		content:ClearAllChildren()
		table.clear(tiles)
		local v = parent.AbsoluteSize
		local w = math.floor(if v.X >= 940 then math.clamp(v.X * 0.45, 445, 830) else v.X * 0.9)
		local h = math.floor(math.min(v.Y - 16, if step == 2 and #teams > 2 then 340 else 228))
		panel.Size = UDim2.fromOffset(w, h)
		rect(heading, 0, 0, w, 42)
		rect(icon, 7, 4, 33, 34)
		rect(progress, w - 47, 4, 41, 34)
		rect(title, 44, 4, w - 90, 34)
		local previous = headingFill.Color
		local steal = kind == "steal"
		headingFill.Rotation = if steal then 0 else 90
		icon.Text = if steal then "✋" else "⇄"
		local colors = if steal then WARM elseif step == 1 then BLUE else PURPLE
		if headerMotion then
			headerMotion:Cancel()
		end
		if animate and previous ~= colors then
			headingFill.Color = colors
			local cover = Theme.MakeFrame(heading, "PreviousColor", C.white, 8)
			cover.Size = UDim2.fromScale(1, 1)
			cover.ZIndex = 2
			local previousFill = Instance.new("UIGradient")
			previousFill.Color = previous
			previousFill.Rotation = 90
			previousFill.Parent = cover
			headerMotion = PopupKit.tween(cover, 0.15, { BackgroundTransparency = 1 })
			headerMotion.Completed:Once(function()
				cover:Destroy()
			end)
		else
			headingFill.Color = colors
			heading.BackgroundTransparency = 0
		end
		title.Text = if steal
			then (if step == 2 then "CHOOSE A FIGHTER TO STEAL" else "STEAL!")
			elseif step == 1 then "CHOOSE YOUR FIGHTER"
			elseif step == 2 then "CHOOSE THEIR FIGHTER"
			else "SWAP!"
		progress.Text = if steal
			then (if step == 2 then "1/2" else "2/2")
			elseif step == 1 then "1/2"
			elseif step == 2 then "2/2"
			else ""
		confirm.label.Text = "CONFIRM · " .. (if steal then Tools.StealPrice else Tools.SwapPrice) .. " ROBUX"
		local bodyH = h - 102
		rect(content, 9, 47, w - 18, bodyH)
		local contentW = w - 18
		local cancelW, confirmW = 78, math.min(166, math.floor(w * 0.43))
		rect(cancel.hitbox, w - cancelW - 8, h - 49, cancelW, 44)
		rect(confirm.hitbox, w - cancelW - confirmW - 15, h - 49, confirmW, 44)
		rect(instruction, 11, h - 48, w - cancelW - (if step == 3 then confirmW + 7 else 0) - 25, 43)
		instruction.TextWrapped = true
		footer()
		local edge = math.clamp(bodyH - 23, 44, 91)
		if step == 1 then
			for _, team in teams do
				if team.userId == player.UserId then
					local cards = team.cards or {}
					edge =
						math.clamp(math.floor((contentW - 7 * math.max(0, #cards - 1)) / math.max(1, #cards)), 44, edge)
					local start = (contentW - #cards * edge - math.max(0, #cards - 1) * 7) / 2
					for i, card in cards do
						addTile(
							content,
							card,
							team.userId,
							start + (i - 1) * (edge + 7),
							(bodyH - edge) / 2,
							edge,
							false,
							function()
								outgoing = card
								step = 2
								render(not PopupKit.reduced())
							end
						)
					end
				end
			end
		else
			local give = outgoing
			local gap = 34
			local x = if step == 3 then (contentW - edge * 2 - gap) / 2 else 1
			local y = (bodyH - edge - 17) / 2
			if give then
				label(content, "GiveLabel", "YOU GIVE", C.white, x, y, edge, 17)
				addTile(content, give, player.UserId, x, y + 17, edge, true, nil)
				label(content, "ExchangeArrows", "⇄", Color3.fromHex("75D3FF"), x + edge, y + 17, gap, edge)
			end
			if step == 3 and incoming and chosen then
				local x2 = if steal then (contentW - edge) / 2 else x + edge + gap
				local top = if steal then math.max(0, y - 10) else y
				label(content, "GetLabel", "YOU GET", C.yellow, x2, top, edge, 17)
				addTile(content, incoming, chosen.rival, x2, top + 17, edge, true, nil)
				if steal then
					for _, team in teams do
						if team.userId == chosen.rival then
							label(
								content,
								"Source",
								"FROM " .. string.upper(team.name),
								C.white,
								0,
								top + 17 + edge,
								contentW,
								17
							)
							break
						end
					end
				end
			else
				local right = if steal then 0 else edge + gap + 5
				local scroller = Instance.new("ScrollingFrame")
				scroller.Name = "OpponentTeams"
				scroller.BackgroundTransparency = 1
				scroller.BorderSizePixel = 0
				scroller.ScrollBarThickness = 4
				scroller.ScrollingDirection = Enum.ScrollingDirection.Y
				scroller.Parent = content
				local rightW = contentW - right - 7
				rect(scroller, right, 0, rightW, bodyH)
				local field = math.max(44, rightW - 10)
				local rivalEdge = math.clamp(math.floor((field - 24) / 5), 44, edge)
				local columns = math.clamp(math.floor((field + 6) / (rivalEdge + 6)), 1, 5)
				local dy = 0
				for _, team in teams do
					local cards = team.cards or {}
					if team.userId ~= player.UserId and #cards > 0 then
						label(scroller, "Opponent", string.upper(team.name), Color3.fromHex("C099FF"), 2, dy, field, 20)
						dy += 21
						for i, card in cards do
							local dx = 2 + ((i - 1) % columns) * (rivalEdge + 6)
							local row = (i - 1) // columns
							addTile(
								scroller,
								card,
								team.userId,
								dx,
								dy + row * (rivalEdge + 6),
								rivalEdge,
								false,
								function()
									incoming = card
									chosen = {
										kind = kind,
										give = if give then give.id else nil,
										get = card.id,
										rival = team.userId,
									}
									step = 3
									render(not PopupKit.reduced())
								end
							)
						end
						dy += math.ceil(#cards / columns) * (rivalEdge + 6) + 5
					end
				end
				if dy == 0 then
					label(scroller, "Empty", "?", C.blueLight, 0, 8, field, 55)
				elseif animate and not steal then
					local placeholder = Style.Text(content, "PendingFighter", 28, C.blueLight)
					placeholder.Text = "?"
					rect(placeholder, right + 2, y + 17, rivalEdge, rivalEdge)
					task.delay(0.23, function()
						placeholder:Destroy()
					end)
				end
				scroller.CanvasSize = UDim2.fromOffset(0, dy)
			end
		end
		if animate then
			task.defer(function()
				if token ~= generation or not open then
					return
				end
				local after = capture()
				for id, entry in before do
					if not after[id] then
						local tile = entry.tile
						fly(tile.card, entry.at, railBounds(tile.owner, id), 0.2, 0, nil)
					end
				end
				local order = 0
				for _, tile in tiles do
					local target = after[tile.card.id]
					if target then
						local start = before[tile.card.id]
						local delay = if start then 0 else order * 0.05
						if not start then
							order += 1
						end
						tile.box.Visible = false
						fly(
							tile.card,
							if start then start.at else railBounds(tile.owner, tile.card.id),
							target.at,
							0.2,
							delay,
							function()
								tile.box.Visible = true
							end
						)
					end
				end
			end)
		end
	end

	function view.Toggle(mode: Kind)
		if open then
			if kind == mode and not pending then
				close(true, not PopupKit.reduced())
			end
			return
		end
		if closeMotion then
			closeMotion:Cancel()
		end
		local animate = not PopupKit.reduced()
		local delay = if open then 0.15 else 0
		kind = mode
		open, pending, step = true, false, if kind == "steal" then 2 else 1
		chosen, outgoing, incoming = nil, nil, nil
		purchaseMessage = nil
		shade.BackgroundTransparency = 1
		shade.Visible, panel.Visible = true, true
		panel.GroupTransparency = 0
		panelScale.Scale = if animate then 0.9 else 1
		animateShade(0.5, animate)
		if animate then
			popMotion = PopupKit.tween(panelScale, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
		end
		openChanged(kind)
		render(animate)
	end

	function view.Hide()
		close(false, false)
		stopFlights()
		shade.Visible, panel.Visible = false, false
	end

	function view.Update(nextTeams: { Team }, active: boolean)
		teams, lotOpen = nextTeams, active
		local keys = {}
		for _, team in teams do
			table.insert(keys, tostring(team.userId))
			for _, card in team.cards or {} do
				table.insert(keys, card.id)
			end
		end
		local nextSignature = table.concat(keys, "|")
		local rosterChanged = signature ~= nextSignature
		signature = nextSignature
		if not open then
			return
		end
		if not pending and outgoing and not cardIn(teams, player.UserId, outgoing.id) then
			step, outgoing, incoming, chosen = 1, nil, nil, nil
			purchaseMessage = nil
			rosterChanged = true
		elseif not pending and chosen and not cardIn(teams, chosen.rival, chosen.get) then
			step, incoming, chosen = 2, nil, nil
			purchaseMessage = nil
			rosterChanged = true
		end
		if rosterChanged then
			render(false)
		else
			footer()
		end
	end

	function view.PurchaseResult(mode: Kind, status: string, message: string?)
		if not open or not pending or mode ~= kind then
			return
		end
		if status == "Fallback" then
			close(false, not PopupKit.reduced())
		elseif status == "Rejected" or status == "Declined" then
			pending = false
			purchaseMessage = message
			view.Update(teams, lotOpen)
		end
	end

	function view.CaptureSource(result: Exchange): Bounds?
		if result.kind == "steal" then
			return railBounds(result.rival, result.get.id)
		end
		return nil
	end

	function view.Exchange(result: Exchange, source: Bounds?)
		if player.UserId ~= result.buyer and player.UserId ~= result.rival then
			return
		end
		local animate = not PopupKit.reduced()
		local closePicker = open and result.buyer == player.UserId and result.kind == kind
		local delay = if closePicker then 0.15 else 0
		local prior = if closePicker then capture() else {}
		if closePicker then
			close(false, animate)
		end
		if not animate then
			return
		end
		local toBuyer = railBounds(result.buyer, result.get.id)
		local function holdSlot(owner: number, cardId: string): () -> ()
			local slot = getSlot(owner, cardId)
			local card = if slot then slot:FindFirstChild("Card") else nil
			if card and card:IsA("GuiObject") then
				card.Visible = false
				local function restore()
					if card.Parent == slot then
						card.Visible = true
					end
				end
				task.delay(0.55, restore)
				return restore
			end
			return function() end
		end
		local revealGet = holdSlot(result.buyer, result.get.id)
		local function sparkle(target: Bounds)
			local star = Style.Text(flights, "ArrivalSparkle", 32, C.yellow, Style.LabelFont)
			star.Text = "✦"
			star.AnchorPoint = Vector2.new(0.5, 0.5)
			rect(star, target.position.X, target.position.Y, 42, 42)
			Style.Pop(star, 0.6)
			PopupKit.tween(star, 0.24, { TextTransparency = 1 }).Completed:Once(function()
				star:Destroy()
			end)
		end
		local given = result.give
		local start = source or toBuyer
		if given then
			local toRival = railBounds(result.rival, given.id)
			local revealGive = holdSlot(result.rival, given.id)
			local give = prior[given.id]
			local get = prior[result.get.id]
			start = if get then get.at else toRival
			fly(given, if give then give.at else toBuyer, toRival, 0.35, delay, function()
				revealGive()
				sparkle(toRival)
			end)
		elseif source then
			local flash = Theme.MakeFrame(flights, "StolenSlot", RED[2], 5)
			local edge = source.edge
			rect(flash, source.position.X - edge / 2, source.position.Y - edge / 2, edge, edge)
			local mark = Style.Text(flash, "Vacant", 30, C.white, Style.LabelFont)
			mark.Size = UDim2.fromScale(1, 1)
			mark.Text = "?"
			PopupKit.tween(mark, 0.32, { TextTransparency = 1 })
			PopupKit.tween(flash, 0.32, { BackgroundTransparency = 1 }).Completed:Once(function()
				flash:Destroy()
			end)
		end
		fly(result.get, start, toBuyer, 0.35, delay, function()
			revealGet()
			sparkle(toBuyer)
		end)
	end

	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if open then
			render(false)
		end
	end)
	return view
end

return PaidPickView
