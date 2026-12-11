--!strict
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Assets = require(ReplicatedStorage.Shared.SpectatorBrawlAssets)
local ArenaAudio = require(script.Parent.ArenaAudio)
local PopupKit = require(script.Parent.PopupKit)
local Theme = require(script.Parent.Theme)

local CLOUD_RANGE = 80
local WORD_INTERVAL = 0.6
local REDUCED_WORD_INTERVAL = 1.2
local WORDS = { "POW!", "KAPOW!", "WHAM!", "SMACK!", "BAM!", "BOOM!" }
local PUFFS = {
	{ x = -0.29, y = 0.72, z = -0.04, scale = 0.94 },
	{ x = -0.11, y = 0.56, z = 0.10, scale = 1.04 },
	{ x = 0.08, y = 1.14, z = -0.06, scale = 1.04 },
	{ x = 0.29, y = 0.70, z = 0.06, scale = 0.93 },
	{ x = 0.05, y = 0.46, z = -0.13, scale = 0.84 },
}

export type View = { Update: (number) -> (), Stop: (boolean) -> () }
type Puff = { part: BasePart, size: Vector3, pose: CFrame }

local BrawlCloud = {}
local localEffects: Folder? = nil

local function effectsFolder(): Folder
	local folder = localEffects
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "LocalSpectatorFightEffects"
		folder.Parent = workspace
		localEffects = folder
	end
	return folder
end

