--!strict
-- A live 3D preview of one of our chairs (ViewportFrame + ChairModels), and a "turner"
-- that spins a set of previews slowly and continuously. Used by the Shop's CHAIR SKINS
-- cards and the Chair Skins locker. Reduced effects (ReduceArenaEffects) keeps them still.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ChairModels = require(ReplicatedStorage.Shared.ChairModels)

local me = Players.LocalPlayer

export type Preview = {
	view: ViewportFrame,
	model: Model,
	base: CFrame,
	offset: number, -- starting angle (radians), so chairs don't turn in lockstep
	Destroy: () -> (),
}
export type Turner = {
	Add: (preview: Preview) -> (),
	Remove: (preview: Preview) -> (),
	Start: () -> (),
	Stop: () -> (),
}

local ChairPreview = {}

function ChairPreview.new(parent: Instance, skinId: string, offset: number?): Preview
	local view = Instance.new("ViewportFrame")
	view.Name = "ChairPreview"
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(177, 191, 224)
	view.LightColor = Color3.fromRGB(255, 246, 222)
	view.LightDirection = Vector3.new(-1, -2, 1)
	view.ZIndex = 2
	view.Parent = parent
	local camera = Instance.new("Camera")
	camera.FieldOfView = 38
	camera.CFrame = CFrame.lookAt(Vector3.new(3.8, 2.8, -5.8), Vector3.new(0, 0.55, 0.25))
	camera.Parent = view
	view.CurrentCamera = camera
	local model = ChairModels.Create(skinId, CFrame.identity, false, true)
	if ChairModels.ShowcaseMotion(skinId) ~= nil then
		local bounds, size = model:GetBoundingBox()
		local target = Vector3.new(0, bounds.Position.Y, 0)
		local distance = size.Magnitude * 0.61 / math.tan(math.rad(camera.FieldOfView / 2))
		camera.CFrame = CFrame.lookAt(target + Vector3.new(0.55, 0.30, -0.83).Unit * distance, target)
	end
	local base = model:GetPivot()
	local start = offset or 0
	model:PivotTo(base * CFrame.Angles(0, start, 0))
	model.Parent = view
	local preview = { view = view, model = model, base = base, offset = start } :: Preview
	function preview.Destroy()
		view:Destroy() -- the model and camera go with it
	end
	return preview
end

-- Spins its previews one turn every `seconds` while started.
function ChairPreview.Turner(seconds: number): Turner
	local previews: { Preview } = {}
	local connection: RBXScriptConnection? = nil
	local turner = {} :: Turner
	local function rest()
		for _, preview in previews do
			preview.model:PivotTo(preview.base * CFrame.Angles(0, preview.offset, 0))
		end
	end
	function turner.Add(preview: Preview)
		table.insert(previews, preview)
	end
	function turner.Remove(preview: Preview)
		local index = table.find(previews, preview)
		if index then
			table.remove(previews, index)
		end
	end
	function turner.Stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
	function turner.Start()
		turner.Stop()
		if me:GetAttribute("ReduceArenaEffects") == true then
			rest()
			return
		end
		connection = RunService.RenderStepped:Connect(function()
			local angle = (os.clock() % seconds) / seconds * math.pi * 2
			for _, preview in previews do
				if preview.model.Parent then
					preview.model:PivotTo(preview.base * CFrame.Angles(0, angle + preview.offset, 0))
				end
			end
		end)
	end
	return turner
end

return ChairPreview
