--!strict
-- A lobby offer on the right rail (Starter Pack, and the rotating featured offer).
--
-- No tile behind it: big illustrated art, the live price above, a bold label below, and a
-- coloured glow on its own layer that pulses and slowly turns. Like MenuTile, the hitbox
-- is fixed and an inner Visual does the motion: a small bounce on hover, a quick press on
-- touch or click. Show() swaps the offer: the outgoing art shrinks away, then the art,
-- label, price and click target change together and the new offer pops in.
local TweenService = game:GetService("TweenService")

local Style = require(script.Parent.Style)

local C = Style.Colors

-- Offer art atlas (source: assets/ui/offer-icons.blend, built by assets/ui/offer_icons.py):
-- 3 x 2 cells of 256 px; the last cell is the white glow layer.
local ATLAS = "rbxassetid://131462996962337"
local CELL = 256
local ART: { [string]: Vector2 } = {
	starter = Vector2.new(0, 0),
	flame = Vector2.new(1, 0),
	crown = Vector2.new(2, 0),
	trophy = Vector2.new(0, 1),
	cash = Vector2.new(1, 1),
	glow = Vector2.new(2, 1), -- white ray burst; tint with ImageColor3
}
local GLOW_CELL = Vector2.new(2, 1)

export type Entry = { id: string, label: string, price: string, art: string, glow: Color3 }
export type Slot = {
	hitbox: TextButton,
	SetVisualEdge: (number?) -> (),
	Show: (entry: Entry, animate: boolean) -> (),
	Current: () -> Entry?,
	Busy: () -> boolean, -- hovered, focused or pressed: don't rotate now
}

local OfferSlot = {}

