--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local ChairModels = require(ReplicatedStorage.Shared.ChairModels)
local RankingDisplay = require(script.Parent.RankingDisplay)
local Progression = require(script.Parent.ProgressionService)
local Cards = require(script.Parent.Parent.Data.Cards)
local updated = ReplicatedStorage.Remotes.LobbyUpdated :: RemoteEvent
local effects = ReplicatedStorage.Remotes.MatchEffect :: RemoteEvent

local LobbyWorld = {}

local PANELS = {
	{ "Skins", "CHAIR SHOWROOM", -31, -15 },
	{ "Shop", "EXCLUSIVES & BUNDLES", -26, 13 },
	{ "Wheel", "PRIZE WHEEL", 28, -15 },
	{ "Free", "FREE GIFT", 28, 12 },
	{ "Vote", "SUPPORT & VOTE", -17, -23 },
	{ "Feedback", "MAILBOX", 0, -23 },
	{ "Toy", "FOAM GLOVE", -26, 19 },
	{ "Ranks", "LEADERBOARDS", 0, 15 },
}

local function makeSign(parent: Instance, name: string, position: Vector3, width: number, height: number, text: string)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored, part.CanCollide, part.CanTouch = true, false, false
	part.Size = Vector3.new(2.4, 0.6, 2.4)
	part.Position = position
	part.Color = Color3.fromRGB(31, 107, 255)
	part.Material = Enum.Material.Neon
	part.Parent = parent

	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(width, height)
	board.StudsOffset = Vector3.new(0, 2.55, 0)
	board.MaxDistance = 36
	board.AlwaysOnTop = true
	board:AddTag("ArenaBillboard")
	board.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(11, 22, 64)
	label.BackgroundTransparency = 0.16
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.Parent = board
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 9)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromHex("4FA3FF")
	stroke.Thickness = 2
	stroke.Parent = label
	return part, label
end

local function buildMailbox(base: Part, label: TextLabel)
	base.Name = "FeedbackMailbox"
	base.Material = Enum.Material.SmoothPlastic
	base.Color = Color3.fromRGB(11, 22, 64)
	base.Size = Vector3.new(2.4, 0.3, 1.8)
	local sign = label.Parent :: BillboardGui
	sign.StudsOffset = Vector3.new(0, 3.75, 0)

	-- The front faces the center aisle. Small accents mark the mail slot and handle.
	local pieces = {
		{
			name = "Post",
			size = Vector3.new(0.45, 1.45, 0.45),
			at = Vector3.new(0, 0.8, 0),
			color = Color3.fromRGB(11, 22, 64),
		},
		{
			name = "Box",
			size = Vector3.new(2.25, 1.35, 1.4),
			at = Vector3.new(0, 2, 0),
			color = Color3.fromRGB(31, 107, 255),
		},
		{
			name = "Lid",
			size = Vector3.new(2.42, 0.23, 1.52),
			at = Vector3.new(0, 2.71, 0),
			color = Color3.fromRGB(79, 163, 255),
		},
		{
			name = "Slot",
			size = Vector3.new(1.46, 0.22, 0.09),
			at = Vector3.new(0, 2.22, 0.74),
			color = Color3.fromRGB(11, 22, 64),
		},
		{
			name = "Handle",
			size = Vector3.new(0.48, 0.13, 0.15),
			at = Vector3.new(0, 1.76, 0.76),
			color = Color3.fromRGB(255, 210, 31),
		},
	}
	for _, spec in pieces do
		local item = Instance.new("Part")
		item.Name = spec.name
		item.Size = spec.size
		item.Position = base.Position + spec.at
		item.Color = spec.color
		item.Anchored, item.CanCollide, item.CanTouch, item.CanQuery = true, false, false, false
		item.Parent = base
	end
end

local function attachNameplate(player: Player, character: Model)
	local head = character:WaitForChild("Head", 5)
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "ArenaTitle"
	gui.MaxDistance = 32
	gui.Size = UDim2.fromOffset(180, 34)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.45, 0)
	gui.AlwaysOnTop = true
	gui:AddTag("ArenaBillboard")
	gui.Parent = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.TextStrokeTransparency = 0.15
	label.TextColor3 = Color3.fromRGB(255, 210, 31)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Size = UDim2.fromScale(1, 1)
	label.Parent = gui
	local function show()
		local streak = player:GetAttribute("LobbyStreak") or 0
		local leader = player:GetAttribute("LobbyStreakLeader") == true
		label.Text = string.format(
			"%s%s · $%s",
			if leader then "★ " else "",
			player:GetAttribute("LobbyTitle") or "Rookie",
			player:GetAttribute("LobbyCash") or 0
		)
		if (streak :: number) > 1 then
			label.Text ..= " · " .. tostring(streak) .. "W"
		end
	end
	show()
	local connections = {}
	for _, attr in { "LobbyStreak", "LobbyTitle", "LobbyCash", "LobbyStreakLeader" } do
		table.insert(connections, player:GetAttributeChangedSignal(attr):Connect(show))
	end
	gui.Destroying:Connect(function()
		for _, con in connections do
			con:Disconnect()
		end
	end)
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		attachNameplate(player, character)
	end)
	local character = player.Character
	if character then
		task.spawn(attachNameplate, player, character)
	end
