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
local SETTLE_SECONDS = 5 -- after the prompt closes, time for the server to read the answer
local settling = 0 -- counts closed prompts whose answer isn't known yet
local version = 0

function OptIn.Busy(): boolean
	return busy
end

-- CanPromptOptInAsync can stay true after the player says yes, so the server's reading of
-- their real preference (NotificationsOn) decides too.
function OptIn.Available(): boolean
	return eligible and not busy and settling == 0 and me:GetAttribute("NotificationsOn") ~= true
end

-- The bell stays for everyone whose notifications are off, even while Roblox won't show its
-- prompt again (30 days after a no). Before the server has read it, eligibility decides.
function OptIn.ShowBell(): boolean
	local on = me:GetAttribute("NotificationsOn")
	return not busy and settling == 0 and (on == false or (on == nil and eligible))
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

function OptIn.Prompt(onUnavailable: (() -> ())?)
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
		if onUnavailable then
			onUnavailable()
		end
	end)
end

notifications.OptInPromptClosed:Connect(function()
	busy = false
	eligible = false
	settling += 1
	request:FireServer("OptInClosed")
	changed:Fire()
	task.delay(SETTLE_SECONDS, function()
		settling -= 1
		OptIn.Refresh()
	end)
end)
me:GetAttributeChangedSignal("NotificationsOn"):Connect(function()
	changed:Fire()
end)

return OptIn
