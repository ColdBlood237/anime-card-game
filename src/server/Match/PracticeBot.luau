--!strict
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local BotAvatar = require(ReplicatedStorage.Shared.BotAvatar)

local MODEL_ID = 131639709059405
local TEMPLATE_NAME = "PracticeBotTemplate"
local PracticeBot = {}

local loading = false
local cached: Model? = nil

local function findMesh(model: Model, name: string): MeshPart?
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and string.lower(part.Name):match("^[^_]+") == string.lower(name) then
			return part
		end
	end
	return nil
end

local function getTemplate(): Model?
	while loading do
		task.wait()
	end
	if cached then
		return cached
	end
	local stored = ServerStorage:FindFirstChild(TEMPLATE_NAME)
	if stored and stored:IsA("Model") then
		cached = stored
		return stored
	end
	loading = true
	local ok, asset = pcall(InsertService.LoadAsset, InsertService, MODEL_ID)
	if
		ok
		and typeof(asset) == "Instance"
		and asset:IsA("Model")
		and findMesh(asset, "SeatOrigin")
		and findMesh(asset, "SeatForward")
	then
		asset.Name = TEMPLATE_NAME
		asset.Parent = ServerStorage
		cached = asset
	else
		if ok and typeof(asset) == "Instance" then
			asset:Destroy()
		end
		warn("[PracticeBot] Could not load the seated mesh:", if ok then "seat markers are missing" else asset)
	end
	loading = false
	return cached
end

PracticeBot.Preload = getTemplate

function PracticeBot.Reserve(tableModel: Model): Seat?
	for _, child in tableModel:GetChildren() do
		if child:IsA("Seat") and child.Occupant == nil and not child.Disabled then
			child.Disabled = true
			child:SetAttribute("PracticeBotReserved", true)
			return child
		end
	end
	return nil
end

function PracticeBot.Release(seat: Seat)
	local tableModel = seat.Parent
	local bot = tableModel and tableModel:FindFirstChild("PracticeBot")
	if bot then
		bot:Destroy()
	end
	seat.Disabled = false
	seat:SetAttribute("PracticeBotFace", nil)
	seat:SetAttribute("PracticeBotReserved", nil)
end

local function addHeadGroup(model: Model, head: MeshPart, antenna: MeshPart, seatFrame: CFrame)
	local group = Instance.new("Model")
	group.Name = "HeadRig"
	group.Parent = model
	head.Name, antenna.Name = "Head", "AntennaBall"
	head.Parent, antenna.Parent = group, group
	local appearance = antenna:FindFirstChildWhichIsA("SurfaceAppearance")
	if appearance then
		appearance:Destroy()
	end
	antenna.TextureID = ""
	antenna.Color = Color3.fromHex("FFD21F")
	antenna.Material = Enum.Material.Neon
	antenna:SetAttribute("RestSize", antenna.Size)

	local plate = Instance.new("Part")
	plate.Name = "VisorDisplay"
	plate.Transparency = 1
	plate.Anchored = true
	plate.CanCollide, plate.CanTouch, plate.CanQuery = false, false, false
	plate.Size = Vector3.new(1.36, 0.68, 0.02)
	plate.CFrame = seatFrame * CFrame.new(0, 2.04, -0.705)
	plate.Parent = group
	group.PrimaryPart = plate
	group:SetAttribute("RestPivot", plate.CFrame)

	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(192, 96)
	surface.Parent = plate
	local eyes = Instance.new("ImageLabel")
	eyes.Name = "Expression"
	eyes.BackgroundTransparency = 1
	eyes.Size = UDim2.fromScale(1, 1)
	eyes.Parent = surface
	BotAvatar.Apply(eyes, "neutral", "visor")
end

function PracticeBot.SetFace(seat: Seat?, face: BotAvatar.Expression)
	if seat and seat:GetAttribute("PracticeBotFace") ~= face then
		seat:SetAttribute("PracticeBotFace", face)
	end
end

function PracticeBot.Spawn(seat: Seat, isCurrent: () -> boolean)
	local template = getTemplate()
	local tableModel = seat.Parent
	if not template or not isCurrent() or not tableModel or not tableModel:IsA("Model") then
		return
	end
	local model = template:Clone()
	local origin, forward = findMesh(model, "SeatOrigin"), findMesh(model, "SeatForward")
	local head, antenna = findMesh(model, "Head"), findMesh(model, "AntennaBall")
	if not (origin and forward and head and antenna) then
		model:Destroy()
		warn("[PracticeBot] The mesh is missing a seat marker or head segment")
		return
	end
	local span = (forward.Position - origin.Position).Magnitude
	if span < 0.01 then
		model:Destroy()
		warn("[PracticeBot] The two seat markers overlap")
		return
	end
	-- The exported markers are one stud apart and encode forward regardless of import yaw or scale.
	model:ScaleTo(model:GetScale() / span)
	local source = CFrame.lookAt(origin.Position, forward.Position)
	local target = seat.CFrame * CFrame.new(0, seat.Size.Y / 2, 0)
	model:PivotTo(target * source:ToObjectSpace(model:GetPivot()))
	origin:Destroy()
	forward:Destroy()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Name = part.Name:gsub("_export$", ""):gsub("_mesh$", "")
			part.Anchored = true
			part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		end
	end
	addHeadGroup(model, head, antenna, target)
	local seatLink = Instance.new("ObjectValue")
	seatLink.Name = "Chair"
	seatLink.Value = seat
	seatLink.Parent = model
	model.Name = "PracticeBot"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:AddTag("PracticeBot")
	model.Parent = tableModel
end

return PracticeBot