end

local function giveToy(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if
		not backpack
		or backpack:FindFirstChild("Foam Glove")
		or (player.Character and player.Character:FindFirstChild("Foam Glove"))
	then
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = "Foam Glove"
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Ball
	handle.Color = Color3.fromRGB(255, 210, 31)
	handle.Material = Enum.Material.SmoothPlastic
	handle.Size = Vector3.new(0.75, 0.75, 0.75)
	handle.Massless, handle.CanCollide, handle.CanTouch = true, false, false
	handle.Parent = tool
	local last = -3
	tool.Activated:Connect(function()
		local character = player.Character
		if not character or tool.Parent ~= character or player:GetAttribute("InCardMatch") or os.clock() - last < 3 then
			return
		end
		last = os.clock()
		local origin = character:GetPivot().Position
		for _, other in Players:GetPlayers() do
			local target = other.Character
			if
				target
				and not other:GetAttribute("InCardMatch")
				and (target:GetPivot().Position - origin).Magnitude < 8
			then
				effects:FireClient(other, "Bonk")
			end
		end
	end)
	tool.Parent = backpack
end

function LobbyWorld.Init()
	local index = Instance.new("Folder")
	index.Name = "PublicCardIndex"
	for _, card in Cards.GetUniverseCards(nil) do
		local item = Instance.new("StringValue")
		item.Name = card.id
		item.Value = card.name
		item:SetAttribute("Series", card.anime)
		item:SetAttribute("Portrait", card.image)
		item:SetAttribute("Tier", Cards.GetTier(card))
		if card.imageRect then
			item:SetAttribute("RectX", card.imageRect.x)
			item:SetAttribute("RectY", card.imageRect.y)
			item:SetAttribute("RectSize", card.imageRect.size)
		end
		item.Parent = index
	end
	index.Parent = ReplicatedStorage
end

function LobbyWorld.Start()
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	local folder = Instance.new("Folder")
	folder.Name = "ArenaLobbyStations"
	folder.Parent = workspace
	local anchor = workspace:FindFirstChild("ArenaLobbyAnchor", true)
	local origin = if anchor and anchor:IsA("BasePart") then anchor.Position else Vector3.new(0, 0, 0)
	local casino = workspace:FindFirstChild("Casino")
	local art = casino and casino:FindFirstChild("Lobby Art")
	local gallery = art and art:FindFirstChild("Showroom")
	local counter = gallery and gallery:FindFirstChild("Counter")
	local kiosks = art and art:FindFirstChild("Rankings")
	local stations = art and art:FindFirstChild("Concourse Stations")
	local labels = {}
	for _, spec in PANELS do
		local page, title = spec[1] :: string, spec[2] :: string
		local pos = origin + Vector3.new(spec[3] :: number, 0.6, spec[4] :: number)
		local display = stations and stations:FindFirstChild(page)
		local stationAnchor = display and display:FindFirstChild("PromptAnchor")
		if page == "Skins" and counter and counter:IsA("BasePart") then
			pos = counter.Position + Vector3.new(0, 0.45, 0)
		elseif page == "Ranks" and kiosks then
			pos = Vector3.new(-42, 1.5, -37)
		elseif stationAnchor and stationAnchor:IsA("BasePart") then
			pos = stationAnchor.Position
		end
		local part, label = makeSign(folder, page, pos, 160, 42, title)
		if page == "Skins" and counter then
			-- The authored counter supplies the geometry in the enlarged casino.
			part.Transparency = 1
		end
		if stationAnchor then
			part.Transparency = 1
			label.Visible = false
		end
		labels[page] = label
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = if page == "Feedback" then "Write feedback" else "Open"
		prompt.ObjectText = title
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 8
		if page == "Feedback" then
			buildMailbox(part, label)
			local mount = Instance.new("Attachment")
			mount.Name = "MailboxPromptMount"
			mount.Position = Vector3.new(0, 1.65, 0.82)
			mount.Parent = part
			prompt.Parent = mount
		else
			prompt.Parent = part
		end
		prompt.Triggered:Connect(function(player)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if
				root
				and root:IsA("BasePart")
				and (root.Position - part.Position).Magnitude < 12
				and not player:GetAttribute("InCardMatch")
			then
				if page == "Toy" then
					giveToy(player)
				else
					updated:FireClient(player, { openPage = page })
				end
			end
		end)
		if page == "Wheel" then
			makeSign(folder, "GrandPrize", pos + Vector3.new(4, 0, -2), 140, 42, "GRAND PRIZE\nFROST SHRINE CHAIR")
			if art and art:FindFirstChild("Prism Prize Wheel") then
				continue
			end
			local center = pos + Vector3.new(0, 3.6, -2)
			local dial = Instance.new("Part")
			dial.Name = "PrizeWheel"
			dial.Shape = Enum.PartType.Cylinder
			dial.Size = Vector3.new(0.45, 5.2, 5.2)
			dial.CFrame = CFrame.new(center) * CFrame.Angles(0, math.pi / 2, 0)
			dial.Color = Color3.fromRGB(11, 22, 64)
			dial.Anchored, dial.CanCollide = true, false
			dial.Parent = folder
			for i = 1, #Catalog.Prizes do
				local angle = i * 2 * math.pi / #Catalog.Prizes
				local marker = Instance.new("Part")
				marker.Name = Catalog.Prizes[i].name
				marker.Shape = Enum.PartType.Ball
				marker.Size = Vector3.new(0.66, 0.66, 0.66)
				marker.Position = center + Vector3.new(math.sin(angle) * 2, math.cos(angle) * 2, -0.31)
				marker.Color = Color3.fromHSV(i / #Catalog.Prizes, 0.78, 0.95)
				marker.Anchored, marker.CanCollide = true, false
				marker.Parent = dial
			end
		elseif page == "Skins" and not gallery then
			for i = 2, #Catalog.Skins do
				local skin = Catalog.Skins[i]
				local pivot = CFrame.new(pos + Vector3.new((i - 4.5) * 2.7, 1.8, -3))
				ChairModels.Create(skin.id, pivot).Parent = folder
			end
		end
	end

	local rankings = {}
	local displays = {}
	for i, entry in
		{
			{ "Cash", "cash" },
			{ "Wins", "wins" },
			{ "Streaks", "bestStreak" },
			{ "Playtime", "playtime" },
			{
				"Tower",
				"floor",
			},
		}
	do
		local panel = kiosks and kiosks:FindFirstChild(entry[2])
		if panel and panel:IsA("BasePart") then
			displays[entry[2]] = RankingDisplay.Create(panel, "TOP " .. string.upper(entry[1]), entry[2])
			continue
		end
		local _, label = makeSign(folder, entry[1], origin + Vector3.new((i - 3) * 6, 2, 20), 139, 125, "")
		local leader = Instance.new("ImageLabel")
		leader.Name = "FirstPlace"
		leader.BackgroundColor3 = Color3.fromRGB(11, 22, 64)
		leader.Position = UDim2.new(0.5, -19, 0, -39)
		leader.Size = UDim2.fromOffset(38, 38)
		leader.Visible = false
		leader.Parent = label
		rankings[entry[2]] = { label = label, title = entry[1], leader = leader }
	end
	while true do
		local leader: Player? = nil
		local best = 1
		for _, player in Players:GetPlayers() do
			local streak = player:GetAttribute("LobbyStreak") or 0
			if (streak :: number) > best then
				best, leader = streak :: number, player
			end
		end
		for _, player in Players:GetPlayers() do
			player:SetAttribute("LobbyStreakLeader", player == leader)
		end
		local _, refresh = Catalog.GetStock(os.time())
		local left = math.max(0, refresh - os.time())
		labels.Skins.Text = string.format("CHAIR SHOWROOM\nNEW STOCK %02d:%02d", math.floor(left / 60), left % 60)
		local current = Progression.GetRankings()
		for key, update in displays do
			update(current[key])
		end
		for key, info in rankings do
			local lines = { "TOP " .. string.upper(info.title) }
			for i, entry in current[key] or {} do
				if i > 5 then
					break
				end
				table.insert(
					lines,
					string.format(
						"%d. %s · %s",
						i,
						entry.name,
						if key == "playtime" then math.floor(entry.score / 60) .. "m" else tostring(entry.score)
					)
				)
			end
			info.label.Text = table.concat(lines, "\n")
			local first = current[key] and current[key][1]
			info.leader.Visible = first ~= nil and type(first.userId) == "number" and first.userId > 0
			if info.leader.Visible then
				info.leader.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", first.userId)
			end
		end
		task.wait(1)
	end
end

return LobbyWorld
