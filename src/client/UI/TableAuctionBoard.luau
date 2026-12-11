--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BotAvatar = require(ReplicatedStorage.Shared.BotAvatar)
local Config = require(ReplicatedStorage.Shared.Config)
local TableSpectate = require(ReplicatedStorage.Shared.TableSpectate)
local PopupKit = require(script.Parent.PopupKit)
local RarityCard = require(script.Parent.RarityCard)
local Theme = require(script.Parent.Theme)

local FLAME_ASSET = "rbxassetid://88945617067452"
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.fromHex("080910")
local GREEN = Color3.fromHex("5BE35B")
local YELLOW = Color3.fromHex("FFD21F")
local CARD_AT = UDim2.fromScale(0.5, 0.39)
local BOARD_HEIGHT = 7.5
local TEXT_FADE_START = 50
local TEXT_FADE_END = 60
local BOARD_RANGE = 80
local SOLD_HOLD = 0.8
local MIN_BID = math.min(table.unpack(Config.BidIncrements))

type LotView = {
	root: CanvasGroup,
	stamp: TextLabel,
	winner: TextLabel,
	leaving: boolean,
}
type SeatTag = { billboard: BillboardGui, budget: TextLabel, won: TextLabel }
export type View = { Update: (TableSpectate.Auction, number) -> (), Destroy: () -> () }

local TableAuctionBoard = {}

local function rect(item: GuiObject, x: number, y: number, width: number, height: number)
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(width, height)
end

local function label(parent: Instance, name: string, color: Color3, thickness: number): TextLabel
	local text = Theme.MakeLabel(parent, name, Theme.DisplayFont, color, 90)
	local stroke = Theme.AddStroke(text, thickness, BLACK)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	return text
end

