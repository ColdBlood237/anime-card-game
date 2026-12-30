--!strict
-- CHAIR SKINS: the player's chair locker (opened by the left Skins tile). It shows only
-- the chairs the player owns, each turning slowly in 3D, and the only action is equipping
-- one through the server's equip-only "Equip" action. No prices, purchases or stock: that
-- is the Shop's job. Owned and equipped always come from the server profile.
--
-- Layout follows the reference (skins_vid.mp4): a gold header, a 3-column grid of chair
-- cards (an incomplete last row centred, the equipped chair first), and an
-- "Unlocked: X/Y" counter under the popup. Short screens (phones in landscape) get their
-- own layout: a slim header that holds the counter, and as many smaller cards per row as
-- fit, so a whole row and the top of the next one are always visible.
-- Motion, measured on the clip:
--   open      1.8 → 1.9 s: pops from slightly small with a quick fade → 0.85 → 1 + fade,
--             0.15 s; the counter comes in with it.
--   buttons   3.1–3.7 s: hover grows ~8 % and tilts ~-5° in ~0.1 s, stays tilted, returns
--             in ~0.1 s (EQUIPPED too, but it can't be clicked); press squash 0.92.
--   chairs    2.0–8.9 s: each turns continuously, about one turn every ~7 s, from its own
--             starting angle.
--   close     instant (the clip doesn't show it; same as the Shop).
-- Equip pop (1.06 → 1 over 0.15 s) is ours. Reduced effects turns all motion off.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local ChairPreview = require(script.Parent.ChairPreview)
local PopupKit = require(script.Parent.PopupKit)
local Style = require(script.Parent.Style)

local reduced = PopupKit.reduced
local tween = PopupKit.tween
local corner = PopupKit.corner
local stroke = PopupKit.stroke
local gradient = PopupKit.gradient
local frame = PopupKit.frame
local text = PopupKit.text
local chunky = PopupKit.chunky
type Chunky = PopupKit.Chunky

local WHITE = Color3.new(1, 1, 1)
local NAME_GOLD = Color3.fromRGB(255, 190, 60)

local WIDTH = 720 -- design width; the height follows the screen
local GAP = 14
local COUNTER_H = 56
local SHORT_SCREEN = 500 -- px of usable height below which the phone layout is used

type Metrics = {
	compact: boolean,
	columns: number,
	cardW: number,
	cardH: number,
	header: number,
	nameH: number,
	buttonH: number,
	close: Vector2,
}
-- Grid width inside the popup (body inset and scroll bar).
local function gridWidth(width: number): number
	return width - 6 - 24 - 10
end
local REGULAR: Metrics = {
	compact = false,
	columns = 3,
	cardW = (gridWidth(WIDTH) - 2 * GAP) // 3,
	cardH = 256,
	header = 84,
	nameH = 62,
	buttonH = 60,
	close = Vector2.new(66, 62),
}
local COMPACT_MIN_SCALE = 0.85 -- keeps the 52 px buttons at 44 px or more
local COMPACT_HEIGHT = 372 -- design height the phone layout aims for
local COMPACT_CARD_W = 150 -- narrowest phone card
local function compactMetrics(width: number): Metrics
	local inner = gridWidth(width)
	local columns = math.clamp((inner + GAP) // (COMPACT_CARD_W + GAP), 2, 6)
	return {
		compact = true,
		columns = columns,
		cardW = (inner - (columns - 1) * GAP) // columns,
		cardH = 208,
		header = 62,
		nameH = 34,
		buttonH = 52,
		close = Vector2.new(60, 52),
	}
end
local HOVER = { scale = 1.08, tilt = -5, seconds = 0.1 }
local EQUIP = { Color3.fromRGB(180, 255, 80), Color3.fromRGB(70, 190, 30) }
local EQUIPPED = { Color3.fromRGB(110, 200, 60), Color3.fromRGB(40, 130, 20) }

export type Callbacks = {
	onEquip: (id: string) -> (),
	onClose: () -> (),
}
export type View = {
	root: Frame,
	Open: (state: { [string]: any }) -> (),
	Update: (state: { [string]: any }) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

local SkinsView = {}

local function chairName(name: string): string
	return if string.find(string.lower(name), "chair$") then name else name .. " Chair"
end

type Card = {
	frame: Frame,
	name: TextLabel,
	art: Frame,
	scale: UIScale,
	button: Chunky,
	preview: ChairPreview.Preview,
	pending: boolean,
}

function SkinsView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "ChairSkins"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.ZIndex = 20
	root.Parent = parent

	-- Holder (fit to screen) → group (pops and fades as one) → popup + counter.
	local holder = frame(root, "Holder", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDTH, 600))
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	local fit = Instance.new("UIScale")
	fit.Parent = holder
	local group = Instance.new("CanvasGroup")
	group.Name = "Group"
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundTransparency = 1
	group.Parent = holder
	local pop = Instance.new("UIScale")
	pop.Parent = group

	-- Sizes that depend on the screen are set in applyMetrics.
	local popup = frame(group, "Popup", UDim2.new(), UDim2.fromScale(1, 1))
	popup.BackgroundTransparency = 1
	-- Body: translucent dark grey; the lobby shows through clearly.
	local body = frame(popup, "Body", UDim2.new(), UDim2.new())
	body.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
	corner(body, 10)
	stroke(body, 6)
	-- Header: gold → amber, stud texture, CHAIR SKINS, square X (same as the Shop's).
	local header = frame(popup, "Header", UDim2.fromOffset(3, 3), UDim2.new())
	header.ZIndex = 3
	corner(header, 10)
	stroke(header, 6)
	gradient(header, Color3.fromRGB(255, 214, 70), Color3.fromRGB(232, 150, 20), 90)
	PopupKit.tiles(header)
	local title = text(header, "Title", 54, WHITE, 5)
	title.Position = UDim2.fromOffset(22, 6)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "CHAIR SKINS"
	title.ZIndex = 4
	local close = chunky(
		header,
		"Close",
		"X",
		{ Color3.fromRGB(255, 70, 160), Color3.fromRGB(214, 20, 70) },
		44,
		HOVER,
		callbacks.onClose
	)
	close.hitbox.AnchorPoint = Vector2.new(1, 0.5)
	close.hitbox.Position = UDim2.new(1, -12, 0.5, 0)
	close.hitbox.ZIndex = 4
	local innerBorder = frame(close.visual, "Inner", UDim2.fromOffset(5, 5), UDim2.new(1, -10, 1, -10))
	innerBorder.BackgroundTransparency = 1
	corner(innerBorder, 5)
	stroke(innerBorder, 2, Color3.fromRGB(255, 190, 220))

	-- The grid scrolls when there are more rows than fit.
	local list = Instance.new("ScrollingFrame")
	list.Name = "Grid"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Color3.fromRGB(220, 226, 240)
	list.ElasticBehavior = Enum.ElasticBehavior.Never
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ZIndex = 2
	list.Parent = popup
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = list

	-- "Unlocked: X/Y": under the popup, or in the header on short screens.
	local counter = text(group, "Counter", 46, WHITE, 4)
	counter.ZIndex = 4

	local metrics = REGULAR
	local function applyMetrics()
		local m = metrics
		popup.Size = UDim2.new(1, 0, 1, if m.compact then 0 else -(COUNTER_H + 10))
		body.Position = UDim2.fromOffset(3, m.header - 6)
		body.Size = UDim2.new(1, -6, 1, -(m.header - 6) - 3)
		body.BackgroundTransparency = if m.compact then 0.12 else 0.35
		header.Size = UDim2.new(1, -6, 0, m.header)
		title.Size = UDim2.new(if m.compact then 0.45 else 0.75, 0, 1, -12)
		close.hitbox.Size = UDim2.fromOffset(m.close.X, m.close.Y)
		list.Position = UDim2.fromOffset(15, m.header + 8)
		list.Size = UDim2.new(1, -24, 1, -(m.header + 16))
		if m.compact then
			counter.AnchorPoint = Vector2.new(1, 0)
			counter.Position = UDim2.new(1, -(m.close.X + 32), 0, 11)
			counter.Size = UDim2.new(0.38, 0, 0, m.header - 16)
			counter.TextXAlignment = Enum.TextXAlignment.Right
		else
			counter.AnchorPoint = Vector2.new(0.5, 1)
			counter.Position = UDim2.fromScale(0.5, 1)
			counter.Size = UDim2.new(1, 0, 0, COUNTER_H)
			counter.TextXAlignment = Enum.TextXAlignment.Center
		end
	end
	applyMetrics()

	local lastState: { [string]: any } = {}
	local open = false
	local cards: { [string]: Card } = {}
	local rows: { Frame } = {}
	local equippedId: string? = nil
	local turner = ChairPreview.Turner(7) -- about one turn every 7 s

	local function sizeCard(entry: Card)
		local m = metrics
		local artTop = m.nameH + 4
		entry.frame.Size = UDim2.fromOffset(m.cardW, m.cardH)
		entry.name.Size = UDim2.new(1, -16, 0, m.nameH)
		entry.art.Position = UDim2.fromOffset(10, artTop)
		entry.art.Size = UDim2.new(1, -20, 1, -(artTop + m.buttonH + (if m.compact then 14 else 20)))
		entry.button.hitbox.Position = UDim2.new(0.5, 0, 1, if m.compact then -8 else -10)
		entry.button.hitbox.Size = UDim2.new(1, if m.compact then -16 else -28, 0, m.buttonH)
	end

	local function makeCard(skin: { id: string, name: string }, index: number): Card
		local f = frame(list, "Chair_" .. skin.id, UDim2.new(), UDim2.new())
		f.BackgroundColor3 = Color3.fromRGB(12, 14, 22)
		f.BackgroundTransparency = 0.35
		corner(f, 4)
		stroke(f, 3)
		local scale = Instance.new("UIScale")
		scale.Parent = f
		local name = text(f, "Name", 30, NAME_GOLD, 3)
		name.Font = Style.LabelFont
		name.Position = UDim2.fromOffset(8, 6)
		name.TextWrapped = true
		name.Text = chairName(skin.name)
		local art = frame(f, "Art", UDim2.new(), UDim2.new())
		art.BackgroundTransparency = 1
		-- Each chair starts at its own angle so they don't turn in lockstep.
		local preview = ChairPreview.new(art, skin.id, (index - 1) * 1.1)
		turner.Add(preview)
		local entry: Card
		local button = chunky(f, "Equip", "EQUIP", EQUIP, 36, HOVER, function()
			if entry.pending or equippedId == skin.id then
				return -- EQUIPPED can't be clicked; one request at a time
			end
			entry.pending = true
			entry.button.SetText("…")
			callbacks.onEquip(skin.id) -- the server decides; the UI waits for its update
			task.delay(3, function()
				-- No answer (e.g. a request dropped by the cooldown): restore the button.
				if entry.pending and open then
					entry.pending = false
					entry.button.SetText("EQUIP")
				end
			end)
		end)
		button.hitbox.AnchorPoint = Vector2.new(0.5, 1)
		entry = {
			frame = f,
			name = name,
			art = art,
			scale = scale,
			button = button,
			preview = preview,
			pending = false,
		}
		return entry
	end

	-- Owned chairs, equipped first, then catalogue order.
	local function ownedSkins(p: { [string]: any }): { { id: string, name: string } }
		local owned = {}
		for _, skin in Catalog.Skins do
			if (p.skins and p.skins[skin.id]) or (skin.price == 0 and not skin.robux) then
				table.insert(owned, skin)
			end
		end
		table.sort(owned, function(a, b)
			if (a.id == p.skin) ~= (b.id == p.skin) then
				return a.id == p.skin
			end
			return (table.find(Catalog.Skins, a) or 0) < (table.find(Catalog.Skins, b) or 0)
		end)
		return owned
	end

	-- (Re)lays the grid out without recreating existing cards, so chairs keep turning
	-- and the scroll position stays.
	local function render(popEquipped: boolean)
		local p = lastState.profile
		if not p then
			return
		end
		local owned = ownedSkins(p)
		for _, row in rows do
			for _, child in row:GetChildren() do
				if child:IsA("Frame") then
					child.Parent = list -- park the cards while the rows are rebuilt
				end
			end
			row:Destroy()
		end
		table.clear(rows)
		local previous = equippedId
		equippedId = p.skin
		for i, skin in owned do
			local entry = cards[skin.id] or makeCard(skin, i)
			cards[skin.id] = entry
			sizeCard(entry)
			entry.pending = false
			local isEquipped = skin.id == p.skin
			entry.button.SetColors(if isEquipped then EQUIPPED else EQUIP)
			entry.button.SetText(if isEquipped then "EQUIPPED" else "EQUIP")
			if popEquipped and isEquipped and previous ~= p.skin and not reduced() then
				entry.scale.Scale = 1.06
				tween(entry.scale, 0.15, { Scale = 1 })
			end
		end
		-- An incomplete last row is centred.
		for i = 1, #owned, metrics.columns do
			local row = frame(list, "Row", UDim2.new(), UDim2.new(1, 0, 0, metrics.cardH))
			row.BackgroundTransparency = 1
			row.LayoutOrder = i
			local rowLayout = Instance.new("UIListLayout")
			rowLayout.FillDirection = Enum.FillDirection.Horizontal
			rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			rowLayout.Padding = UDim.new(0, GAP)
			rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
			rowLayout.Parent = row
			for j = i, math.min(i + metrics.columns - 1, #owned) do
				local entry = cards[owned[j].id]
				entry.frame.LayoutOrder = j
				entry.frame.Parent = row
			end
			table.insert(rows, row)
		end
		counter.Text = string.format("Unlocked: %d/%d", #owned, #Catalog.Skins)
	end

	local function setMetrics(new: Metrics)
		if new.compact == metrics.compact and new.cardW == metrics.cardW and new.columns == metrics.columns then
			return
		end
		metrics = new
		applyMetrics()
		if open then
			render(false) -- the screen changed while the popup is open
		end
	end

	local function fitToScreen()
		local size = root.AbsoluteSize
		if size.X < 1 then
			return
		end
		if size.Y < SHORT_SCREEN and size.X > size.Y then
			local scale = math.max(COMPACT_MIN_SCALE, size.Y * 0.96 / COMPACT_HEIGHT)
			local width = size.X * 0.96 // scale
			holder.Size = UDim2.fromOffset(width, size.Y * 0.96 // scale)
			fit.Scale = scale
			setMetrics(compactMetrics(width))
			return
		end
		local share = if size.X > 1000 then 0.58 else 0.95
		local scale = math.clamp(size.X * share / WIDTH, 0.5, 1.6)
		holder.Size = UDim2.fromOffset(WIDTH, math.min(size.Y * 0.94 / scale, 680))
		fit.Scale = scale
		setMetrics(REGULAR)
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToScreen)

	local motion: { Tween } = {}
	local view = {} :: View
	view.root = root

	function view.Open(state: { [string]: any })
		local entering = not open
		lastState = state
		open = true
		root.Visible = true
		fitToScreen()
		render(false)
		if entering then
			list.CanvasPosition = Vector2.zero
			turner.Start()
			for _, t in motion do
				t:Cancel()
			end
			table.clear(motion)
			if reduced() then
				pop.Scale, group.GroupTransparency = 1, 0
			else
				-- Pop from slightly small with a quick fade, as in the clip.
				pop.Scale, group.GroupTransparency = 0.85, 1
				table.insert(motion, tween(pop, 0.15, { Scale = 1 }, Enum.EasingStyle.Back))
				table.insert(motion, tween(group, 0.15, { GroupTransparency = 0 }))
			end
		end
	end

	function view.Update(state: { [string]: any })
		lastState = state
		if open then
			render(true)
		end
	end

	function view.Close()
		if not open then
			return
		end
		open = false
		turner.Stop()
		for _, t in motion do
			t:Cancel()
		end
		table.clear(motion)
		-- Free the chair models; the next open builds them again.
		for _, entry in cards do
			turner.Remove(entry.preview)
			entry.preview.Destroy()
			entry.frame:Destroy()
		end
		table.clear(cards)
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		equippedId = nil
		root.Visible = false -- instant
	end

	function view.IsOpen()
		return open
	end

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if open and (input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape) then
			callbacks.onClose()
		end
	end)

	return view
end

return SkinsView
