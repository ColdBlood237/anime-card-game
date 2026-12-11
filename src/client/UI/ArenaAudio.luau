--!strict
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

-- Original UI sound effects. Source WAVs live in assets/ui/audio.
local IDS = {
	bid = "rbxassetid://127846722463284",
	sold = "rbxassetid://102402140410222",
	assign = "rbxassetid://83639527964034",
	whoosh = "rbxassetid://108031378149826",
	clash = "rbxassetid://79259940190850",
	punch = "rbxassetid://125203126955674",
	win = "rbxassetid://139007839652305",
}

local enabled = true
local changed = Instance.new("BindableEvent")
local master = Instance.new("SoundGroup")
master.Name = "ArenaGameAudio"
master.Volume = 1
master.Parent = SoundService

local mix = Instance.new("SoundGroup")
mix.Name = "ArenaSound"
mix.Volume = 0.65
mix.Parent = master

local movement = Instance.new("SoundGroup")
movement.Name = "CharacterMovement"
movement.Volume = 1
movement.Parent = master

-- Roblox's avatar Foley is local to each client. Keep its original levels and
-- playback state so loops resume correctly when the game mix is unmuted.
local function routeCharacterSound(item: Instance)
	if not item:IsA("Sound") or not string.find(item.SoundId, "rbxasset://sounds/", 1, true) then
		return
	end
	local root = item.Parent
	local character = if root and root.Name == "HumanoidRootPart" then root.Parent else nil
	if character and character:IsA("Model") and Players:GetPlayerFromCharacter(character) then
		item.SoundGroup = movement
	end
end
workspace.DescendantAdded:Connect(routeCharacterSound)
for _, player in Players:GetPlayers() do
	local character = player.Character
	if character then
		for _, item in character:GetDescendants() do
			routeCharacterSound(item)
		end
	end
end

local sounds: { [string]: Sound } = {}
local preload: { Instance } = {}
for name, id in IDS do
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.SoundGroup = mix
	sound.Parent = mix
	sounds[name] = sound
	table.insert(preload, sound)
end
task.spawn(function()
	pcall(ContentProvider.PreloadAsync, ContentProvider, preload)
end)

local ArenaAudio = { Changed = changed.Event }

function ArenaAudio.Play(cue: string, gain: number?): boolean
	local sound = sounds[cue]
	if enabled and sound and sound.IsLoaded then
		sound:Stop()
		sound.Volume = 0.5 * (gain or 1)
		sound:Play()
		return true
	end
	return false
end

function ArenaAudio.IsOn(): boolean
	return enabled
end

function ArenaAudio.CreateSpatial(cue: string, parent: BasePart, distance: number, volume: number): Sound?
	local id = IDS[cue]
	if not id then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = cue
	sound.SoundId = id
	sound.SoundGroup = mix
	sound.RollOffMinDistance = 5
	sound.RollOffMaxDistance = distance
	sound.Volume = volume
	sound.Parent = parent
	return sound
end

function ArenaAudio.SetOn(on: boolean)
	if enabled == on then
		return
	end
	enabled = on
	master.Volume = if on then 1 else 0
	if on then
		ArenaAudio.Play("assign")
	else
		for _, sound in sounds do
			sound:Stop()
		end
	end
	changed:Fire(on)
end

function ArenaAudio.Toggle()
	ArenaAudio.SetOn(not ArenaAudio.IsOn())
end

return ArenaAudio