local function scaleOf(parent: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = parent
	return scale
end

local function billboard(name: string, size: UDim2, distance: number): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = size
	gui.MaxDistance = distance
	gui.DistanceLowerLimit = 8
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
end

local function displayName(name: string): string
	local cut = utf8.offset(name, 19)
	return if cut then string.sub(name, 1, cut - 1) .. "…" else name
end

local function seatTargets(model: Model, seats: { TableSpectate.AuctionSeat }): { [number]: BasePart }
	local liveSeats: { [number]: Seat } = {}
	local vacant: { Seat } = {}
	for _, seat in model:GetChildren() do
		if seat:IsA("Seat") then
			local occupant = seat.Occupant
			local character = occupant and occupant.Parent
			local user = if character and character:IsA("Model") then Players:GetPlayerFromCharacter(character) else nil
			if user then
				liveSeats[user.UserId] = seat
			else
				table.insert(vacant, seat)
			end
		end
	end
	table.sort(vacant, function(a, b)
		return a.Name < b.Name
	end)
	local targets: { [number]: BasePart } = {}
	for _, seat in seats do
		local live = liveSeats[seat.userId]
		if seat.userId <= 0 then
			local bot = model:FindFirstChild("PracticeBot")
			local head = bot and bot:FindFirstChild("Head", true)
			if head and head:IsA("BasePart") then
				targets[seat.userId] = head
				continue
			end
		end
		if live then
			local occupant = live.Occupant
			local head = occupant and occupant.Parent and occupant.Parent:FindFirstChild("Head")
			targets[seat.userId] = if head and head:IsA("BasePart") then head else live
		elseif seat.userId ~= 0 then
			local user = Players:GetPlayerByUserId(seat.userId)
			local character = user and user.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local part = humanoid and humanoid.SeatPart
			-- The Seat's Occupant may stream in a frame after the character.
			if part and part:IsA("Seat") and part.Parent == model then
				local head = character and character:FindFirstChild("Head")
				targets[seat.userId] = if head and head:IsA("BasePart") then head else part
				local index = table.find(vacant, part)
				if index then
					table.remove(vacant, index)
				end
			end
		end
	end
	for _, seat in seats do
		if not targets[seat.userId] then
			targets[seat.userId] = table.remove(vacant, 1)
		end
	end
	return targets
end

function TableAuctionBoard.InView(anchor: Attachment): boolean
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	local origin = anchor.WorldPosition
	if (camera.CFrame.Position - origin).Magnitude > BOARD_RANGE then
		return false
	end
	local base = camera:WorldToViewportPoint(origin)
	local card = camera:WorldToViewportPoint(origin + Vector3.new(0, BOARD_HEIGHT, 0))
	local size = camera.ViewportSize
	local margin = math.min(size.X, size.Y) * 0.18
	return card.Z > 0
		and base.Z > 0
		and math.max(card.X, base.X) >= -margin
		and math.min(card.X, base.X) <= size.X + margin
		and math.max(card.Y, base.Y) >= -margin
		and math.min(card.Y, base.Y) <= size.Y + margin
end

function TableAuctionBoard.new(model: Model, anchor: Attachment, playerGui: PlayerGui): View
	local extents = model:GetExtentsSize()
	local cardEdge = math.clamp(math.max(extents.X, extents.Z) / 3, 2.7, 4)
	local worldHeight = cardEdge / 0.62
	local gui = billboard("SpectatorAuction", UDim2.new(cardEdge * 1.65, 75, worldHeight, 30), BOARD_RANGE)
	gui.Adornee = anchor
	gui.StudsOffsetWorldSpace = Vector3.new(0, BOARD_HEIGHT, 0)
	gui.Parent = playerGui
	gui:AddTag("ArenaBillboard")

	local float = Theme.MakeFrame(gui, "FloatingCard", nil, 0)
	float.Size = UDim2.fromScale(1, 1)
	local row = Instance.new("CanvasGroup")
	row.Name = "Bids"
	row.BackgroundTransparency = 1
	rect(row, 0.015, 0.805, 0.97, 0.17)
	row.Parent = gui
	local line = Instance.new("UIListLayout")
	line.FillDirection = Enum.FillDirection.Horizontal
	line.HorizontalAlignment = Enum.HorizontalAlignment.Center
	line.VerticalAlignment = Enum.VerticalAlignment.Center
	line.SortOrder = Enum.SortOrder.LayoutOrder
	line.Padding = UDim.new(0, 4)
	line.Parent = row

	local timer = Theme.MakeFrame(row, "Timer", nil, 0)
	timer.Size = UDim2.fromScale(0.12, 0.98)
	local timerAspect = Instance.new("UIAspectRatioConstraint")
	timerAspect.AspectRatio = 1
	timerAspect.Parent = timer
	local flame = Instance.new("ImageLabel")
	flame.Name = "Flame"
	flame.BackgroundTransparency = 1
	flame.Image = FLAME_ASSET
	flame.AnchorPoint = Vector2.new(0.5, 0.5)
	rect(flame, 0.5, 0.5, 0.84, 0.84)
	flame.Parent = timer
	local flameScale = scaleOf(flame)
	local secondsLabel = label(timer, "Seconds", WHITE, 2)
	rect(secondsLabel, 0.07, 0.27, 0.86, 0.66)

	local amount = label(row, "Bid", GREEN, 2)
	local leader = label(row, "Leader", WHITE, 2)
	amount.LayoutOrder, leader.LayoutOrder = 1, 2
	for _, text in { amount, leader } do
		text.Size = UDim2.fromScale(0, 1)
		text.TextScaled = false
		text.AutomaticSize = Enum.AutomaticSize.X
	end
	local amountScale = scaleOf(amount)

	local tags: { [number]: SeatTag } = {}
	local targets: { [number]: BasePart } = {}
	local nextAnchorUpdate = -math.huge
	local previous: TableSpectate.Auction? = nil
	local current: LotView? = nil
	local flash: Tween? = nil
	local bob: Tween? = nil

	local function setBob(active: boolean)
		if active and not bob then
			local height = 0.2 / worldHeight
			float.Position = UDim2.fromScale(0, -height)
			bob = TweenService:Create(
				float,
				TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Position = UDim2.fromScale(0, height) }
			)
			bob:Play()
		elseif not active and bob then
			bob:Cancel()
			bob = nil
			float.Position = UDim2.fromScale(0, 0)
		end
	end

	local function resizeBid()
		local size = row.AbsoluteSize
		local length = (utf8.len(amount.Text .. leader.Text) or 20) + 2
		local fontSize = math.max(1, math.floor(math.min(size.Y * 0.63, (size.X - size.Y - 8) / (length * 0.59))))
		amount.TextSize, leader.TextSize = fontSize, fontSize
	end
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeBid)

	local function showSeat(seat: TableSpectate.AuctionSeat)
		local tag = tags[seat.userId]
		if not tag then
			local seatGui = billboard("AuctionSeat", UDim2.new(2.2, 45, 0.44, 13), 30)
			local budget = label(seatGui, "Budget", GREEN, 2)
			if seat.userId <= 0 then
				local head = Instance.new("ImageLabel")
				head.Name = "BotHead"
				head.BackgroundTransparency = 1
				head.SizeConstraint = Enum.SizeConstraint.RelativeYY
				head.ScaleType = Enum.ScaleType.Fit
				rect(head, 0.03, -0.07, 1.14, 1.14)
				head.Parent = seatGui
				BotAvatar.Apply(head, "focused")
				rect(budget, 0.24, 0, 0.34, 1)
			else
				rect(budget, 0.03, 0, 0.55, 1)
			end
			budget.TextXAlignment = Enum.TextXAlignment.Right
			local won = label(seatGui, "Won", WHITE, 2)
			rect(won, 0.62, 0, 0.36, 1)
			won.TextXAlignment = Enum.TextXAlignment.Left
			seatGui.Parent = playerGui
			seatGui:AddTag("ArenaBillboard")
			tag = { billboard = seatGui, budget = budget, won = won }
			tags[seat.userId] = tag
		end
		tag.budget.Text = if seat.budget == 0 then "$0" else `${seat.budget}M`
		tag.won.Text = `{seat.won}W`
	end

	local function anchorTags(state: TableSpectate.Auction)
		targets = seatTargets(model, state.seats)
		for userId, tag in tags do
			local target = targets[userId]
			tag.billboard.StudsOffsetWorldSpace =
				Vector3.new(0, if target and target.Name == "Head" then 1.85 else 3.2, 0)
			tag.billboard.Adornee = target
		end
	end

	local function leaveCard(view: LotView, target: UDim2, seconds: number)
		view.leaving = true
		local gone = PopupKit.tween(view.root, seconds, { GroupTransparency = 1, Position = target })
		gone.Completed:Once(function(playback)
			if playback == Enum.PlaybackState.Completed then
				if current == view then
					current = nil
				end
				view.root:Destroy()
			end
		end)
	end

	local function showCard(state: TableSpectate.Auction, animate: boolean)
		if current and not current.leaving then
			if animate then
				leaveCard(current, current.root.Position - UDim2.fromScale(0, 0.15), 0.2)
			else
				current.root:Destroy()
			end
		end
		local holder = Instance.new("CanvasGroup")
		holder.Name = "LotCard"
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.SizeConstraint = Enum.SizeConstraint.RelativeYY
		holder.Size = UDim2.fromScale(0.82, 0.82)
		holder.Position = CARD_AT
		holder.Parent = float
		local card = RarityCard.new(holder, state.card)
		card.root.AnchorPoint = Vector2.new(0.5, 0.5)
		rect(card.root, 0.5, 0.5, 0.75, 0.75)
		card.Play()
		local stamp = label(holder, "Sold", YELLOW, 4)
		rect(stamp, 0.04, 0.35, 0.92, 0.25)
		stamp.Text = "SOLD!"
		stamp.Rotation = -9
		stamp.ZIndex = 5
		stamp.Visible = false
		local winner = label(holder, "Winner", WHITE, 2)
		rect(winner, 0.03, 0.61, 0.94, 0.10)
		winner.ZIndex = 5
		winner.Visible = false
		current = { root = holder, stamp = stamp, winner = winner, leaving = false }
		if animate then
			holder.Position = CARD_AT - UDim2.fromScale(0, 0.18)
			local scale = scaleOf(holder)
			scale.Scale = 0.6
			PopupKit.tween(holder, 0.30, { Position = CARD_AT }, Enum.EasingStyle.Back)
			PopupKit.tween(scale, 0.30, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end

	local function saleTarget(userId: number, view: LotView): UDim2
		local camera = workspace.CurrentCamera
		local target = targets[userId]
		local size = gui.AbsoluteSize
		if camera and target and size.X > 0 and size.Y > 0 then
			local from = camera:WorldToViewportPoint(anchor.WorldPosition + Vector3.new(0, BOARD_HEIGHT, 0))
			local to = camera:WorldToViewportPoint(target.Position)
			if to.Z > 0 then
				return UDim2.fromScale(0.5 + (to.X - from.X) / size.X, 0.5 + (to.Y - from.Y) / size.Y)
			end
		end
		return view.root.Position + UDim2.fromScale(0, 0.8)
	end

	return {
		Update = function(state: TableSpectate.Auction, now: number)
			local calm = PopupKit.reduced()
			if state ~= previous then
				local newLot = not previous or previous.card.id ~= state.card.id or previous.lot ~= state.lot
				if newLot then
					showCard(state, not calm and state.sale == nil and previous ~= nil)
				end
				for _, seat in state.seats do
					showSeat(seat)
				end
				anchorTags(state)
				nextAnchorUpdate = now + 0.30

				local sale = state.sale
				local view = current
				if sale and view and (not previous or not previous.sale or previous.sale.at ~= sale.at) then
					local buyer = if sale.buyerId ~= nil and not sale.automatic then sale.buyerId else nil
					if buyer ~= nil and now < sale.at + SOLD_HOLD then
						view.stamp.Visible = true
						for _, seat in state.seats do
							if seat.userId == buyer then
								view.winner.Text = "→ " .. displayName(seat.name)
								view.winner.Visible = true
							end
						end
						if not calm then
							local stampScale = scaleOf(view.stamp)
							stampScale.Scale = 1.5
							PopupKit.tween(stampScale, 0.20, { Scale = 1 }, Enum.EasingStyle.Back)
						end
					elseif buyer == nil then
						leaveCard(view, view.root.Position, if calm then 0 else 0.20)
					end
				end
				local bidChanged = previous and not newLot and state.bid ~= previous.bid and state.sale == nil
				amount.Text = `${if state.leader then state.bid else MIN_BID}M`
				leader.Text = "• " .. (if state.leader then displayName(state.leader) else "no bid")
				leader.TextColor3 = if state.leader then WHITE else Color3.fromHex("C1C3CD")
				if bidChanged and not calm then
					if flash then
						flash:Cancel()
					end
					amountScale.Scale = 1.25
					amount.TextColor3 = YELLOW
					PopupKit.tween(amountScale, 0.15, { Scale = 1 })
					flash = PopupKit.tween(amount, 0.20, { TextColor3 = GREEN })
				end
				resizeBid()
				previous = state
			elseif now >= nextAnchorUpdate then
				anchorTags(state)
				nextAnchorUpdate = now + 0.30
			end

			local sale = state.sale
			if sale then
				local view = current
				local buyer = sale.buyerId
				if view and not view.leaving and buyer ~= nil and now >= sale.at + SOLD_HOLD then
					local animate = not calm and now < sale.at + SOLD_HOLD + 0.35
					leaveCard(
						view,
						if animate then saleTarget(buyer, view) else view.root.Position,
						if animate then 0.32 else 0
					)
				end
			end
			local seconds = math.max(0, math.ceil(state.endsAt - now))
			timer.Visible = sale == nil
			secondsLabel.Text = tostring(seconds)
			row.Visible = sale == nil
			row.GroupTransparency =
				math.clamp((gui.CurrentDistance - TEXT_FADE_START) / (TEXT_FADE_END - TEXT_FADE_START), 0, 1)
			local urgent = seconds <= 3
			flame.ImageColor3 = if urgent then Color3.fromHex("FFA477") else WHITE
			flameScale.Scale = if calm then 1 else (if urgent then 1.16 else 1) + math.sin(now * 16) * 0.045
			setBob(not calm and sale == nil)
		end,
		Destroy = function()
			setBob(false)
			for _, tag in tags do
				tag.billboard:Destroy()
			end
			gui:Destroy()
		end,
	}
end

return TableAuctionBoard
