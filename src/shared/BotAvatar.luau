--!strict
export type Expression = "neutral" | "happy" | "focused" | "sad" | "victory"

local BotAvatar = {}
local HEADS = "rbxassetid://82231859536723"
local BUSTS = "rbxassetid://109956030792753"
local index = { neutral = 0, happy = 1, focused = 2, sad = 3, victory = 4 }

function BotAvatar.Image(expression: Expression, view: ("bust" | "visor")?): (string, Vector2, Vector2)
	local tile = index[expression]
	if view == "visor" then
		return BUSTS, Vector2.new(4 + 204 * tile, 436), Vector2.new(192, 96)
	elseif view == "bust" and (expression == "neutral" or expression == "victory") then
		return BUSTS, Vector2.new(if expression == "victory" then 428 else 4, 4), Vector2.new(420, 420)
	end
	return HEADS, Vector2.new(4 + 340 * (tile % 3), 4 + 340 * math.floor(tile / 3)), Vector2.new(336, 336)
end

function BotAvatar.Apply(label: ImageLabel, expression: Expression, view: ("bust" | "visor")?)
	local image, offset, size = BotAvatar.Image(expression, view)
	label.Image, label.ImageRectOffset, label.ImageRectSize = image, offset, size
end

function BotAvatar.SetHeadshot(label: ImageLabel, userId: number?, expression: Expression)
	if userId and userId <= 0 then
		BotAvatar.Apply(label, expression)
	else
		label.ImageRectOffset, label.ImageRectSize = Vector2.zero, Vector2.zero
		label.Image = if userId then ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(userId) else ""
	end
end

return table.freeze(BotAvatar)
