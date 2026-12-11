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
	tableBottom: number?,
	fireSize: number?,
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
	local authored = ReplicatedStorage:FindFirstChild("FrostFlameIce")
	if authored and authored:IsA("MeshPart") and authored.MeshId == id then
		meshTemplates[id] = authored
		return authored:Clone()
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
		local fireSize = piece.fireSize
		-- ViewportFrames can't render Fire. At tables every zone burns, as in the showcase.
		if fireSize and preview then
			continue
		end
		local part: BasePart
		if piece.meshId then
			local mesh = makeMesh(piece.meshId)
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
		local y, height = piece.at[2], piece.size[2]
		if atTable and piece.tableBottom then
			-- The ice stays in frame on the gallery model; fit its lower tips above the table floor.
			local top = y + height / 2
			y, height = (top + piece.tableBottom) / 2, top - piece.tableBottom
		end
		part.Size = Vector3.new(piece.size[1], height, piece.size[3])
		part.CFrame = pivot
			* CFrame.new(piece.at[1], y, piece.at[3])
			* CFrame.Angles(math.rad(piece.pitch or 0), math.rad(piece.yaw or 0), math.rad(piece.tilt))
		part.Color = Color3.fromHex(piece.color)
		part.Material = if piece.meshId
			then Enum.Material.Glass
			elseif piece.glow then Enum.Material.Neon
			else Enum.Material.SmoothPlastic
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if piece.meshId then
			part.Transparency = 0.1
		elseif fireSize then
			part.Transparency = 1
			part.CastShadow = false
			local fire = Instance.new("Fire")
			fire.Size = fireSize
			fire.Heat = 12
			fire.Color = Color3.fromHex("FF7814")
			fire.SecondaryColor = Color3.fromHex("FFD750")
			fire:AddTag("ChairFireEffect")
			fire.Parent = part
			local light = Instance.new("PointLight")
			light.Color = fire.Color
			light.Brightness = 0.58
			light.Range = 7
			light:AddTag("ChairFireEffect")
			light.Parent = part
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
