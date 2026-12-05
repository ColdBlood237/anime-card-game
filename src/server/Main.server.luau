--!strict
-- Server entry point. Loads every ModuleScript in Services, calls Init on all
-- of them first, then Start. Add a new system by adding a module to Services.

local Services = script.Parent:WaitForChild("Services")

local loaded = {}

for _, module in Services:GetChildren() do
	if module:IsA("ModuleScript") then
		local service = require(module) :: any
		loaded[module.Name] = service
	end
end

for name, service in loaded do
	if type(service.Init) == "function" then
		local ok, err = pcall(service.Init)
		if not ok then
			warn(`[Server] {name}.Init failed: {err}`)
		end
	end
end

for _, service in loaded do
	if type(service.Start) == "function" then
		task.spawn(service.Start)
	end
end