local function cosmetic(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

local function newPuff(): BasePart
	local template = ReplicatedStorage:FindFirstChild("SpectatorBrawlPuff")
	if template and template:IsA("MeshPart") then
		return template:Clone()
	end
	local sphere = Instance.new("Part")
	sphere.Shape = Enum.PartType.Ball
	return sphere
end

function BrawlCloud.InView(anchor: Attachment): boolean
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	local point = anchor.WorldPosition + Vector3.new(0, 1.2, 0)
	if (camera.CFrame.Position - point).Magnitude > CLOUD_RANGE then
		return false
	end
	local projected = camera:WorldToViewportPoint(point)
	local viewport = camera.ViewportSize
	-- Keep the cloud active when just its edge is visible.
	local margin = math.min(viewport.X, viewport.Y) * 0.14
	return projected.Z > 0
		and projected.X >= -margin
		and projected.X <= viewport.X + margin
		and projected.Y >= -margin
		and projected.Y <= viewport.Y + margin
end

function BrawlCloud.new(model: Model, anchor: Attachment, now: number): View
	local rng = Random.new()
	local folder = effectsFolder()
	local cloud = Instance.new("Model")
	cloud.Name = model.Name .. " Brawl"
	cloud.Parent = folder
	local extents = model:GetExtentsSize()
	local width = math.clamp(math.max(extents.X, extents.Z) * 0.70, 4.5, 9.5)
	local height = math.clamp(width * 0.50, 2.4, 3.9)
	local center = anchor.WorldCFrame
	local tabletop = anchor.Parent
	if tabletop and tabletop:IsA("BasePart") and tabletop.Size.Z > tabletop.Size.X then
		center *= CFrame.Angles(0, math.pi / 2, 0)
	end
	local puffs: { Puff } = {}
	for index, spec in PUFFS do
		local puff = newPuff()
		puff.Name = "Puff" .. index
		cosmetic(puff)
		puff.Material = Enum.Material.SmoothPlastic
		puff.Color = if index % 2 == 0 then Color3.fromHex("F3F8FF") else Color3.new(1, 1, 1)
		local size = Vector3.new(width * 0.40, height, width * 0.42) * spec.scale
		local pose = center
			* CFrame.new(width * spec.x, spec.y, width * spec.z)
			* CFrame.Angles(0, rng:NextNumber(-math.pi, math.pi), rng:NextNumber(-0.2, 0.2))
		puff.Size = size
		puff.CFrame = pose
		puff.Parent = cloud
		puffs[index] = { part = puff, size = size, pose = pose }
	end

	local emitterPart = Instance.new("Part")
	emitterPart.Name = "BrawlEffects"
	emitterPart.Size = Vector3.new(width * 0.75, height * 0.65, width * 0.34)
	emitterPart.CFrame = center * CFrame.new(0, height * 0.40, 0)
	emitterPart.Transparency = 1
	cosmetic(emitterPart)
	emitterPart.Parent = cloud
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "BrawlStars"
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(Color3.fromHex("FFE258"), Color3.fromHex("FFF6B7"))
	sparkles.LightEmission = 0.6
	sparkles.LightInfluence = 0
	sparkles.Lifetime = NumberRange.new(0.25, 0.42)
	sparkles.Speed = NumberRange.new(1, 4)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Rate = 12
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.24, 0.40),
		NumberSequenceKeypoint.new(1, 0.02),
	})
	sparkles.Enabled = false
	sparkles.Parent = emitterPart
	local punch = ArenaAudio.CreateSpatial("punch", emitterPart, 25, 0.23)

	local wordAnchor = Instance.new("Attachment")
	wordAnchor.Parent = emitterPart
	local word = Instance.new("BillboardGui")
	word.Name = "ComicImpact"
	word.Adornee = wordAnchor
	word.Size = UDim2.new(width * 0.39, 12, width * 0.195, 6)
	word.LightInfluence = 0
	word.MaxDistance = CLOUD_RANGE
	word.AlwaysOnTop = false
	word.Parent = emitterPart
	local sticker = Instance.new("ImageLabel")
	sticker.Name = "Sticker"
	sticker.BackgroundTransparency = 1
	sticker.AnchorPoint = Vector2.new(0.5, 0.5)
	sticker.Position = UDim2.fromScale(0.5, 0.5)
	sticker.Size = UDim2.fromScale(1, 1)
	sticker.Image = Assets.WordAtlas
	sticker.ImageRectSize = Vector2.new(512, 256)
	sticker.Parent = word
	local fallback = Theme.MakeLabel(sticker, "Impact", Theme.DisplayFont, Color3.fromHex("FFD21F"), 80)
	fallback.Size = UDim2.fromScale(1, 1)
	local ink = Theme.AddStroke(fallback, 3, Color3.fromHex("391C12"))
	ink.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	local wordScale = Instance.new("UIScale")
	wordScale.Parent = sticker
	local alive = true
	local motions: { Tween } = {}
	local reduced: boolean? = nil
	local nextWord = now
	local previousWord = 0

	local function stopWobble()
		for _, motion in motions do
			motion:Cancel()
		end
		table.clear(motions)
	end

	local function setReduced(value: boolean)
		reduced = value
		stopWobble()
		sparkles.Enabled = not value
		if value then
			sparkles:Clear()
		end
		for _, puff in puffs do
			puff.part.Size = if value then puff.size else puff.size * rng:NextNumber(0.89, 0.94)
			puff.part.CFrame = puff.pose
			if not value then
				local drift =
					Vector3.new(rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.18, 0.23), rng:NextNumber(-0.3, 0.3))
				local motion = TweenService:Create(
					puff.part,
					TweenInfo.new(
						rng:NextNumber(0.35, 0.60),
						Enum.EasingStyle.Sine,
						Enum.EasingDirection.InOut,
						-1,
						true
					),
					{ Size = puff.size * rng:NextNumber(1.08, 1.12), CFrame = puff.pose + drift }
				)
				table.insert(motions, motion)
				motion:Play()
			end
		end
	end

	local function showWord(useReduced: boolean)
		local index = rng:NextInteger(1, #WORDS - (if previousWord > 0 then 1 else 0))
		if previousWord > 0 and index >= previousWord then
			index += 1
		end
		previousWord = index
		local cell = index - 1
		sticker.ImageRectOffset = Vector2.new(cell % 2 * 512, math.floor(cell / 2) * 256)
		wordAnchor.Position =
			Vector3.new(rng:NextNumber(-0.30, 0.30) * width, height * 0.69, rng:NextNumber(-0.85, 0.85))
		sticker.Rotation = if useReduced then 0 else rng:NextNumber(-15, 15)
		local useSticker = Assets.WordAtlas ~= "" and sticker.IsLoaded
		sticker.ImageTransparency = if useSticker then 0 else 1
		fallback.Visible = not useSticker
		fallback.Text = WORDS[index]
		fallback.TextTransparency, ink.Transparency = 0, 0
		wordScale.Scale = if useReduced then 1 else 0.3
		word.Enabled = true

		if punch and ArenaAudio.IsOn() and punch.IsLoaded then
			punch.PlaybackSpeed = rng:NextNumber(0.91, 1.12)
			punch:Play()
		end
		if not useReduced then
			local pop = PopupKit.tween(wordScale, 0.18, { Scale = 1.15 }, Enum.EasingStyle.Back)
			pop.Completed:Once(function(state)
				if alive and state == Enum.PlaybackState.Completed then
					PopupKit.tween(wordScale, 0.10, { Scale = 1 })
				end
			end)
		end
		task.delay(if useReduced then 0.65 else 0.46, function()
			if alive and previousWord == index then
				if useReduced or PopupKit.reduced() then
					word.Enabled = false
				else
					PopupKit.tween(sticker, 0.14, { ImageTransparency = 1 })
					PopupKit.tween(fallback, 0.14, { TextTransparency = 1 })
					PopupKit.tween(ink, 0.14, { Transparency = 1 })
				end
			end
		end)
	end

	if Assets.WordAtlas ~= "" then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, { sticker })
		end)
	end

	local destroyed = false
	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		cloud:Destroy()
		if localEffects == folder and #folder:GetChildren() == 0 then
			folder:Destroy()
			localEffects = nil
		end
	end

	return {
		Update = function(time: number)
			local calm = PopupKit.reduced()
			if calm ~= reduced then
				setReduced(calm)
			end
			if time >= nextWord then
				showWord(calm)
				nextWord = time + (if calm then REDUCED_WORD_INTERVAL else WORD_INTERVAL)
			end
		end,
		Stop = function(shrink: boolean)
			if not alive then
				if not shrink then
					destroy()
				end
				return
			end
			alive = false
			stopWobble()
			sparkles.Enabled = false
			sparkles:Clear()
			word.Enabled = false
			if punch then
				punch:Stop()
			end
			if shrink and not PopupKit.reduced() then
				for _, puff in puffs do
					PopupKit.tween(puff.part, 0.25, {
						Size = Vector3.new(0.05, 0.05, 0.05),
					}, Enum.EasingStyle.Back, Enum.EasingDirection.In)
				end
				task.delay(0.25, destroy)
			else
				destroy()
			end
		end,
	}
end

return BrawlCloud
