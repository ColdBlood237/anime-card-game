--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LobbyRequest") :: RemoteEvent
local notifications = game:GetService("ExperienceNotificationService")
local OptIn = {}
local changed = Instance.new("BindableEvent")
OptIn.Changed = changed.Event
local busy, eligible = false, false
local version = 0

function OptIn.Busy(): boolean
	return busy
end

function OptIn.Available(): boolean
	return eligible and not busy
end

function OptIn.Refresh()
	version += 1
	local stamp = version
	task.spawn(function()
		local ok, can = pcall(function()
			return notifications:CanPromptOptInAsync()
		end)
		if version == stamp then
			eligible = ok and can == true
			changed:Fire()
		end
	end)
end

function OptIn.Prompt()
	if busy then
		return
	end
	busy = true
	version += 1
	eligible = false
	changed:Fire()
	task.spawn(function()
		local ok, can = pcall(function()
			return notifications:CanPromptOptInAsync()
		end)
		if ok and can and pcall(function()
			notifications:PromptOptIn()
		end) then
			return
		end
		busy = false
		changed:Fire()
	end)
end

notifications.OptInPromptClosed:Connect(function()
	busy = false
	eligible = false
	request:FireServer("OptInClosed")
	changed:Fire()
	OptIn.Refresh()
end)

return OptIn
