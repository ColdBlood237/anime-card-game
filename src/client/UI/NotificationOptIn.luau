--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LobbyRequest") :: RemoteEvent
local notifications = game:GetService("ExperienceNotificationService")
local me = Players.LocalPlayer
local OptIn = {}
local changed = Instance.new("BindableEvent")
OptIn.Changed = changed.Event
local busy, eligible = false, false
local answered = false -- the prompt was already shown this session: don't ask again
local version = 0

function OptIn.Busy(): boolean
	return busy
end

-- CanPromptOptInAsync can stay true after the player says yes, so the server's reading of
-- their real preference (NotificationsOn) decides too.
function OptIn.Available(): boolean
	return eligible and not busy and not answered and me:GetAttribute("NotificationsOn") ~= true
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
	if busy or answered then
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
	answered = true
	request:FireServer("OptInClosed")
	changed:Fire()
end)
me:GetAttributeChangedSignal("NotificationsOn"):Connect(function()
	changed:Fire()
end)

return OptIn
