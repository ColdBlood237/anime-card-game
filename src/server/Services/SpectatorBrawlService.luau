--!strict
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Assets = require(ReplicatedStorage.Shared.SpectatorBrawlAssets)

local SpectatorBrawlService = {}

function SpectatorBrawlService.Start()
	if Assets.PuffModelId <= 0 then
		return
	end
	local ok, model = pcall(AssetService.LoadAssetAsync, AssetService, Assets.PuffModelId)
	if not ok then
		warn("[SpectatorBrawl] Could not load the cloud puff. Clients can render sphere puffs.", model)
		return
	end
	local mesh = if model:IsA("MeshPart") then model else model:FindFirstChildWhichIsA("MeshPart", true)
	if mesh then
		local puff = mesh:Clone()
		puff:ClearAllChildren()
		puff.Name = "SpectatorBrawlPuff"
		puff.Anchored = true
		puff.CanCollide = false
		puff.CanQuery = false
		puff.CanTouch = false
		puff.Parent = ReplicatedStorage
	else
		warn("[SpectatorBrawl] The cloud asset contains no MeshPart.")
	end
	model:Destroy()
end

return SpectatorBrawlService
