--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FreeRetries = require(ReplicatedStorage.Shared.FreeRetries)
local ToolRules = require(ReplicatedStorage.Shared.MatchTools)
local PopupKit = require(script.Parent.PopupKit)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

type Kind = ToolRules.PaidAuctionKind
local AuctionActions = {}
local C = Style.Colors
local WHITE = C.white
local RED = Color3.fromHex("FF6570")
local GREY_FILL = ColorSequence.new(Color3.fromHex("ACB0AD"), Color3.fromHex("636967"))
local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromHex("FF5A3C")),
	ColorSequenceKeypoint.new(0.18, Color3.fromHex("FFB02E")),
	ColorSequenceKeypoint.new(0.38, Color3.fromHex("FFE83A")),
	ColorSequenceKeypoint.new(0.55, Color3.fromHex("5BD66B")),
	ColorSequenceKeypoint.new(0.75, Color3.fromHex("4FA3FF")),
	ColorSequenceKeypoint.new(1, Color3.fromHex("9B4DFF")),
})

export type Callbacks = {
	onBid: (number) -> (),
	onPass: () -> (),
	onPick: (Kind) -> (),
}
export type View = {
	root: Frame,
	Layout: (viewport: Vector2, sideInset: number, bottomInset: number) -> number,
	ShowBidding: (highestBid: number, maxBid: number, canBid: boolean, animate: boolean) -> (),
	Lock: () -> (),
	SetPaidAction: (mode: Kind?, swapReason: string?, stealReason: string?) -> (),
	SetTutorial: (boolean, string?) -> (),
}
type Mode = "active" | "disabled" | "unaffordable"
type Button = { hitbox: TextButton, visual: Frame, label: TextLabel, SetMode: (Mode) -> () }
type Bid = { button: Button, increment: number, price: TextLabel, scale: UIScale, motion: Tween? }

local function makeButton(
	parent: Frame,
	name: string,
	text: string,
	colors: { Color3 },
	ink: Color3,
	onActivate: () -> (),
	big: boolean,
	rainbow: boolean?
): Button
	local button = PopupKit.chunky(parent, name, text, colors, if big then 43 else 31, {
		scale = if big then 1.08 else 1.09,
		tilt = if big then -2 else 0,
		seconds = 0.08,
		pressSeconds = 0.1,
		preferredInput = true,
	}, onActivate)
	local visual, caption = button.visual, button.label
	local face = visual:FindFirstChildOfClass("UIGradient") :: UIGradient
	local corner = visual:FindFirstChildOfClass("UICorner") :: UICorner
	local gloss = visual:FindFirstChild("Gloss") :: Frame
	local textStroke = caption:FindFirstChildOfClass("UIStroke") :: UIStroke
	corner.CornerRadius = UDim.new(0, 4)
	button.outline.Thickness = 2
	textStroke.Thickness = if big then 3 else 2.5
	gloss.Position = UDim2.fromOffset(2, 2)
	gloss.Size = UDim2.new(1, -4, 0.48, 0)
	local bevel = PopupKit.stroke(visual, 1.5, colors[1]:Lerp(WHITE, 0.62))
	bevel.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	bevel.Transparency = 0.28

	local glow: Frame? = nil
	if rainbow then
		face.Rotation = 0
		glow = Theme.MakeFrame(visual, "CenterGlow", WHITE, 4)
		glow.Position = UDim2.fromOffset(2, 2)
		glow.Size = UDim2.new(1, -4, 1, -4)
		glow.ZIndex = 2
		local highlight = Instance.new("UIGradient")
		highlight.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.24, 0.96),
			NumberSequenceKeypoint.new(0.5, 0.5),
			NumberSequenceKeypoint.new(0.78, 0.96),
			NumberSequenceKeypoint.new(1, 1),
		})
		highlight.Parent = glow
	end

	local previous: Mode? = nil
	return {
		hitbox = button.hitbox,
		visual = visual,
		label = caption,
		SetMode = function(mode: Mode)
			if previous == mode then
				return
			end
			previous = mode
			local active = mode == "active"
			button.SetEnabled(active)
			face.Color = if active
				then (if rainbow then RAINBOW else ColorSequence.new(colors[1], colors[2]))
				else GREY_FILL
			visual.BackgroundTransparency = if active then 0 else 0.55
			button.outline.Color = if active then ink else C.navy
			button.outline.Transparency = if active then 0 else 0.55
			bevel.Transparency = if active then 0.28 else 0.8
			gloss.BackgroundTransparency = if active then 0.8 else 0.94
			caption.TextColor3 = if mode == "unaffordable" then RED else WHITE
			caption.TextTransparency = if active or mode == "unaffordable" then 0 else 0.48
			textStroke.Color = if mode == "unaffordable" then Color3.fromHex("511828") elseif active then ink else C.navy
			textStroke.Transparency = if active or mode == "unaffordable" then 0 else 0.58
			if glow then
				glow.Visible = active
			end
		end,
	}
