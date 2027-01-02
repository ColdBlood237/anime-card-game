--!strict
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Blueprints = require(script.Parent.ChairBlueprints)

type Piece = {
	name: string,
	color: string,
	at: { number },
	size: { number },
	tilt: number,
	pitch: number?,
	yaw: number?,
	shape: string,
	glow: boolean,
	meshId: string?,
	textureId: string?,
	-- Shorter legs for table seats, whose cushions sit low over the floor.
	tableAt: { number }?,
	tableSize: { number }?,
	tableMeshId: string?,
	effect: string?, -- "Fire" or "Mist": an invisible zone that emits particles
}
type Blueprint = { id: string, name: string, parts: { Piece }, motion: string? }

local byId: { [string]: Blueprint } = {}
for _, blueprint in Blueprints :: { Blueprint } do
	byId[blueprint.id] = blueprint
end

local ChairModels = {}
local meshTemplates: { [string]: MeshPart } = {}

local function makeMesh(id: string): MeshPart?
	local template = meshTemplates[id]
	if template then
		return template:Clone()
	end
	-- The place keeps a copy of each chair mesh in ReplicatedStorage.ChairMeshes.
	local folder = ReplicatedStorage:FindFirstChild("ChairMeshes")
	for _, authored in if folder then folder:GetChildren() else {} do
		if authored:IsA("MeshPart") and authored.MeshId == id then
			meshTemplates[id] = authored
			return authored:Clone()
		end
	end
	local ok, loaded = pcall(AssetService.CreateMeshPartAsync, AssetService, Content.fromUri(id))
	if not ok then
		warn("[ChairModels] Couldn't load chair mesh:", loaded)
		return nil
	end
	local mesh = loaded :: MeshPart
	meshTemplates[id] = mesh
	return mesh:Clone()
end

local function emitter(parent: BasePart, name: string, texture: string): ParticleEmitter
	local item = Instance.new("ParticleEmitter")
	item.Name = name
	item.Texture = "rbxasset://textures/particles/" .. texture .. ".dds"
	item.Shape = Enum.ParticleEmitterShape.Box
	item.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	item.EmissionDirection = Enum.NormalId.Top
	item.Rotation = NumberRange.new(0, 360)
	item:AddTag("ChairFireEffect") -- the client turns these off with reduced effects
	item.Parent = parent
	return item
end

local function ramp(points: { { number } }): NumberSequence
	local keys = {}
	for _, point in points do
		table.insert(keys, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keys)
end

-- The flames are solid meshes. Soft puffs and small slivers drift off them and fade.
local function addFire(zone: BasePart)
	local puffs = emitter(zone, "Puffs", "fire_main")
	puffs.Color = ColorSequence.new(Color3.fromHex("FFE61E"), Color3.fromHex("FF9A1A"))
	puffs.LightEmission = 0.7
	puffs.LightInfluence = 0
	puffs.Size = ramp({ { 0, 0.3, 0.08 }, { 0.4, 0.62, 0.15 }, { 1, 0.15 } })
	puffs.Transparency = ramp({ { 0, 1 }, { 0.15, 0.1 }, { 0.6, 0.3 }, { 1, 1 } })
	puffs.Lifetime = NumberRange.new(0.6, 1)
	puffs.Rate = 5
	puffs.Speed = NumberRange.new(0.8, 1.6)
	puffs.SpreadAngle = Vector2.new(20, 20)
	puffs.Acceleration = Vector3.new(0, 1.2, 0)
	puffs.RotSpeed = NumberRange.new(-60, 60)

	local slivers = emitter(zone, "Slivers", "sparkles_main")
	slivers.Color = ColorSequence.new(Color3.fromHex("FFB428"), Color3.fromHex("F0501A"))
	slivers.LightEmission = 1
	slivers.LightInfluence = 0
	slivers.Size = ramp({ { 0, 0.14, 0.05 }, { 1, 0 } })
	slivers.Lifetime = NumberRange.new(0.5, 1)
	slivers.Rate = 4
	slivers.Speed = NumberRange.new(1.4, 2.6)
	slivers.SpreadAngle = Vector2.new(28, 28)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromHex("FFA028")
	light.Brightness = 0.58
	light.Range = 7
	light:AddTag("ChairFireEffect")
	light.Parent = zone
end

local function addMist(zone: BasePart)
	local mist = emitter(zone, "Mist", "smoke_main")
	mist.Color = ColorSequence.new(Color3.fromHex("E6F4FF"))
	mist.LightInfluence = 0.5
	mist.Size = ramp({ { 0, 0.4 }, { 1, 1.3, 0.2 } })
	mist.Transparency = ramp({ { 0, 1 }, { 0.3, 0.88 }, { 1, 1 } })
	mist.Lifetime = NumberRange.new(1.4, 2.2)
	mist.Rate = 2
	mist.Speed = NumberRange.new(0.1, 0.4)
	mist.SpreadAngle = Vector2.new(60, 60)
end

function ChairModels.ShowcaseMotion(id: string): string?
	local blueprint = byId[id]
	return if blueprint then blueprint.motion else nil
end

-- The pivot sits on the cushion, with the seated player facing local -Z.
function ChairModels.Create(id: string, pivot: CFrame, atTable: boolean?, preview: boolean?): Model
	local blueprint = byId[id] or byId.classic
	local model = Instance.new("Model")
	model.Name = blueprint.name
	for _, piece in blueprint.parts do
		-- ViewportFrames can't render particles; the solid flames still show there.
		if piece.effect and preview then
			continue
		end
		local at = if atTable and piece.tableAt then piece.tableAt else piece.at
		local size = if atTable and piece.tableSize then piece.tableSize else piece.size
		local part: BasePart
		if piece.meshId then
			local mesh = makeMesh(if atTable and piece.tableMeshId then piece.tableMeshId else piece.meshId)
			if not mesh then
				continue
			end
			mesh.TextureID = piece.textureId or ""
			part = mesh
		else
			local block = Instance.new("Part")
			block.Shape = if piece.shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
			part = block
		end
		part.Name = piece.name
		part.Size = Vector3.new(size[1], size[2], size[3])
		part.CFrame = pivot
			* CFrame.new(at[1], at[2], at[3])
			* CFrame.Angles(math.rad(piece.pitch or 0), math.rad(piece.yaw or 0), math.rad(piece.tilt))
		part.Color = Color3.fromHex(piece.color)
		part.Material = if piece.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if piece.meshId then
			part.CastShadow = not piece.glow
		elseif piece.effect then
			part.Transparency = 1
			part.CastShadow = false
			if piece.effect == "Fire" then
				addFire(part)
			else
				addMist(part)
			end
		end
		part.Parent = model
	end
	model.WorldPivot = pivot
	if atTable and blueprint.motion then
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		model:SetAttribute("ChairMotion", blueprint.motion)
		model:AddTag("AnimatedSeatChair")
	end
	return model
end

return ChairModels
