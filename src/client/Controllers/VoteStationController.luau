--!strict
-- Challenger Vote station, the player's own view of it (LobbyWorldService builds the gate,
-- board, pads and side sign):
--   * the gold board: NEXT CHALLENGER, both candidates' portraits and names, VS, a
--     two-colour percentage bar and the total, from the server's public tally
--     (ReplicatedStorage.ChallengerVotes: this server, this week);
--   * the pads' prompts (keyboard, gamepad or touch): the first pick of the session
--     opens a small Like & Vote dialog (Cast Vote / Back); later picks vote directly;
--   * a green YOUR VOTE marker over the chosen pad, shown only once the server has
--     confirmed the ballot (the player's ChallengerVote attribute). Nobody else sees it.
-- The server keeps the rules: one vote per player per week (a repeat is ignored).
--
-- Motion, from the reference clip (like_vote.mp4, 60 fps): the board glows steadily (no
-- pulse between 0.67 s and 1.77 s), small sparkles drift at its feet, and stepping onto a
-- pad brings up the standard prompt, which fades in over ~0.06 s (1.17 → 1.23 s). The clip
-- never casts a vote, so the tally slide (0.45 s), the marker pop (0.25 s Back) and the
-- dialog pop (0.2 s Back) are ours. Reduced effects turns sparkles and tweens off.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Config = require(ReplicatedStorage.Shared.Config)
local Art = require(script.Parent.Parent.UI.Art)
local Style = require(script.Parent.Parent.UI.Style)

local C = Style.Colors
local me = Players.LocalPlayer
local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LobbyRequest") :: RemoteEvent

-- Same order as LobbyCatalog.VoteOptions: Storm Sentinel (blue), Solar Striker (gold).
local ACCENTS = { Color3.fromRGB(79, 163, 255), Color3.fromRGB(255, 160, 30) }
local ART = { "ability", "strength" }
local NAVY = C.navy
local BOARD = Vector2.new(680, 427)

local VoteStation = {}

local function reduced(): boolean
	return me:GetAttribute("ReduceArenaEffects") == true
end

local function tween(item: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?): Tween
	local t = TweenService:Create(item, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), props)
	t:Play()
	return t
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Color = color or NAVY
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function gradient(parent: Instance, a: Color3, b: Color3, rotation: number?)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(a, b)
	g.Rotation = rotation or 90
	g.Parent = parent
end

local function outlined(label: TextLabel, thickness: number)
	local s = label:FindFirstChildOfClass("UIStroke")
	if s then
		s.Thickness = thickness
	end
end

local function withCommas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- A candidate portrait: their accent colour, the art sheet emblem and a "flame" frame.
local function portrait(parent: Instance, option: number, size: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Portrait" .. option
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BorderSizePixel = 0
	corner(frame, 10)
	local edge = Instance.new("UIStroke")
	edge.Thickness = math.max(4, size / 22)
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Color = Color3.new(1, 1, 1)
	edge.Parent = frame
	local flame = Instance.new("UIGradient")
	flame.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 70)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 120, 30)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 40, 40)),
	})
	flame.Rotation = 90
	flame.Parent = edge
	local accent = ACCENTS[option]
	gradient(frame, accent:Lerp(Color3.new(1, 1, 1), 0.3), accent:Lerp(NAVY, 0.55))
	local art = Art.Image(frame, ART[option])
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.Size = UDim2.fromScale(0.86, 0.86)
	frame.Parent = parent
	return frame
end

