--!strict
-- Example controller: proves the client side is running. Delete when you add real ones.

local Players = game:GetService("Players")

local HelloController = {}

function HelloController.Init() end

function HelloController.Start()
	print(`[Client] Hello, {Players.LocalPlayer.Name}!`)
end

return HelloController