local function tween(
	item: Instance,
	seconds: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local t = TweenService:Create(
		item,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function cell(image: ImageLabel, at: Vector2)
	image.ImageRectOffset = at * CELL
	image.ImageRectSize = Vector2.new(CELL, CELL)
end

function OfferSlot.Image(parent: Instance, key: string): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = "OfferArt"
	image.BackgroundTransparency = 1
	image.Image = ATLAS
	image.ScaleType = Enum.ScaleType.Fit
	cell(image, ART[key] or ART.starter)
	image.Parent = parent
	return image
end

function OfferSlot.new(parent: Instance, name: string, onActivate: (offerId: string) -> ()): Slot
	local hitbox = Instance.new("TextButton")
	hitbox.Name = name
	hitbox.Text = ""
	hitbox.AutoButtonColor = false
	hitbox.BackgroundTransparency = 1
	hitbox.BorderSizePixel = 0
	hitbox.Parent = parent

	local visual = Instance.new("Frame")
	visual.Name = "Visual"
	visual.BackgroundTransparency = 1
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.Position = UDim2.fromScale(0.5, 0.5)
	visual.Size = UDim2.fromScale(1, 1)
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	visual.Parent = hitbox

	-- Glow layer: tinted per offer, pulses and turns on its own.
	local glow = Instance.new("ImageLabel")
	glow.Name = "Glow"
	glow.BackgroundTransparency = 1
	glow.Image = ATLAS
	cell(glow, GLOW_CELL)
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.48)
	glow.Size = UDim2.fromScale(1.45, 1.45)
	glow.ImageTransparency = 0.25
	glow.ZIndex = 1
	glow.Parent = visual
	local glowScale = Instance.new("UIScale")
	glowScale.Scale = 0.92
	glowScale.Parent = glow
	TweenService:Create(
		glowScale,
		TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.08 }
	):Play()
	TweenService:Create(
		glow,
		TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ ImageTransparency = 0.5 }
	):Play()
	TweenService
		:Create(glow, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
		:Play()

	-- Art (in its own holder so the swap can shrink and spin it without touching the rest).
	local holder = Instance.new("Frame")
	holder.Name = "ArtHolder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.48)
	holder.Size = UDim2.fromScale(1.05, 1.05)
	holder.ZIndex = 2
	local artScale = Instance.new("UIScale")
	artScale.Parent = holder
	holder.Parent = visual
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Image = ATLAS
	art.ScaleType = Enum.ScaleType.Fit
	art.Size = UDim2.fromScale(1, 1)
	art.ZIndex = 2
	art.Parent = holder

	local price = Style.Text(visual, "Price", 30, C.yellow)
	price.AnchorPoint = Vector2.new(1, 0)
	price.Position = UDim2.fromScale(1.02, -0.04)
	price.Size = UDim2.fromScale(0.75, 0.24)
	price.TextXAlignment = Enum.TextXAlignment.Right
	price.ZIndex = 4
	local label = Style.Text(visual, "Label", 28, C.white)
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 1.04)
	label.Size = UDim2.fromScale(1.1, 0.28)
	label.ZIndex = 4

	local current: Entry? = nil
	local hovered, focused, pressed = false, false, false
	local scaleTween: Tween? = nil
	local function setScale(t: Tween)
		if scaleTween then
			scaleTween:Cancel()
		end
		scaleTween = t
	end

	local function apply(entry: Entry)
		current = entry
		cell(art, ART[entry.art] or ART.starter)
		glow.ImageColor3 = entry.glow
		price.Text = entry.price
		label.Text = string.upper(entry.label)
		hitbox:SetAttribute("OfferId", entry.id)
	end

	local swapId = 0
	local function show(entry: Entry, animate: boolean)
		if current and current.id == entry.id then
			apply(entry) -- same offer: refresh price/label only
			return
		end
		swapId += 1
		local myId = swapId
		if not animate or not current then
			apply(entry)
			artScale.Scale = 0.6
			tween(artScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			return
		end
		-- Outgoing art shrinks and spins away; then everything changes at once and pops in.
		local out = tween(artScale, 0.16, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		tween(holder, 0.16, { Rotation = 25 })
		out.Completed:Connect(function()
			if myId ~= swapId then
				return
			end
			apply(entry)
			holder.Rotation = -25
			tween(holder, 0.32, { Rotation = 0 }, Enum.EasingStyle.Back)
			tween(artScale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
			Style.Pop(label)
			Style.Pop(price)
		end)
	end

	hitbox.MouseEnter:Connect(function()
		hovered = true
		setScale(tween(scale, 0.22, { Scale = 1.08 }, Enum.EasingStyle.Back))
	end)
	hitbox.MouseLeave:Connect(function()
		hovered = false
		setScale(tween(scale, 0.2, { Scale = 1 }))
	end)
	hitbox.SelectionGained:Connect(function()
		focused = true
	end)
	hitbox.SelectionLost:Connect(function()
		focused = false
	end)
	hitbox.MouseButton1Down:Connect(function()
		pressed = true
	end)
	hitbox.MouseButton1Up:Connect(function()
		pressed = false
	end)
	hitbox.Activated:Connect(function(input: InputObject)
		pressed = false
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if touch then
			hovered = false
		end
		local rest = if hovered then 1.08 else 1
		local press = tween(scale, 0.07, { Scale = rest * 0.9 })
		setScale(press)
		press.Completed:Connect(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed and scaleTween == press then
				setScale(tween(scale, 0.22, { Scale = rest }, Enum.EasingStyle.Back))
			end
		end)
		-- The offer whose art is on screen right now (the target changes with the art).
		if current then
			onActivate(current.id)
		end
	end)

	return {
		hitbox = hitbox,
		SetVisualEdge = function(edge: number?)
			visual.Position = if edge then UDim2.new(0.5, 0, 0, edge / 2) else UDim2.fromScale(0.5, 0.5)
			visual.Size = if edge then UDim2.fromOffset(edge, edge) else UDim2.fromScale(1, 1)
		end,
		Show = show,
		Current = function()
			return current
		end,
		Busy = function()
			return hovered or focused or pressed
		end,
	}
end

return OfferSlot
