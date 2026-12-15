--!strict
-- Values below use UI offsets in the lobby's CoreUISafeInsets rectangle.
local MobileLobbyLayout = {}

local CONTROL_GAP = 7

local function overlapsX(left: number, right: number, obstacle: Rect): boolean
	return left < obstacle.Max.X + CONTROL_GAP and right > obstacle.Min.X - CONTROL_GAP
end

local function widthFit(width: number, desired: number): number
	return math.min(desired, math.floor(width * 0.24))
end

function MobileLobbyLayout.leftRail(
	size: Vector2,
	topInset: number,
	scale: number,
	wallet: Rect,
	stick: Rect?,
	leftEdge: number
)
	local targetTile = widthFit(size.X, math.round(67 * scale))
	local targetGap = math.max(3, math.round(7.5 * scale))
	local top = math.max(CONTROL_GAP, math.round(92 * scale - topInset))
	local targetY = math.round(218 * scale - topInset)

	local function fit(x: number, limit: number)
		if overlapsX(x, x + targetTile, wallet) then
			limit = math.min(limit, wallet.Min.Y - CONTROL_GAP)
		end
		local available = limit - top
		-- Use the space above the target first, then tighten the gaps before shrinking the tiles.
		local gap = math.clamp(math.floor((available - 4 * targetTile) / 3), 2, targetGap)
		local tile = math.max(1, math.min(targetTile, math.floor((available - 3 * gap) / 4)))
		local height = 4 * tile + 3 * gap
		local y = math.clamp(targetY, top, math.max(top, limit - height))
		return { x = x, y = y, tile = tile, gap = gap, height = height }
	end

	local bottom = size.Y - CONTROL_GAP
	local ideal = fit(leftEdge, bottom)
	if
		not stick
		or not overlapsX(ideal.x, ideal.x + ideal.tile, stick)
		or ideal.y + ideal.height <= stick.Min.Y - CONTROL_GAP
		or ideal.y >= stick.Max.Y + CONTROL_GAP
	then
		return ideal
	end

	local above = fit(leftEdge, stick.Min.Y - CONTROL_GAP)
	local besideX = stick.Max.X + CONTROL_GAP
	if besideX + targetTile <= size.X * 0.30 then
		local beside = fit(besideX, bottom)
		if
			beside.tile > above.tile
			or (beside.tile == above.tile and besideX - leftEdge + math.abs(beside.y - ideal.y) < ideal.y - above.y)
		then
			return beside
		end
	end
	return above
end

function MobileLobbyLayout.rightRail(
	size: Vector2,
	inset: Vector2,
	fullWidth: number,
	scale: number,
	pillsBottom: number,
	jump: Rect?
)
	local top = math.max(CONTROL_GAP, pillsBottom)
	local bottom = size.Y - CONTROL_GAP
	local fit = math.min(scale, math.max(0.1, (bottom - top) / 337))
	local center = math.round(fullWidth - 118 * scale - inset.X)
	local firstY = math.clamp(math.round(182 * scale - inset.Y), top, math.max(top, bottom - math.round(337 * fit)))
	local slots: { { x: number, y: number, edge: number, targetHeight: number } } = {}
	for index, offset in { 0, 80, 156, 254 } do
		local edge = widthFit(size.X, math.max(1, math.round((if index <= 2 then 66 else 83) * fit)))
		local x = math.clamp(math.round(center - edge / 2), 0, math.max(0, size.X - edge))
		local y = firstY + math.round(offset * fit)
		local targetHeight = edge
		if index >= 3 and jump and overlapsX(x, x + edge, jump) and y + edge > jump.Min.Y and y < jump.Max.Y then
			targetHeight = math.max(0, math.floor(jump.Min.Y - y - 2))
			if targetHeight < math.min(30, edge) then
				-- On particularly short screens keep a usable offer target above Jump.
				y = math.max(top, math.floor(jump.Min.Y - math.min(30, edge) - 2))
				targetHeight = math.min(edge, math.max(0, math.floor(jump.Min.Y - y - 2)))
				local previous = slots[index - 1]
				previous.targetHeight = math.min(previous.targetHeight, math.max(0, y - previous.y))
			end
		end
		slots[index] = { x = x, y = y, edge = edge, targetHeight = targetHeight }
	end
	return slots
end

function MobileLobbyLayout.wallet(
	size: Vector2,
	width: number,
	height: number,
	edge: number,
	bottom: number,
	stick: Rect?
): Rect
	local x, y = edge, size.Y - bottom - height
	if
		stick
		and overlapsX(x, x + width, stick)
		and y + height > stick.Min.Y - CONTROL_GAP
		and y < stick.Max.Y + CONTROL_GAP
	then
		local before = stick.Min.X - CONTROL_GAP - width
		local beside = stick.Max.X + CONTROL_GAP
		if before >= CONTROL_GAP and x - before <= beside - x then
			x = before
		elseif beside + width <= size.X then
			x = beside
		else
			y = math.max(0, stick.Min.Y - CONTROL_GAP - height)
		end
	end
	return Rect.new(x, y, x + width, y + height)
end

return MobileLobbyLayout
