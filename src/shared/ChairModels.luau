--!strict
local Blueprints = require(script.Parent.ChairBlueprints)

type Piece = {
	name: string,
	color: string,
	at: { number },
	size: { number },
	tilt: number,
	shape: string,
	glow: boolean,
}
type Blueprint = { id: string, name: string, parts: { Piece } }

local byId: { [string]: Blueprint } = {}
for _, blueprint in Blueprints :: { Blueprint } do
	byId[blueprint.id] = blueprint
end

local ChairModels = {}

-- The pivot sits on the cushion, with the seated player facing local -Z.
function ChairModels.Create(id: string, pivot: CFrame, backOnly: boolean?): Model
	local blueprint = byId[id] or byId.classic
	local model = Instance.new("Model")
	model.Name = blueprint.name
	for _, piece in blueprint.parts do
		if backOnly and piece.at[2] <= 0.02 then
			continue
		end
		local part = Instance.new("Part")
		part.Name = piece.name
		part.Size = Vector3.new(piece.size[1], piece.size[2], piece.size[3])
		part.Shape = if piece.shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
		part.CFrame = pivot
			* CFrame.new(piece.at[1], piece.at[2], piece.at[3])
			* CFrame.Angles(0, 0, math.rad(piece.tilt))
		part.Color = Color3.fromHex(piece.color)
		part.Material = if piece.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = model
	end
	model.WorldPivot = pivot
	return model
end

return ChairModels
