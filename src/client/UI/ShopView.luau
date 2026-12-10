--!strict
-- The Shop popup: one long scrolling list under a fixed header, in titled sections:
--   - BUNDLES -      big rows: [item] + [item] + [item], a tag and a price button
--                    (LobbyCatalog.Offers of kind "bundle", contents from the catalogue);
--   - CHAIR SKINS -  2-column cards with a slowly turning 3D chair;
--   - BOOSTS -       2-column cards for the one-win boosts;
--   - MATCH TOOLS -  the Robux Match Tool Credit;
--   - CASH PACKS -   Robux cash packs (LobbyCatalog.CashPacks; a pack shows once its
--                    developer product is set, or always in Studio).
-- Everything is bought through the server ("Buy" for cash items, Roblox's purchase prompt
-- for Robux items). The UI only changes once the server's update confirms.
--
-- Motion, measured on the reference clip (shop_vid.mp4):
--   open          3.7 → 3.9 s: pops from ~60 % to full in ~0.2 s with a slight Back overshoot.
--   close         1.7 → 1.8 s: gone on the next frame.
--   price buttons 9.3–10.2 s: hover grows ~10 % and tilts ~-4° in ~0.1 s, stays tilted,
--                 returns in ~0.1 s; press squash 0.92. Cards don't move.
--   scrolling     4.5–8.5 s: the list scrolls under the fixed header, no bounce at the ends.
--   ray bursts / chair previews turn slowly (~9 s a turn). Purchase pop is ours.
-- Reduced effects (ReduceArenaEffects) turns all of it off.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Tools = require(ReplicatedStorage.Shared.MatchTools)
local ChairPreview = require(script.Parent.ChairPreview)
local MenuTile = require(script.Parent.MenuTile)
local OfferSlot = require(script.Parent.OfferSlot)
local PopupKit = require(script.Parent.PopupKit)
local RewardArt = require(script.Parent.RewardArt)
local ShopArt = require(script.Parent.ShopArt)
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

local C = Style.Colors
local NAVY = C.navy
local WHITE = Color3.new(1, 1, 1)
local LIME = Color3.fromRGB(170, 255, 60)
local GOLD = Color3.fromRGB(255, 214, 60)
local CANT_AFFORD = Color3.fromRGB(255, 86, 86)

local WIDTH = 800 -- design width; the height follows the screen
local HEADER = 84
local INNER = WIDTH - 6 - 24 - 10 -- list content width (body inset and scroll bar)
local CARD_W = (INNER - 12) // 2
local CARD_H = 214
local PRICE = Vector2.new(196, 60) -- price buttons stay >= 44 px tall on small phones
local HOVER = { scale = 1.1, tilt = -4, seconds = 0.1 }
local PRICE_COLORS = { Color3.fromRGB(180, 255, 80), Color3.fromRGB(70, 190, 30) }
local GREY = { C.grey, C.greyDark }
local EQUIP_COLORS = { Color3.fromRGB(90, 170, 255), Color3.fromRGB(30, 95, 230) }

