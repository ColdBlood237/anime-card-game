--!strict
-- Custom loading screen (ReplicatedFirst). This is the one LocalScript outside
-- StarterPlayerScripts.Client: ReplicatedFirst code must be its own script.
--
-- Shown from the first frame: a deep-navy screen with the game's title, one character card
-- that changes about five times a second, a progress bar with a status line and a
-- percentage, and a SKIP button after ~2.3 s. Then a quick fade into the lobby.
-- Measured on the reference clip (loading_screen.mp4, 5.4 → 11.6 s):
--   cards     a new card every ~0.2 s; a card whose image hasn't loaded shows its rarity
--             border and name on the dark fill first, then the image pops in (7.6 → 7.7 s).
--   SKIP      appears ~2.3 s after the screen (7.7 s), fades in.
--   end       "Ready!", a short hold, then a ~0.4 s fade (11.2 → 11.6 s).
--
-- Progress is one 0–100 value that only moves forward:
--   0–15 %    "Loading assets X/Y": ContentProvider:PreloadAsync on the UI sheets and the
--             card portraits (from ReplicatedStorage.PublicCardIndex; it has no stats).
--   15–95 %   "Preparing the table…": game loaded, character, lobby HUD, first profile
--             (LobbyController sets the player's LobbyReady attribute).
--   100 %     "Ready!", then the fade. The player's LoadingDone attribute tells the lobby
--             it can open join popups.
-- SKIP finishes at once; loading carries on in the background. A hard timeout finishes the
-- screen even if something never arrives.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local STUDIO = RunService:IsStudio()
local TIMEOUT = if STUDIO then 8 else 25 -- finish no matter what after this many seconds
local INDEX_WAIT = if STUDIO then 1 else 5 -- how long to wait for the card list before preloading
local PRELOAD_CAP = if STUDIO then 1.5 else 10 -- "Loading assets" never holds the bar longer
local SWAP_SECONDS = 0.2
local SKIP_AFTER = 2.3
local DEFAULT_TITLE = "ANIME CARD GAME"
-- UI image sheets used by the lobby (client/UI/*Art.luau).
local SHEETS = {
	"rbxassetid://116426301127887",
	"rbxassetid://86718235610813",
	"rbxassetid://86486999051797",
	"rbxassetid://86717991391219",
	"rbxassetid://84720606161384",
}

local NAVY_TOP = Color3.fromHex("0B1A4A")
local NAVY_MID = Color3.fromHex("06102E")
local NAVY_BOTTOM = Color3.fromHex("040A1E")
local CARD_FILL = Color3.fromHex("0A1235")
local TRACK = Color3.fromHex("14204A")
local TRACK_HOVER = Color3.fromHex("22336E")
local FILL_LEFT = Color3.fromHex("3D8BFF")
local FILL_RIGHT = Color3.fromHex("9FD0FF")
local STATUS_GREY = Color3.fromHex("C9D2E8")
-- Card borders: gold, purple, light blue, pale blue-white (as in the clip).
local BORDER: { [string]: Color3 } = {
	legendary = Color3.fromHex("FFC21A"),
	epic = Color3.fromHex("A66BFF"),
	rare = Color3.fromHex("6FC0FF"),
	common = Color3.fromHex("D8E4FF"),
}

local function tween(instance: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?): Tween
	local t = TweenService:Create(instance, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), goal)
	t:Play()
	return t
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function label(parent: Instance, name: string, maxSize: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = color
	l.TextScaled = true
	l.Parent = parent
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize
	limit.MinTextSize = 8
	limit.Parent = l
	return l
end

-- Screen -------------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "LoadingScreen"
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 10000
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- One CanvasGroup so the whole screen fades as one.
local root = Instance.new("CanvasGroup")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = Color3.new(1, 1, 1)
root.BorderSizePixel = 0
root.Active = true -- swallow clicks while loading
root.Parent = gui
local backdrop = Instance.new("UIGradient")
backdrop.Rotation = 90
backdrop.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, NAVY_TOP),
	ColorSequenceKeypoint.new(0.5, NAVY_MID),
	ColorSequenceKeypoint.new(1, NAVY_BOTTOM),
})
backdrop.Parent = root

gui.Parent = playerGui
ReplicatedFirst:RemoveDefaultLoadingScreen()

-- Hide Roblox's chat, player list and backpack while loading; restored afterwards.
local coreState: { [Enum.CoreGuiType]: boolean } = {}
for _, kind in Enum.CoreGuiType:GetEnumItems() do
	if kind ~= Enum.CoreGuiType.All then
		local ok, enabled = pcall(function()
			return StarterGui:GetCoreGuiEnabled(kind)
		end)
		if ok then
			coreState[kind] = enabled
		end
	end
end
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
end)

-- Title: the game's name from Config.GameTitle (it fades in once Config has replicated).
local title = label(root, "Title", 64, Color3.new(1, 1, 1))
title.AnchorPoint = Vector2.new(0.5, 0.5)
title.Position = UDim2.fromScale(0.5, 0.11)
title.Size = UDim2.fromScale(0.9, 0.06)
title.TextTransparency = 1
title.Text = ""

-- Card: 3:4, rounded, rarity border + soft glow, portrait filling it, name on a dark fade.
local cardHolder = Instance.new("Frame")
cardHolder.Name = "Card"
cardHolder.AnchorPoint = Vector2.new(0.5, 0.5)
cardHolder.Position = UDim2.fromScale(0.5, 0.4)
cardHolder.Size = UDim2.fromScale(1, 0.34)
cardHolder.BackgroundTransparency = 1
cardHolder.Parent = root
local ratio = Instance.new("UIAspectRatioConstraint")
ratio.AspectRatio = 3 / 4
ratio.DominantAxis = Enum.DominantAxis.Height
ratio.Parent = cardHolder
local cardScale = Instance.new("UIScale")
cardScale.Parent = cardHolder
local glow = Instance.new("Frame")
glow.Name = "Glow"
glow.AnchorPoint = Vector2.new(0.5, 0.5)
glow.Position = UDim2.fromScale(0.5, 0.5)
glow.Size = UDim2.new(1, 8, 1, 8)
glow.BackgroundTransparency = 1
glow.Parent = cardHolder
corner(glow, UDim.new(0, 14))
local glowStroke = stroke(glow, 5, BORDER.common, 0.78)
local card = Instance.new("Frame")
card.Name = "Fill"
card.Size = UDim2.fromScale(1, 1)
card.BackgroundColor3 = CARD_FILL
card.BorderSizePixel = 0
card.Parent = cardHolder
corner(card, UDim.new(0, 10))
local border = stroke(card, 2, BORDER.common)
local portrait = Instance.new("ImageLabel")
portrait.Name = "Portrait"
portrait.Size = UDim2.fromScale(1, 1)
portrait.BackgroundTransparency = 1
portrait.ScaleType = Enum.ScaleType.Crop
portrait.ImageTransparency = 1
portrait.Parent = card
corner(portrait, UDim.new(0, 10))
local fade = Instance.new("Frame")
fade.Name = "NameFade"
fade.AnchorPoint = Vector2.new(0, 1)
fade.Position = UDim2.fromScale(0, 1)
fade.Size = UDim2.fromScale(1, 0.32)
fade.BackgroundColor3 = Color3.fromHex("050A1C")
fade.BorderSizePixel = 0
fade.ZIndex = 2
fade.Parent = card
corner(fade, UDim.new(0, 10))
local fadeGradient = Instance.new("UIGradient")
fadeGradient.Rotation = 90
fadeGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.55, 0.35),
	NumberSequenceKeypoint.new(1, 0.15),
})
fadeGradient.Parent = fade
local cardName = label(card, "Name", 20, Color3.new(1, 1, 1))
cardName.AnchorPoint = Vector2.new(0.5, 1)
cardName.Position = UDim2.new(0.5, 0, 1, -6)
cardName.Size = UDim2.new(1, -12, 0.12, 0)
cardName.ZIndex = 3
cardName.Text = ""

-- Progress bar: pill track, light-blue fill with a sliding highlight, status + percentage.
local barArea = Instance.new("Frame")
barArea.Name = "Progress"
barArea.AnchorPoint = Vector2.new(0.5, 0)
barArea.Position = UDim2.fromScale(0.5, 0.64)
barArea.Size = UDim2.fromScale(0.42, 0.055)
barArea.BackgroundTransparency = 1
barArea.Parent = root
local barLimit = Instance.new("UISizeConstraint")
barLimit.MinSize = Vector2.new(240, 30)
barLimit.Parent = barArea
local track = Instance.new("Frame")
track.Name = "Track"
track.Size = UDim2.fromScale(1, 0.24)
track.BackgroundColor3 = TRACK
track.BorderSizePixel = 0
track.Parent = barArea
corner(track, UDim.new(1, 0))
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.new(1, 1, 1)
fill.BorderSizePixel = 0
fill.ClipsDescendants = true
fill.Parent = track
corner(fill, UDim.new(1, 0))
local fillGradient = Instance.new("UIGradient")
fillGradient.Color = ColorSequence.new(FILL_LEFT, FILL_RIGHT)
fillGradient.Parent = fill
local shine = Instance.new("Frame")
shine.Name = "Shine"
shine.AnchorPoint = Vector2.new(0.5, 0)
shine.Position = UDim2.fromScale(-0.3, 0)
shine.Size = UDim2.fromScale(0.35, 1)
shine.BackgroundColor3 = Color3.new(1, 1, 1)
shine.BorderSizePixel = 0
shine.Parent = fill
local shineGradient = Instance.new("UIGradient")
shineGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0.55),
	NumberSequenceKeypoint.new(1, 1),
})
shineGradient.Parent = shine
TweenService:Create(
	shine,
	TweenInfo.new(1.5, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
	{ Position = UDim2.fromScale(1.3, 0) }
):Play()
local status = label(barArea, "Status", 18, STATUS_GREY)
status.Position = UDim2.fromScale(0, 0.42)
status.Size = UDim2.fromScale(0.75, 0.5)
status.TextXAlignment = Enum.TextXAlignment.Left
status.Text = "Loading assets…"
local percent = label(barArea, "Percent", 18, STATUS_GREY)
percent.AnchorPoint = Vector2.new(1, 0)
percent.Position = UDim2.fromScale(1, 0.42)
percent.Size = UDim2.fromScale(0.25, 0.5)
percent.TextXAlignment = Enum.TextXAlignment.Right
percent.Text = "0%"

-- SKIP: small dark-blue pill under the bar; touch target stays >= 44 px tall.
local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.AnchorPoint = Vector2.new(0.5, 0)
skip.Position = UDim2.fromScale(0.5, 0.74)
skip.Size = UDim2.fromScale(0.08, 0.045)
skip.BackgroundColor3 = TRACK
skip.AutoButtonColor = false
skip.Font = Enum.Font.GothamBold
skip.Text = "SKIP"
skip.TextColor3 = Color3.new(1, 1, 1)
skip.TextScaled = true
skip.Visible = false
skip.Parent = root
corner(skip, UDim.new(1, 0))
local skipStroke = stroke(skip, 1, FILL_RIGHT)
local skipSize = Instance.new("UISizeConstraint")
skipSize.MinSize = Vector2.new(96, 44)
skipSize.Parent = skip
local skipText = Instance.new("UITextSizeConstraint")
skipText.MaxTextSize = 18
skipText.Parent = skip
local skipPad = Instance.new("UIPadding")
skipPad.PaddingTop = UDim.new(0.22, 0)
skipPad.PaddingBottom = UDim.new(0.22, 0)
skipPad.Parent = skip

-- State --------------------------------------------------------------------------------------
local finished = false
local phase = 1 -- 1 assets, 2 preparing, 3 ready
local assetsDone, assetsTotal = 0, #SHEETS
local milestones, MILESTONES = 0, 4
local shown, target = 0, 0
local loaded: { [string]: boolean } = {} -- content ids that finished preloading
local entries: { StringValue } = {}
local cursor = 0
local connections: { RBXScriptConnection } = {}

local function setStatus()
	if phase == 1 then
		status.Text = string.format("Loading assets %d/%d", assetsDone, assetsTotal)
	elseif phase == 2 then
		status.Text = "Preparing the table…"
	else
		status.Text = "Ready!"
	end
end

-- Eased, forward-only progress.
table.insert(
	connections,
	RunService.RenderStepped:Connect(function(dt: number)
		if phase == 1 then
			target = math.max(target, 15 * assetsDone / math.max(assetsTotal, 1))
		elseif phase == 2 then
			-- Each milestone lifts the floor; between them the bar creeps toward the next one.
			local base = 15 + 80 * milestones / MILESTONES
			local cap = math.max(base, 15 + 80 * (milestones + 1) / MILESTONES - 3)
			target = math.max(target, base, math.min(target + dt * 5, cap))
		else
			target = 100
		end
		shown = math.max(shown, shown + (target - shown) * math.min(1, dt * 8))
		if target - shown < 0.05 then
			shown = target
		end
		fill.Size = UDim2.fromScale(shown / 100, 1)
		percent.Text = string.format("%d%%", math.floor(shown + 0.5))
		setStatus()
	end)
)

-- Cards --------------------------------------------------------------------------------------
local pulse: Tween? = TweenService:Create(
	border,
	TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	{ Transparency = 0.75 }
)
if pulse then
	pulse:Play() -- empty card with a pulsing border until the card list arrives
end

local function imageReady()
	portrait.ImageTransparency = if portrait.IsLoaded and portrait.Image ~= "" then 0 else 1
end
table.insert(connections, portrait:GetPropertyChangedSignal("IsLoaded"):Connect(imageReady))

local function showCard(item: StringValue)
	if pulse then
		pulse:Cancel()
		pulse = nil
		border.Transparency = 0
	end
	local rarity = item:GetAttribute("Rarity")
	local color = BORDER[if type(rarity) == "string" then rarity else "common"] or BORDER.common
	border.Color = color
	glowStroke.Color = color
	cardName.Text = item.Value
	local image = item:GetAttribute("Portrait")
	portrait.Image = if type(image) == "string" then image else ""
	local x, y, size = item:GetAttribute("RectX"), item:GetAttribute("RectY"), item:GetAttribute("RectSize")
	if type(x) == "number" and type(y) == "number" and type(size) == "number" then
		portrait.ImageRectOffset = Vector2.new(x, y)
		portrait.ImageRectSize = Vector2.new(size, size)
	else
		portrait.ImageRectOffset = Vector2.zero
		portrait.ImageRectSize = Vector2.zero
	end
	imageReady() -- not loaded yet: border + name on the dark fill, the image pops in later
	cardScale.Scale = 0.94
	tween(cardScale, 0.1, { Scale = 1 })
end

-- Prefer a card whose portrait already finished preloading; fall back to the next one.
local function nextCard(): StringValue?
	if #entries == 0 then
		return nil
	end
	for _ = 1, math.min(#entries, 12) do
		cursor = cursor % #entries + 1
		local image = entries[cursor]:GetAttribute("Portrait")
		if type(image) == "string" and loaded[image] then
			return entries[cursor]
		end
	end
	return entries[cursor]
end

task.spawn(function()
	while not finished do
		local item = nextCard()
		if item and item.Parent then
			showCard(item)
		end
		task.wait(SWAP_SECONDS)
	end
end)

-- Finish -------------------------------------------------------------------------------------
local function finish(skipped: boolean)
	if finished then
		return
	end
	finished = true
	phase = 3
	setStatus()
	task.spawn(function()
		if not skipped then
			task.wait(0.3)
		end
		root.Active = false -- never block input once closing
		skip.Visible = false
		local out = tween(root, 0.4, { GroupTransparency = 1 })
		out.Completed:Wait()
		for _, c in connections do
			c:Disconnect()
		end
		gui:Destroy()
		for kind, enabled in coreState do
			pcall(function()
				StarterGui:SetCoreGuiEnabled(kind, enabled)
			end)
		end
		player:SetAttribute("LoadingDone", true)
	end)
end

table.insert(
	connections,
	skip.MouseEnter:Connect(function()
		tween(skip, 0.1, { BackgroundColor3 = TRACK_HOVER })
		tween(skipStroke, 0.1, { Color = Color3.new(1, 1, 1) })
	end)
)
table.insert(
	connections,
	skip.MouseLeave:Connect(function()
		tween(skip, 0.1, { BackgroundColor3 = TRACK })
		tween(skipStroke, 0.1, { Color = FILL_RIGHT })
	end)
)
table.insert(
	connections,
	skip.Activated:Connect(function()
		finish(true)
	end)
)
task.delay(SKIP_AFTER, function()
	if finished then
		return
	end
	skip.Visible = true
	skip.BackgroundTransparency = 1
	skip.TextTransparency = 1
	skipStroke.Transparency = 1
	tween(skip, 0.2, { BackgroundTransparency = 0, TextTransparency = 0 })
	tween(skipStroke, 0.2, { Transparency = 0 })
end)
task.delay(TIMEOUT, function()
	finish(false)
end)

-- Title from Config (it lives in ReplicatedStorage, which arrives after this script runs).
task.spawn(function()
	local text = DEFAULT_TITLE
	local shared = ReplicatedStorage:WaitForChild("Shared", 4)
	local config = shared and shared:WaitForChild("Config", 2)
	if config and config:IsA("ModuleScript") then
		local ok, result = pcall(require, config)
		if ok and type(result) == "table" and type(result.GameTitle) == "string" then
			text = result.GameTitle
		end
	end
	title.Text = text
	tween(title, 0.25, { TextTransparency = 0 })
end)

-- Phase 1: preload the UI sheets and the card portraits ----------------------------------------
local preloadDone = false
task.spawn(function()
	local ids = table.clone(SHEETS)
	local seen: { [string]: boolean } = {}
	for _, id in ids do
		seen[id] = true
	end
	local index = ReplicatedStorage:WaitForChild("PublicCardIndex", INDEX_WAIT)
	if index then
		for _, item in index:GetChildren() do
			if item:IsA("StringValue") then
				table.insert(entries, item)
				local image = item:GetAttribute("Portrait")
				if type(image) == "string" and image ~= "" and not seen[image] then
					seen[image] = true
					table.insert(ids, image)
				end
			end
		end
		-- Shuffle so every join shows a different run of cards.
		for i = #entries, 2, -1 do
			local j = math.random(i)
			entries[i], entries[j] = entries[j], entries[i]
		end
	end
	assetsTotal = #ids
	pcall(function()
		ContentProvider:PreloadAsync(ids, function(contentId: string, result: Enum.AssetFetchStatus)
			assetsDone = math.min(assetsDone + 1, assetsTotal)
			if result == Enum.AssetFetchStatus.Success then
				loaded[contentId] = true
			end
		end)
	end)
	preloadDone = true
end)

-- Phase 2: real readiness milestones -----------------------------------------------------------
task.spawn(function()
	local started = os.clock()
	while not preloadDone and not finished and os.clock() - started < PRELOAD_CAP do
		task.wait(0.05)
	end
	if finished then
		return
	end
	phase = 2 -- portraits keep loading in the background
	local function milestone(wait: () -> ())
		task.spawn(function()
			pcall(wait)
			milestones += 1
			if milestones >= MILESTONES then
				finish(false)
			end
		end)
	end
	milestone(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
	end)
	milestone(function()
		if not player.Character then
			player.CharacterAdded:Wait()
		end
	end)
	milestone(function()
		playerGui:WaitForChild("ArenaLobby", TIMEOUT)
	end)
	milestone(function()
		while player:GetAttribute("LobbyReady") ~= true and not finished do
			player:GetAttributeChangedSignal("LobbyReady"):Wait()
		end
	end)
end)
