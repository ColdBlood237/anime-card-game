--!strict
-- Client entry point. Loads every ModuleScript in Controllers, calls Init on
-- all of them first, then Start. Add a new client system by adding a module.

local Controllers = script.Parent:WaitForChild("Controllers")

local loaded = {}

for _, module in Controllers:GetChildren() do
	if module:IsA("ModuleScript") then
		-- pcall: one module failing to load must not stop the others.
		local ok, result = pcall(require, module)
		if ok then
			loaded[module.Name] = result :: any
		else
			warn(`[Client] {module.Name} failed to load: {result}`)
		end
	end
end

for name, controller in loaded do
	if type(controller.Init) == "function" then
		local ok, err = pcall(controller.Init)
		if not ok then
			warn(`[Client] {name}.Init failed: {err}`)
		end
	end
end

for _, controller in loaded do
	if type(controller.Start) == "function" then
		task.spawn(controller.Start)
	end
end
