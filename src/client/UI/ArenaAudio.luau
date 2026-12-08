--!strict
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

-- Original UI sound effects. Source WAVs live in assets/ui/audio.
local IDS = {
	bid = "rbxassetid://127846722463284",
	sold = "rbxassetid://102402140410222",
	assign = "rbxassetid://83639527964034",
	clash = "rbxassetid://79259940190850",
	win = "rbxassetid://139007839652305",
}

local levels = {
	{ label = "On", volume = 0.65 },
	{ label = "Quiet", volume = 0.30 },
	{ label = "Off", volume = 0 },
}
local currentLevel = 1
local mix = Instance.new("SoundGroup")
mix.Name = "ArenaSound"
mix.Volume = levels[currentLevel].volume
mix.Parent = SoundService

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

local ArenaAudio = {}

function ArenaAudio.Play(cue: string)
	local sound = sounds[cue]
	if mix.Volume > 0 and sound and sound.IsLoaded then
		sound:Stop()
		sound:Play()
	end
end

function ArenaAudio.GetLevel(): string
	return levels[currentLevel].label
end

function ArenaAudio.Cycle()
	currentLevel = currentLevel % #levels + 1
	mix.Volume = levels[currentLevel].volume
	if mix.Volume == 0 then
		for _, sound in sounds do
			sound:Stop()
		end
	else
		ArenaAudio.Play("assign")
	end
end

return ArenaAudio
