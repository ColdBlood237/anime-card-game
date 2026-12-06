--!strict
-- Server entry point. Loads every ModuleScript in Services, calls Init on all
-- of them first, then Start. Add a new system by adding a module to Services.

local Services = script.Parent:WaitForChild("Services")

local loaded = {}

for _, module in Services:GetChildren() do
	if module:IsA("ModuleScript") then
		-- pcall: one module failing to load must not stop the others.
		local ok, result = pcall(require, module)
		if ok then
			loaded[module.Name] = result :: any
		else
			warn(`[Server] {module.Name} failed to load: {result}`)
		end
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