export type Focus = { offer: string?, section: string? }
export type Callbacks = {
	onBuy: (id: string) -> (), -- cash offers and chair skins (server "Buy")
	onBuyTool: () -> (), -- Robux Match Tool Credit
	onBuyPack: (id: string) -> (), -- Robux cash pack
	onClose: () -> (),
}
export type View = {
	root: Frame,
	Open: (state: { [string]: any }, focus: Focus?) -> (),
	Update: (state: { [string]: any }) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

local ShopView = {}

local function withCommas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function skinById(id: string)
	for _, skin in Catalog.Skins do
		if skin.id == id then
			return skin
		end
	end
	return nil
end

local function titleName(id: string): string
	if id == "vip" then
		return "VIP TITLE"
	end
	for _, title in Catalog.Titles do
		if title.id == id then
			return string.upper(title.name) .. " TITLE"
		end
	end
	return "TITLE"
end

type Price = {
	button: Chunky,
	icon: Frame,
	SetPrice: (amount: string, iconName: string, affordable: boolean) -> (),
	SetState: (label: string, colors: { Color3 }, enabled: boolean) -> (),
	Pop: () -> (),
}

-- The lime price button: a white circle with the currency icon on the left, the amount in
-- big outlined text. Turns grey for OWNED / EQUIPPED, blue for EQUIP.
local function priceButton(parent: Instance, onActivate: () -> ()): Price
	local button = chunky(parent, "Price", "", PRICE_COLORS, 40, HOVER, onActivate)
	button.hitbox.Size = UDim2.fromOffset(PRICE.X, PRICE.Y)
	local circle = frame(button.visual, "Icon", UDim2.new(0, 8, 0.5, 0), UDim2.fromOffset(46, 46))
	circle.AnchorPoint = Vector2.new(0, 0.5)
	circle.ZIndex = 3
	corner(circle, 23)
	stroke(circle, 3)
	button.label.AnchorPoint = Vector2.new(0, 0.5)
	button.label.Position = UDim2.new(0, 60, 0.52, 0)
	button.label.Size = UDim2.new(1, -70, 1, -14)
	local current = ""
	local price = {} :: Price
	price.button, price.icon = button, circle
	function price.SetPrice(amount: string, iconName: string, affordable: boolean)
		if current ~= iconName then
			current = iconName
			circle:ClearAllChildren()
			corner(circle, 23)
			stroke(circle, 3)
			local image = ShopArt.Image(circle, iconName)
			image.AnchorPoint = Vector2.new(0.5, 0.5)
			image.Position = UDim2.fromScale(0.5, 0.5)
			image.Size = UDim2.fromScale(0.86, 0.86)
			image.ZIndex = 4
		end
		circle.Visible = true
		button.label.AnchorPoint = Vector2.new(0, 0.5)
		button.label.Position = UDim2.new(0, 60, 0.52, 0)
		button.label.Size = UDim2.new(1, -70, 1, -14)
		button.SetColors(PRICE_COLORS)
		button.SetEnabled(true)
		button.SetText(amount)
		button.label.TextColor3 = if affordable then WHITE else CANT_AFFORD
	end
	function price.SetState(label: string, colors: { Color3 }, enabled: boolean)
		circle.Visible = false
		button.label.AnchorPoint = Vector2.new(0.5, 0.5)
		button.label.Position = UDim2.fromScale(0.5, 0.52)
		button.label.Size = UDim2.new(1, -16, 1, -14)
		button.SetColors(colors)
		button.SetEnabled(enabled)
		button.SetText(label)
		button.label.TextColor3 = WHITE
	end
	function price.Pop()
		if reduced() then
			return
		end
		local scale = button.visual:FindFirstChildOfClass("UIScale")
		if scale then
			scale.Scale = 1.25
			tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end
	return price
end

-- Section title: "- TITLE -".
local function section(list: Instance, order: number, title: string): Frame
	local holder = frame(list, "Section_" .. title, UDim2.new(), UDim2.new(1, 0, 0, 92))
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = order
	local label = text(holder, "Title", 54, WHITE, 5)
	label.Position = UDim2.fromOffset(0, 10)
	label.Size = UDim2.new(1, 0, 0, 58)
	label.Text = "- " .. title .. " -"
	return holder
end

-- A two-line card name: first word white, the rest yellow (or one colour).
local function cardName(parent: Instance, name: string, color: Color3?): TextLabel
	local label = text(parent, "Name", 32, WHITE, 3)
	label.Position = UDim2.fromOffset(14, 8)
	label.Size = UDim2.new(0.55, -14, 0, 66)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.RichText = true
	local first, rest = string.match(string.upper(name), "^(%S+)%s+(.+)$")
	if color then
		label.TextColor3 = color
		label.Text = string.upper(name)
	elseif first and rest then
		label.Text = first .. '\n<font color="#FFD63C">' .. rest .. "</font>"
	else
		label.Text = string.upper(name)
	end
	return label
end

type Card = {
	frame: Frame,
	outline: UIStroke,
	art: Frame,
	burst: ImageLabel,
	benefit: TextLabel,
	price: Price,
}

local function card(parent: Instance, name: string, tint: { Color3 }, benefit: string, onBuy: () -> ()): Card
	local f = frame(parent, "Card_" .. name, UDim2.new(), UDim2.fromOffset(CARD_W, CARD_H))
	corner(f, 10)
	local outline = stroke(f, 4)
	gradient(f, tint[1], tint[2], 135)
	PopupKit.tiles(f, 14 * 8, 0.92)
	cardName(f, name)
	local art = frame(f, "Art", UDim2.fromOffset(14, 76), UDim2.fromOffset(124, 124))
	art.BackgroundTransparency = 1
	art.ZIndex = 2
	local burst = OfferSlot.Image(f, "glow")
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	burst.Position = UDim2.fromOffset(76, 138)
	burst.Size = UDim2.fromOffset(190, 190)
	burst.ImageColor3 = WHITE
	burst.ImageTransparency = 0.35
	local line = text(f, "Benefit", 30, Color3.fromRGB(255, 196, 60), 3)
	line.Position = UDim2.fromOffset(150, 58)
	line.Size = UDim2.new(1, -164, 0, 76)
	line.TextWrapped = true
	line.Text = string.upper(benefit)
	local price = priceButton(f, onBuy)
	price.button.hitbox.AnchorPoint = Vector2.new(1, 1)
	price.button.hitbox.Position = UDim2.new(1, -14, 1, -12)
	return { frame = f, outline = outline, art = art, burst = burst, benefit = line, price = price }
end

-- Lays cards out two per row; an odd last card is centred on its own row.
local function cardRows(list: Instance, order: number, cards: { Card })
	for i = 1, #cards, 2 do
		local row = frame(list, "Row", UDim2.new(), UDim2.new(1, 0, 0, CARD_H))
		row.BackgroundTransparency = 1
		row.LayoutOrder = order + i
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.Padding = UDim.new(0, 12)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = row
		for j = i, math.min(i + 1, #cards) do
			cards[j].frame.LayoutOrder = j
			cards[j].frame.Parent = row
		end
	end
end

function ShopView.new(parent: Instance, callbacks: Callbacks): View
	local root = Instance.new("Frame")
	root.Name = "Shop"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.ZIndex = 20
	root.Parent = parent

	local popup = frame(root, "Popup", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDTH, 560))
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.BackgroundTransparency = 1
	local fit = Instance.new("UIScale")
	fit.Parent = popup
	local pop = 1 -- open pop, multiplied into the fit scale

	-- Body: translucent dark green-grey with the stud texture; the lobby shows through.
	local body = frame(popup, "Body", UDim2.fromOffset(3, HEADER - 6), UDim2.new(1, -6, 1, -(HEADER - 6) - 3))
	body.BackgroundColor3 = Color3.fromRGB(36, 58, 50)
	body.BackgroundTransparency = 0.22
	corner(body, 12)
	stroke(body, 6)
	PopupKit.tiles(body, 30 * 24, 0.94)

	-- Header: hot pink → red, big SHOP on the left, square X on the right. Stays fixed.
	local header = frame(popup, "Header", UDim2.fromOffset(3, 3), UDim2.new(1, -6, 0, HEADER))
	header.ZIndex = 3
	corner(header, 12)
	stroke(header, 6)
	gradient(header, Color3.fromRGB(255, 70, 150), Color3.fromRGB(236, 40, 60), 0)
	PopupKit.tiles(header)
	local title = text(header, "Title", 58, WHITE, 5)
	title.Position = UDim2.fromOffset(24, 6)
	title.Size = UDim2.new(0.5, 0, 1, -12)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "SHOP"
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
	close.hitbox.Size = UDim2.fromOffset(66, 62)
	close.hitbox.ZIndex = 4
	local inner = Instance.new("UIStroke") -- light pink inner border
	inner.Color = Color3.fromRGB(255, 190, 220)
	inner.Thickness = 2
	inner.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local innerFrame = frame(close.visual, "Inner", UDim2.fromOffset(5, 5), UDim2.new(1, -10, 1, -10))
	innerFrame.BackgroundTransparency = 1
	corner(innerFrame, 5)
	inner.Parent = innerFrame

	-- The list.
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(15, HEADER + 6)
	list.Size = UDim2.new(1, -24, 1, -(HEADER + 14))
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Color3.fromRGB(220, 230, 240)
	list.ElasticBehavior = Enum.ElasticBehavior.Never -- no bounce past the ends
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ZIndex = 2
	list.Parent = popup
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 14)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingBottom = UDim.new(0, 18)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = list

	local lastState: { [string]: any } = {}
	local open = false
	local bursts: { ImageLabel } = {}
	local spins: { Tween } = {}
	local chairs = ChairPreview.Turner(9) -- chair previews, one turn every 9 s
	local offerCards: { [string]: { frame: Frame, outline: UIStroke, price: Price, owned: boolean } } = {}
	local skinCards: { [string]: { card: Card, owned: boolean, equipped: boolean } } = {}
	local sections: { [string]: Frame } = {}

	-- ============================================================ BUNDLES
	local bundleSection = section(list, 100, "BUNDLES")
	sections.bundles = bundleSection
	local BUNDLE_TINTS: { [string]: { Color3 } } = {
		starter = { Color3.fromRGB(170, 150, 40), Color3.fromRGB(96, 80, 20) },
		duo = { Color3.fromRGB(196, 80, 186), Color3.fromRGB(104, 40, 150) },
		vip = { Color3.fromRGB(240, 160, 40), Color3.fromRGB(160, 84, 12) },
	}
	local order = 100
	for _, offer in Catalog.Offers do
		if offer.kind ~= "bundle" then
			continue
		end
		order += 1
		local tint = BUNDLE_TINTS[offer.id] or { Color3.fromRGB(80, 160, 230), Color3.fromRGB(30, 90, 170) }
		local row = frame(list, "Bundle_" .. offer.id, UDim2.new(), UDim2.fromOffset(INNER, 220))
		row.LayoutOrder = order
		corner(row, 10)
		local outline = stroke(row, 3, GOLD)
		gradient(row, tint[1], tint[2], 90)
		local name = text(row, "Name", 48, WHITE, 4)
		name.Position = UDim2.fromOffset(20, 8)
		name.Size = UDim2.new(0.68, -20, 0, 52)
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = string.upper(offer.name)
		local nameFill = Instance.new("UIGradient")
		nameFill.Color = if offer.id == "starter"
			then ColorSequence.new({ -- rainbow, as in the reference's starter pack
				ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 255, 80)),
				ColorSequenceKeypoint.new(0.35, Color3.fromRGB(80, 200, 255)),
				ColorSequenceKeypoint.new(0.7, Color3.fromRGB(220, 90, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 120, 60)),
			})
			else ColorSequence.new(Color3.fromRGB(255, 236, 90), Color3.fromRGB(255, 150, 40))
		nameFill.Rotation = if offer.id == "starter" then 0 else 90
		nameFill.Parent = name
		-- [item] + [item] + [item]
		local value = 0
		for i, item in offer.contents or {} do
			local x = 20 + (i - 1) * 180
			if i > 1 then
				local plus = text(row, "Plus", 60, WHITE, 4)
				plus.Position = UDim2.fromOffset(x - 42, 92)
				plus.Size = UDim2.fromOffset(40, 60)
				plus.Text = "+"
			end
			local holder = frame(row, "Item" .. i, UDim2.fromOffset(x, 58), UDim2.fromOffset(134, 120))
			holder.BackgroundTransparency = 1
			local caption = text(row, "Caption" .. i, 24, WHITE, 3)
			caption.Position = UDim2.fromOffset(x - 10, 180)
			caption.Size = UDim2.fromOffset(154, 30)
			local image
			if item.skin then
				local skin = skinById(item.skin)
				value += if skin then skin.price else 0
				image = if ShopArt.Has(item.skin)
					then ShopArt.Image(holder, item.skin)
					else MenuTile.Icon(holder, "chair")
				caption.Text = if skin then string.upper(skin.name) else "CHAIR"
			elseif item.title then
				image = MenuTile.Icon(holder, "book")
				caption.Text = titleName(item.title)
				caption.TextColor3 = Color3.fromRGB(120, 230, 255)
			else
				value += item.cash or 0
				image = RewardArt.Image(holder, "cash")
				caption.Text = "$" .. withCommas(item.cash or 0)
				caption.TextColor3 = LIME
			end
			image.Size = UDim2.fromScale(1, 1)
			image.ZIndex = 2
		end
		-- Tag + price on the right.
		local tag = text(row, "Tag", 32, Color3.fromRGB(255, 226, 60), 3)
		tag.AnchorPoint = Vector2.new(1, 0)
		tag.Position = UDim2.new(1, -18, 0, 66)
		tag.Size = UDim2.fromOffset(220, 44)
		tag.Rotation = -8
		tag.RichText = true
		if offer.tag == "value" and value > offer.price then
			tag.Text = "<s>$" .. withCommas(value) .. "</s> VALUE"
		else
			tag.Text = if offer.tag and offer.tag ~= "value" then offer.tag else ""
		end
		local price = priceButton(row, function()
			callbacks.onBuy(offer.id)
		end)
		price.button.hitbox.AnchorPoint = Vector2.new(1, 1)
		price.button.hitbox.Position = UDim2.new(1, -18, 1, -16)
		offerCards[offer.id] = { frame = row, outline = outline, price = price, owned = false }
	end

	-- ============================================================ CHAIR SKINS
	sections.skins = section(list, 200, "CHAIR SKINS")
	local skinList: { Card } = {}
	for _, skin in Catalog.Skins do
		local benefit = if skin.price == 0
			then "THE CLASSIC SEAT"
			elseif skin.price >= 180 then "EPIC CHAIR SKIN"
			else "RARE CHAIR SKIN"
		local item = card(
			list,
			skin.name .. " Chair",
			{ Color3.fromRGB(96, 100, 232), Color3.fromRGB(64, 36, 170) },
			benefit,
			function()
				callbacks.onBuy(skin.id)
			end
		)
		chairs.Add(ChairPreview.new(item.art, skin.id)) -- live 3D preview of our chair
		table.insert(bursts, item.burst)
		table.insert(skinList, item)
		skinCards[skin.id] = { card = item, owned = false, equipped = false }
	end
	cardRows(list, 200, skinList)

	-- ============================================================ BOOSTS
	sections.boosts = section(list, 300, "BOOSTS")
	local boostList: { Card } = {}
	for _, offer in Catalog.Offers do
		if offer.kind ~= "boost" then
			continue
		end
		local item = card(
			list,
			offer.name,
			{ Color3.fromRGB(110, 80, 230), Color3.fromRGB(60, 30, 160) },
			offer.description,
			function()
				callbacks.onBuy(offer.id)
			end
		)
		local art = offer.art or "badge2x"
		local image = if ShopArt.Has(art) then ShopArt.Image(item.art, art) else OfferSlot.Image(item.art, art)
		image.Size = UDim2.fromScale(1, 1)
		image.ZIndex = 2
		table.insert(bursts, item.burst)
		table.insert(boostList, item)
		offerCards[offer.id] = { frame = item.frame, outline = item.outline, price = item.price, owned = false }
	end
	cardRows(list, 300, boostList)

	-- ============================================================ MATCH TOOLS
	sections.tools = section(list, 400, "MATCH TOOLS")
	local toolCard = card(
		list,
		"Match Tool Credit",
		{ Color3.fromRGB(150, 80, 240), Color3.fromRGB(84, 30, 170) },
		"Use paid match actions",
		callbacks.onBuyTool
	)
	local toolArt = ShopArt.Image(toolCard.art, "toolcredit")
	toolArt.Size = UDim2.fromScale(1, 1)
	toolArt.ZIndex = 2
	table.insert(bursts, toolCard.burst)
	cardRows(list, 400, { toolCard })

	-- ============================================================ CASH PACKS
	local packSection = section(list, 500, "CASH PACKS")
	sections.packs = packSection
	local packList: { Card } = {}
	for _, pack in Catalog.CashPacks do
		local productId = Tools.CashPackProductIds[pack.id] or 0
		if productId <= 0 and not RunService:IsStudio() then
			continue -- not on sale until its developer product exists
		end
		local item = card(
			list,
			pack.name,
			{ Color3.fromRGB(80, 210, 100), Color3.fromRGB(26, 130, 56) },
			"+$" .. withCommas(pack.cash) .. " CASH",
			function()
				callbacks.onBuyPack(pack.id)
			end
		)
		item.benefit.TextColor3 = LIME
		local image = RewardArt.Image(item.art, pack.art)
		image.Size = UDim2.fromScale(1, 1)
		image.ZIndex = 2
		item.price.SetPrice(tostring(pack.robux), "robux", true)
		if pack.tag then
			local ribbon = text(item.frame, "Ribbon", 26, WHITE, 3)
			ribbon.AnchorPoint = Vector2.new(1, 0)
			ribbon.Position = UDim2.new(1, -8, 0, 6)
			ribbon.Size = UDim2.fromOffset(180, 32)
			ribbon.Rotation = -8
			ribbon.Text = pack.tag
			ribbon.ZIndex = 6
			local rainbow = Instance.new("UIGradient")
			rainbow.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
				ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 220, 60)),
				ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 230, 120)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 160, 255)),
			})
			rainbow.Parent = ribbon
		end
		table.insert(bursts, item.burst)
		table.insert(packList, item)
	end
	packSection.Visible = #packList > 0
	cardRows(list, 500, packList)

	-- ============================================================ state
	local function render(animate: boolean)
		local p = lastState.profile
		if not p then
			return
		end
		local cash = p.cash or 0
		for _, offer in Catalog.Offers do
			local entry = offerCards[offer.id]
			if not entry then
				continue
			end
			local owned = (p.offers and p.offers[offer.id]) or (p.boosts and p.boosts[offer.id]) or false
			if owned then
				entry.price.SetState(if offer.kind == "boost" then "ACTIVE" else "OWNED", GREY, false)
			else
				entry.price.SetPrice("$" .. withCommas(offer.price), "coin", cash >= offer.price)
			end
			if animate and owned and not entry.owned then
				entry.price.Pop()
			end
			entry.owned = owned
		end
		for _, skin in Catalog.Skins do
			local entry = skinCards[skin.id]
			local owned = p.skins and p.skins[skin.id] == true
			local equipped = p.skin == skin.id
			local price = entry.card.price
			if equipped then
				price.SetState("EQUIPPED", GREY, false)
			elseif owned then
				price.SetState("EQUIP", EQUIP_COLORS, true)
			else
				price.SetPrice("$" .. withCommas(skin.price), "coin", cash >= skin.price)
			end
			if animate and ((owned and not entry.owned) or (equipped and not entry.equipped)) then
				price.Pop()
			end
			entry.owned, entry.equipped = owned, equipped
		end
		local credits = (game:GetService("Players").LocalPlayer:GetAttribute("MatchToolCredits") or 0) :: number
		toolCard.benefit.Text = string.format("USE PAID MATCH ACTIONS\n%d OWNED", credits)
		toolCard.price.SetPrice("BUY", "robux", true)
	end

	-- Slow turns: ray bursts and chair previews (off with reduced effects).
	local function startMotion()
		for _, t in spins do
			t:Cancel()
		end
		table.clear(spins)
		chairs.Start()
		if reduced() then
			for _, b in bursts do
				b.Rotation = 0
			end
			return
		end
		for _, b in bursts do
			PopupKit.spin(b, spins)
		end
	end
	local function stopMotion()
		for _, t in spins do
			t:Cancel()
		end
		table.clear(spins)
		chairs.Stop()
	end

	local function fitToScreen()
		local size = root.AbsoluteSize
		if size.X < 1 then
			return
		end
		local share = if size.X > 1000 then 0.72 else 0.95
		local scale = math.clamp(size.X * share / WIDTH, 0.5, 1.6)
		popup.Size = UDim2.fromOffset(WIDTH, math.min(size.Y * 0.94 / scale, 660))
		fit.Scale = scale * pop
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToScreen)

	-- Highlight a focused card: a yellow outline that pulses once.
	local focused: UIStroke? = nil
	local focusColor = NAVY
	local function clearFocus()
		if focused then
			focused.Color = focusColor
			focused = nil
		end
	end
	local function scrollTo(target: GuiObject)
		task.defer(function()
			task.wait() -- let the automatic canvas size settle
			if target.Parent then
				-- Screen pixels back to the list's own (unscaled) canvas units.
				local y = (target.AbsolutePosition.Y - list.AbsolutePosition.Y) / fit.Scale + list.CanvasPosition.Y
				list.CanvasPosition = Vector2.new(0, math.max(0, y - 8))
			end
		end)
	end

	local popMotion: Tween? = nil
	local view = {} :: View
	view.root = root

	function view.Open(state: { [string]: any }, focus: Focus?)
		local entering = not open
		lastState = state
		open = true
		root.Visible = true
		render(false)
		if entering then
			list.CanvasPosition = Vector2.zero -- open at the top unless focused
			startMotion()
			if popMotion then
				popMotion:Cancel()
			end
			if reduced() then
				pop = 1
				fitToScreen()
			else
				-- Pop from ~60 % to full in ~0.2 s with a slight Back overshoot.
				local driver = Instance.new("NumberValue")
				driver.Value = 0.6
				driver.Changed:Connect(function(value)
					pop = value
					fitToScreen()
				end)
				pop = 0.6
				fitToScreen()
				popMotion = tween(driver, 0.2, { Value = 1 }, Enum.EasingStyle.Back)
				popMotion.Completed:Connect(function()
					driver:Destroy()
				end)
			end
		end
		clearFocus()
		if focus and focus.offer and offerCards[focus.offer] then
			local entry = offerCards[focus.offer]
			focused, focusColor = entry.outline, entry.outline.Color
			entry.outline.Color = C.yellow
			if not reduced() then
				local base = entry.outline.Thickness
				local t = TweenService:Create(
					entry.outline,
					TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true),
					{ Thickness = base + 4 }
				)
				t:Play()
			end
			scrollTo(entry.frame)
		elseif focus and focus.section and sections[focus.section] then
			scrollTo(sections[focus.section])
		end
	end

	function view.Update(state: { [string]: any })
		lastState = state
		if open then
			render(true) -- confirmed purchases pop their button
		end
	end

	function view.Close()
		if not open then
			return
		end
		open = false
		stopMotion()
		clearFocus()
		if popMotion then
			popMotion:Cancel()
		end
		pop = 1
		root.Visible = false -- gone on the next frame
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

return ShopView