end

function AuctionActions.new(parent: Instance, callbacks: Callbacks): View
	local root = Theme.MakeFrame(parent, "Actions", nil, 0)
	local bids: { Bid } = {}
	local lime = { Color3.fromHex("B8FF2E"), Color3.fromHex("6FD400") }
	for i, increment in Config.BidIncrements do
		local button = makeButton(
			root,
			"Bid" .. increment,
			"+" .. increment .. "M",
			lime,
			Color3.fromHex("2E6B00"),
			function()
				callbacks.onBid(increment)
			end,
			false
		)
		local price = PopupKit.text(button.hitbox, "NextBid" .. increment, 19, WHITE, 2.5)
		local stroke = price:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = Color3.fromHex("130F17")
		local scale = Instance.new("UIScale")
		scale.Parent = price
		bids[i] = { button = button, increment = increment, price = price, scale = scale }
	end
	local pass = makeButton(
		root,
		"Pass",
		"PASS",
		{ Color3.fromHex("FF4D5E"), Color3.fromHex("D11F33") },
		Color3.fromHex("6E0A16"),
		callbacks.onPass,
		true
	)
	local mode: Kind? = nil
	local locked = true
	local reasons: { [Kind]: string? } = {}
	local lastBid, lastMaxBid, lastCanBid = 0, 0, false
	local function unavailable(kind: Kind): string?
		return if mode == kind
			then nil
			elseif mode then "Close the current selection first."
			elseif locked then "Wait for an open auction lot."
			else reasons[kind]
	end
	local function makePaidButton(kind: Kind, colors: { Color3 }, ink: Color3, price: number): (Button, () -> ())
		local title = string.upper(kind)
		local button = makeButton(root, kind, title, colors, ink, function()
			if not unavailable(kind) then
				callbacks.onPick(kind)
			end
		end, true, kind == "steal")
		button.label.Position = UDim2.fromScale(0.5, 0.59)
		button.label.Size = UDim2.new(1, -12, 0.62, 0)
		local fee = PopupKit.text(button.visual, "Price", 12, WHITE, 1)
		fee.AnchorPoint = Vector2.new(1, 0)
		fee.Position = UDim2.new(1, -3, 0, 3)
		fee.Size = UDim2.fromOffset(35, 13)
		fee.Text = "R$" .. price
		local tip = Style.Text(button.hitbox, "UnavailableReason", 15, WHITE, Style.LabelFont)
		tip.AnchorPoint = Vector2.new(1, 1)
		tip.Position = UDim2.new(1, 0, 0, -5)
		tip.Size = UDim2.fromOffset(216, 39)
		tip.BackgroundColor3, tip.BackgroundTransparency = C.navy, 0.12
		tip.TextWrapped = true
		tip.Visible = false
		tip.ZIndex = 8
		Theme.AddCorner(tip, 6)
		local tipVersion = 0
		local function showTip()
			local reason = unavailable(kind)
			tip.Visible = reason ~= nil
			tip.Text = reason or ""
		end
		local function hideTip()
			tip.Visible = false
		end
		button.hitbox.MouseEnter:Connect(showTip)
		button.hitbox.SelectionGained:Connect(showTip)
		button.hitbox.MouseLeave:Connect(hideTip)
		button.hitbox.SelectionLost:Connect(hideTip)
		button.hitbox.Activated:Connect(function()
			if unavailable(kind) then
				showTip()
				tipVersion += 1
				local current = tipVersion
				task.delay(2, function()
					if current == tipVersion then
						hideTip()
					end
				end)
			end
		end)
		return button,
			function()
				button.SetMode(if unavailable(kind) then "disabled" else "active")
				-- Keep unavailable buttons interactive so touch and gamepad can read the reason.
				button.hitbox.Interactable = true
				button.hitbox.Selectable = true
				button.label.Text = if mode == kind then "CANCEL" else title
				fee.Visible = mode ~= kind
				-- A saved free retry (from a purchase that couldn't apply) pays for the next use.
				fee.Text = if FreeRetries.Count(Players.LocalPlayer, kind) > 0 then "FREE" else "R$" .. price
				if tip.Visible then
					showTip()
				end
			end
	end
	local steal, renderSteal = makePaidButton(
		"steal",
		{ Color3.fromHex("FF5A3C"), Color3.fromHex("9B4DFF") },
		Color3.fromHex("3A1466"),
		ToolRules.StealPrice
	)
	local swap, renderSwap =
		makePaidButton("swap", { Color3.fromHex("4FA3FF"), Color3.fromHex("1F5FD6") }, C.navy, ToolRules.SwapPrice)
	local tools = { pass, steal, swap }
	local function renderPaid()
		renderSteal()
		renderSwap()
		root.ZIndex = if mode then 19 else 1
	end

	local view = {} :: View
	local tutorialWait: string? = nil
	function view.SetTutorial(enabled: boolean, waitFor: string?)
		tutorialWait = if enabled then waitFor else nil
		steal.hitbox.Visible = not enabled
		swap.hitbox.Visible = not enabled
	end
	view.root = root
	function view.Layout(v: Vector2, sideInset: number, bottomInset: number): number
		local short = v.Y < 420
		local split = v.X < 900 or short
		local bidH = if split then 44 else 46
		local faceH = if short then 32 else bidH
		local priceH = if short then 12 elseif split then 15 else 19
		local toolH = if split then 49 else 68
		local bidRows = if split then 2 else 1
		-- On short screens the price shares the fixed 44 px hitbox under the smaller face.
		local bidPitch = math.max(bidH, faceH + priceH) + (if split then 2 else 0)
		local toolsY = bidPitch * bidRows + (if split then 3 else 9)
		local height = toolsY + toolH
		local width = math.max(1, math.min(v.X * 0.9, v.X - 2 * sideInset))
		local top = v.Y - bottomInset - height
		Theme.SetRect(root, (v.X - width) / 2, top, width, height)
		local columns = if split then 3 else #bids
		local pitch = width / columns
		local buttonW = math.min(pitch - 6, math.max(44, pitch * (if split then 0.82 else 0.76)))
		for i, bid in bids do
			local row = (i - 1) // columns
			local count = math.min(columns, #bids - row * columns)
			local x = (width - count * pitch) / 2 + ((i - 1) % columns) * pitch + (pitch - buttonW) / 2
			local y = row * bidPitch
			Theme.SetRect(bid.button.hitbox, x, y, buttonW, bidH)
			bid.button.visual.Position = UDim2.new(0.5, 0, 0, faceH / 2)
			bid.button.visual.Size = UDim2.new(1, 0, 0, faceH)
			Theme.SetRect(bid.price, 0, faceH, buttonW, priceH)
		end
		local toolW = math.min(width / 3 - 10, buttonW * (if split then 1.12 else 1.4))
		local gap = math.min(toolW * 0.32, (width - toolW * 3) / 2)
		local start = (width - 3 * toolW - 2 * gap) / 2
		for i, tool in tools do
			Theme.SetRect(tool.hitbox, start + (i - 1) * (toolW + gap), toolsY, toolW, toolH)
		end
		return top
	end

	function view.ShowBidding(highestBid: number, maxBid: number, canBid: boolean, animate: boolean)
		locked = false
		lastBid, lastMaxBid, lastCanBid = highestBid, maxBid, canBid
		canBid = canBid and mode == nil
		pass.SetMode(
			if canBid and (tutorialWait == nil or tutorialWait == "" or tutorialWait == "pass")
				then "active"
				else "disabled"
		)
		renderPaid()
		for _, bid in bids do
			local price = highestBid + bid.increment
			local affordable = price <= maxBid
			local display = Theme.FormatMoney(price)
			local changed = bid.price.Text ~= display
			local guided = tutorialWait == nil or tutorialWait == "" or tutorialWait == "bid:" .. bid.increment
			bid.button.SetMode(
				if not canBid or not guided then "disabled" elseif affordable then "active" else "unaffordable"
			)
			bid.price.Visible = canBid
			bid.price.Text = display
			bid.price.TextColor3 = if affordable then WHITE else RED
			if changed and canBid and animate and not PopupKit.reduced() then
				if bid.motion then
					bid.motion:Cancel()
				end
				bid.scale.Scale = 1.1
				bid.motion = PopupKit.tween(bid.scale, 0.12, { Scale = 1 })
			elseif not canBid then
				if bid.motion then
					bid.motion:Cancel()
					bid.motion = nil
				end
				bid.scale.Scale = 1
			end
		end
	end

	function view.Lock()
		locked = true
		for _, tool in tools do
			tool.SetMode("disabled")
		end
		renderPaid()
		for _, bid in bids do
			bid.button.SetMode("disabled")
			bid.price.Visible = false
			if bid.motion then
				bid.motion:Cancel()
				bid.motion = nil
			end
			bid.scale.Scale = 1
		end
	end
	function view.SetPaidAction(nextMode: Kind?, swapReason: string?, stealReason: string?)
		mode = nextMode
		reasons.swap, reasons.steal = swapReason, stealReason
		if locked then
			renderPaid()
		else
			view.ShowBidding(lastBid, lastMaxBid, lastCanBid, false)
		end
	end
	view.Lock()
	FreeRetries.Changed(Players.LocalPlayer):Connect(renderPaid)
	return view
end

return AuctionActions