function VoteStation.Start()
	local stations = workspace:WaitForChild("ArenaLobbyStations")
	local station = stations:WaitForChild("ChallengerVote")
	local boardPart = station:WaitForChild("Board") :: BasePart
	local tally = ReplicatedStorage:WaitForChild("ChallengerVotes")

	-- Board -------------------------------------------------------------------------------
	local surface = Instance.new("SurfaceGui")
	surface.Name = "ChallengerBoard"
	surface.Adornee = boardPart
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = BOARD
	surface.LightInfluence = 0
	surface.MaxDistance = 90
	surface.ResetOnSpawn = false
	surface.Parent = me:WaitForChild("PlayerGui")
	local face = Instance.new("Frame")
	face.Size = UDim2.fromScale(1, 1)
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	face.BorderSizePixel = 0
	gradient(face, Color3.fromRGB(255, 224, 142), Color3.fromRGB(219, 170, 77))
	stroke(face, 4, Color3.fromRGB(131, 80, 31))
	face.Parent = surface
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 64)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	gradient(header, Color3.fromRGB(255, 204, 74), Color3.fromRGB(222, 152, 37))
	header.Parent = face
	local headerText = Style.Text(header, "Title", 42, Color3.new(1, 1, 1))
	headerText.Size = UDim2.new(1, -20, 1, -8)
	headerText.Position = UDim2.fromOffset(10, 4)
	headerText.Text = "NEXT CHALLENGER"
	outlined(headerText, 4)

	for option = 1, 2 do
		-- Match the pad centers in LobbyWorldService.
		local x = if option == 1 then 0.21 else 0.79
		local card = portrait(face, option, 172)
		card.AnchorPoint = Vector2.new(0.5, 0)
		card.Position = UDim2.new(x, 0, 0, 105)
		local name = Style.Text(face, "Name" .. option, 24, Color3.new(1, 1, 1))
		name.AnchorPoint = Vector2.new(0.5, 0)
		name.Position = UDim2.new(x, 0, 0, 280)
		name.Size = UDim2.fromOffset(208, 31)
		name.Text = string.upper(Catalog.VoteOptions[option])
	end
	local vs = Style.Text(face, "VS", 54, Color3.new(1, 1, 1))
	vs.AnchorPoint = Vector2.new(0.5, 0)
	vs.Position = UDim2.new(0.5, 0, 0, 115)
	vs.Size = UDim2.fromOffset(200, 58)
	vs.Text = "VS"
	vs.TextColor3 = Color3.fromRGB(255, 232, 127)
	outlined(vs, 5)
	-- Two-colour bar: candidate 1 fills from the left, candidate 2 from the right.
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 178)
	bar.Size = UDim2.fromOffset(218, 42)
	bar.BackgroundColor3 = Color3.fromRGB(70, 76, 100)
	bar.BorderSizePixel = 0
	bar.ClipsDescendants = true
	corner(bar, 8)
	stroke(bar, 3)
	bar.Parent = face
	local fillLeft = Instance.new("Frame")
	fillLeft.Name = "Left"
	fillLeft.BackgroundColor3 = ACCENTS[1]
	fillLeft.BorderSizePixel = 0
	fillLeft.Size = UDim2.fromScale(0.5, 1)
	fillLeft.Parent = bar
	local fillRight = Instance.new("Frame")
	fillRight.Name = "Right"
	fillRight.AnchorPoint = Vector2.new(1, 0)
	fillRight.Position = UDim2.fromScale(1, 0)
	fillRight.BackgroundColor3 = ACCENTS[2]
	fillRight.BorderSizePixel = 0
	fillRight.Size = UDim2.fromScale(0.5, 1)
	fillRight.Parent = bar
	local leftPct = Style.Text(bar, "LeftPct", 24, Color3.new(1, 1, 1))
	leftPct.Position = UDim2.fromOffset(8, 4)
	leftPct.Size = UDim2.new(0.45, -8, 1, -8)
	leftPct.TextXAlignment = Enum.TextXAlignment.Left
	leftPct.ZIndex = 2
	local rightPct = Style.Text(bar, "RightPct", 24, Color3.new(1, 1, 1))
	rightPct.AnchorPoint = Vector2.new(1, 0)
	rightPct.Position = UDim2.new(1, -8, 0, 4)
	rightPct.Size = UDim2.new(0.45, -8, 1, -8)
	rightPct.TextXAlignment = Enum.TextXAlignment.Right
	rightPct.ZIndex = 2
	local empty = Style.Text(bar, "Empty", 20, Color3.new(1, 1, 1))
	empty.Position = UDim2.fromOffset(6, 6)
	empty.Size = UDim2.new(1, -12, 1, -12)
	empty.Text = "NO VOTES YET"
	empty.ZIndex = 2
	local total = Style.Text(face, "Total", 26, NAVY, Style.LabelFont)
	total.AnchorPoint = Vector2.new(0.5, 0)
	total.Position = UDim2.new(0.5, 0, 0, 229)
	total.Size = UDim2.fromOffset(212, 26)
	local totalStroke = total:FindFirstChildOfClass("UIStroke")
	if totalStroke then
		totalStroke.Enabled = false
	end
	local footer = Style.Text(face, "Footer", 32, Color3.new(1, 1, 1))
	footer.Position = UDim2.fromOffset(25, 356)
	footer.Size = UDim2.new(1, -50, 0, 44)

	-- Displayed numbers (tweened toward the tally).
	local shown = { Instance.new("NumberValue"), Instance.new("NumberValue") }
	local motions: { Tween } = {}
	local function draw()
		local a, b = shown[1].Value, shown[2].Value
		local sum = a + b
		local hasVotes = sum > 0.5
		empty.Visible = not hasVotes
		leftPct.Visible = hasVotes
		rightPct.Visible = hasVotes
		local share = if hasVotes then a / sum else 0.5
		fillLeft.Size = UDim2.fromScale(share, 1)
		fillRight.Size = UDim2.fromScale(1 - share, 1)
		fillLeft.BackgroundColor3 = if hasVotes then ACCENTS[1] else Color3.fromRGB(110, 116, 140)
		fillRight.BackgroundColor3 = if hasVotes then ACCENTS[2] else Color3.fromRGB(90, 96, 120)
		local leftShare = math.floor(share * 100 + 0.5)
		leftPct.Text = leftShare .. "%"
		rightPct.Text = (100 - leftShare) .. "%"
		local count = math.floor(sum + 0.5)
		total.Text = if hasVotes
			then withCommas(count) .. (if count == 1 then " VOTE" else " VOTES")
			else "BE THE FIRST TO VOTE!"
	end
	for _, value in shown do
		value.Changed:Connect(draw)
	end
	local function showTally(animate: boolean)
		for _, t in motions do
			t:Cancel()
		end
		table.clear(motions)
		for option = 1, 2 do
			local target = (tally:GetAttribute("Votes" .. option) or 0) :: number
			if animate and not reduced() then
				table.insert(motions, tween(shown[option], 0.45, { Value = target }))
			else
				shown[option].Value = target
			end
		end
		draw()
	end
	tally:GetAttributeChangedSignal("Votes1"):Connect(function()
		showTally(true)
	end)
	tally:GetAttributeChangedSignal("Votes2"):Connect(function()
		showTally(true)
	end)
	showTally(false)

	-- Pads: prompts, YOUR VOTE markers ----------------------------------------------------
	local prompts: { [number]: ProximityPrompt } = {}
	local markers: { [number]: BillboardGui } = {}
	for option = 1, 2 do
		local pad = station:WaitForChild("Pad" .. option) :: BasePart
		prompts[option] = pad:WaitForChild("VotePrompt"):WaitForChild("ChallengerPrompt") :: ProximityPrompt
		local marker = Instance.new("BillboardGui")
		marker.Name = "YourVote" .. option
		marker.Adornee = pad:WaitForChild("NameTag") :: Attachment
		marker.StudsOffsetWorldSpace = Vector3.new(0, -0.55, 0) -- just under the name, as in the reference
		marker.Size = UDim2.new(2.4, 28, 0.42, 8)
		marker.MaxDistance = 45
		marker.LightInfluence = 0
		marker.ResetOnSpawn = false
		marker.Enabled = false
		marker.Parent = me.PlayerGui
		local text = Style.Text(marker, "Text", 40, C.green)
		text.Size = UDim2.fromScale(1, 1)
		text.Text = "✓ YOUR VOTE"
		outlined(text, 3)
		local pop = Instance.new("UIScale")
		pop.Parent = text
		markers[option] = marker
	end

	local myVote = 0
	local pending: number? = nil
	local function showVote(animate: boolean)
		local vote = (me:GetAttribute("ChallengerVote") or 0) :: number
		local changed = vote ~= myVote
		myVote = vote
		pending = nil
		for option = 1, 2 do
			local mine = vote == option
			markers[option].Enabled = mine
			prompts[option].ActionText = if vote ~= 0 then "Already Voted" else "Vote"
			if mine and changed and animate and not reduced() then
				local pop =
					markers[option]:FindFirstChildOfClass("TextLabel"):FindFirstChildOfClass("UIScale") :: UIScale
				pop.Scale = 0.5
				tween(pop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end
		if not Config.ChallengerVotingEnabled then
			footer.Text = "COMING SOON"
			footer.TextColor3 = C.yellow
		elseif vote ~= 0 then
			footer.Text = "✓ YOUR VOTE: " .. string.upper(Catalog.VoteOptions[vote])
			footer.TextColor3 = C.green
		else
			footer.Text = "Pick a pad to vote · one vote a week"
			footer.TextColor3 = Color3.new(1, 1, 1)
		end
	end
	me:GetAttributeChangedSignal("ChallengerVote"):Connect(function()
		showVote(true)
	end)
	showVote(false)

	-- Sparkles follow the reduced-effects setting (locally).
	local function applyEffects()
		for _, emitter in station:GetDescendants() do
			if emitter:IsA("ParticleEmitter") then
				emitter.Enabled = not reduced()
			end
		end
		if reduced() then
			for _, t in motions do
				t:Cancel()
			end
			showTally(false)
		end
	end
	me:GetAttributeChangedSignal("ReduceArenaEffects"):Connect(applyEffects)
	applyEffects()

	if not Config.ChallengerVotingEnabled then
		return
	end

	-- Like & Vote dialog (first pick of the session) ---------------------------------------
	local dialogGui = Instance.new("ScreenGui")
	dialogGui.Name = "LikeVote"
	dialogGui.ResetOnSpawn = false
	dialogGui.DisplayOrder = 30
	dialogGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	dialogGui.Enabled = false
	dialogGui.Parent = me.PlayerGui
	local dim = Instance.new("TextButton") -- swallows taps behind the dialog
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = NAVY
	dim.BackgroundTransparency = 0.55
	dim.Parent = dialogGui
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(420, 240)
	panel.BackgroundColor3 = Color3.new(1, 1, 1)
	panel.BorderSizePixel = 0
	corner(panel, 14)
	stroke(panel, 4)
	gradient(panel, Color3.fromRGB(44, 62, 130), NAVY)
	panel.Parent = dialogGui
	local fit = Instance.new("UIScale")
	fit.Parent = panel
	local dialogHeader = Instance.new("Frame")
	dialogHeader.Size = UDim2.new(1, 0, 0, 46)
	dialogHeader.BackgroundColor3 = Color3.new(1, 1, 1)
	dialogHeader.BorderSizePixel = 0
	corner(dialogHeader, 14)
	gradient(dialogHeader, Color3.fromRGB(255, 226, 90), Color3.fromRGB(242, 168, 20))
	dialogHeader.Parent = panel
	local dialogTitle = Style.Text(dialogHeader, "Title", 34, Color3.new(1, 1, 1))
	dialogTitle.Size = UDim2.new(1, -20, 1, -6)
	dialogTitle.Position = UDim2.fromOffset(10, 3)
	dialogTitle.Text = "LIKE & VOTE"
	outlined(dialogTitle, 4)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(18, 60)
	holder.Size = UDim2.fromOffset(104, 104)
	holder.Parent = panel
	local chosenName = Style.Text(panel, "Name", 28, C.yellow)
	chosenName.Position = UDim2.fromOffset(136, 58)
	chosenName.Size = UDim2.fromOffset(266, 34)
	chosenName.TextXAlignment = Enum.TextXAlignment.Left
	local copy = Style.Text(panel, "Copy", 20, Color3.new(1, 1, 1), Style.LabelFont)
	copy.Position = UDim2.fromOffset(136, 96)
	copy.Size = UDim2.fromOffset(266, 66)
	copy.TextXAlignment = Enum.TextXAlignment.Left
	copy.TextWrapped = true
	copy.Text = "Enjoying the game? Give it a thumbs-up on the Roblox game page."
	local castButton = Style.Button(panel, "CastVote", "Cast Vote", "green", function() end)
	castButton.button.Position = UDim2.fromOffset(196, 174)
	castButton.button.Size = UDim2.fromOffset(206, 54)
	local backButton = Style.Button(panel, "Back", "Back", "blue", function() end)
	backButton.button.Position = UDim2.fromOffset(18, 174)
	backButton.button.Size = UDim2.fromOffset(160, 54)

	local chosen = 0
	local reminderShown = false -- once per player per session
	local function closeDialog()
		dialogGui.Enabled = false
		holder:ClearAllChildren()
	end
	local function castVote(option: number)
		if myVote ~= 0 or pending then
			return
		end
		pending = option
		request:FireServer("Vote", option) -- the marker waits for the server's answer
		task.delay(4, function()
			if pending == option then
				pending = nil
			end
		end)
	end
	local function openDialog(option: number)
		chosen = option
		holder:ClearAllChildren()
		local card = portrait(holder, option, 104)
		card.Position = UDim2.fromOffset(0, 0)
		chosenName.Text = string.upper(Catalog.VoteOptions[option])
		chosenName.TextColor3 = ACCENTS[option]:Lerp(Color3.new(1, 1, 1), 0.3)
		local view = dialogGui.AbsoluteSize
		fit.Scale = if view.X > 0 then math.min(1, view.X * 0.92 / 420, view.Y * 0.86 / 240) else 1
		dialogGui.Enabled = true
		if not reduced() then
			local scale = fit.Scale
			fit.Scale = scale * 0.85
			tween(fit, 0.2, { Scale = scale }, Enum.EasingStyle.Back)
		end
	end
	castButton.button.Activated:Connect(function()
		local option = chosen
		closeDialog()
		castVote(option)
	end)
	backButton.button.Activated:Connect(closeDialog)
	dim.Activated:Connect(closeDialog)
	me:GetAttributeChangedSignal("InCardMatch"):Connect(closeDialog)

	-- Already voted: a short personal note above the pads.
	local note = Instance.new("BillboardGui")
	note.Name = "VoteNote"
	note.Size = UDim2.new(5, 60, 0.6, 14)
	note.StudsOffsetWorldSpace = Vector3.new(0, 0.75, 0) -- above the pressed pad's name
	note.LightInfluence = 0
	note.Enabled = false
	note.ResetOnSpawn = false
	note.Parent = me.PlayerGui
	local noteText = Style.Text(note, "Text", 30, Color3.new(1, 1, 1))
	noteText.Size = UDim2.fromScale(1, 1)
	noteText.Text = "You already voted this week!"
	local noteSeq = 0
	local function alreadyVoted(option: number)
		note.Adornee = station:FindFirstChild("Pad" .. option):FindFirstChild("NameTag") :: Attachment
		noteSeq += 1
		local seq = noteSeq
		note.Enabled = true
		task.delay(2.5, function()
			if seq == noteSeq then
				note.Enabled = false
			end
		end)
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		local option = prompt:GetAttribute("VoteOption")
		if prompt.Name ~= "ChallengerPrompt" or (option ~= 1 and option ~= 2) then
			return
		end
		if myVote ~= 0 then
			alreadyVoted(option :: number)
		elseif not reminderShown then
			reminderShown = true
			openDialog(option :: number)
		else
			castVote(option :: number)
		end
	end)
end

return VoteStation
