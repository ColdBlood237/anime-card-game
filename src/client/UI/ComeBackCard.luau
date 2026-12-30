--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Input = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Kit = require(script.Parent.PopupKit)
local Art = require(script.Parent.RewardArt)
local ChairPreview = require(script.Parent.ChairPreview)
local OptIn = require(script.Parent.NotificationOptIn)
local C = require(script.Parent.Style).Colors
local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LobbyRequest") :: RemoteEvent

local Card = {}
local function label(
	parent: Instance,
	title: string,
	value: string,
	size: number,
	x: number,
	y: number,
	w: number,
	h: number
): TextLabel
	local item = Kit.text(parent, title, size, C.white, 3)
	item.Position = UDim2.fromOffset(x, y)
	item.Size = UDim2.fromOffset(w, h)
	item.Text = value
	return item
end

local function reward(
	parent: Frame,
	title: string,
	day: number,
	owned: { [string]: boolean },
	x: number,
	later: boolean
): Frame
	local cash, id = Catalog.DailyPrize(day, owned)
	local skin = id and Catalog.GetSkin(id)
	local tile = Kit.frame(parent, title, UDim2.fromOffset(x, 78), UDim2.fromOffset(208, 178))
	Kit.corner(tile, 12)
	Kit.stroke(tile, 4, if later then C.navy else C.yellow)
	Kit.gradient(tile, if later then C.navySoft else C.blueLight, C.navy)
	label(tile, "Day", title, 25, 6, 6, 196, 30)
	local art = Kit.frame(tile, "Reward", UDim2.fromOffset(42, 36), UDim2.fromOffset(124, 104))
	art.BackgroundTransparency = 1
	if skin then
		ChairPreview.new(art, skin.id)
	else
		Art.Image(art, if day % 7 == 0 then "goldchest" elseif day % 7 >= 3 then "cash2" else "cash").Size =
			UDim2.fromScale(1, 1)
	end
	local caption = label(tile, "Prize", if skin then skin.name else "$" .. cash, 29, 6, 136, 196, 35)
	caption.TextColor3 = if later then C.white else C.yellow
	if later then
		local clockIcon = Art.Image(tile, "clock")
		clockIcon.Size = UDim2.fromOffset(32, 32)
		clockIcon.Position = UDim2.fromOffset(168, 40)
	end
	return tile
end

function Card.new()
	-- Its own ScreenGui: the lobby's uses Global ZIndex, where a raised backdrop
	-- draws over its own children and swallows every press on the buttons.
	local gui = Instance.new("ScreenGui")
	gui.Name = "ComeBackCard"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4 -- above the lobby (2) and its top bar pills (3)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = false -- the backdrop covers the whole screen
	local root = Kit.frame(gui, "ComeBack", UDim2.new(), UDim2.fromScale(1, 1))
	root.Visible = false
	root.BackgroundTransparency = 1
	local backdrop = Kit.frame(root, "Backdrop", UDim2.fromScale(-0.5, -0.5), UDim2.fromScale(2, 2))
	backdrop.Active = true
	backdrop.BackgroundColor3 = C.navy
	backdrop.BackgroundTransparency = 0.42
	backdrop.ZIndex = 0
	local panel = Kit.frame(root, "Card", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(480, 370))
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = C.navySoft
	Kit.corner(panel, 16)
	Kit.stroke(panel, 5)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local size = root.AbsoluteSize
		scale.Scale = math.max(0.01, math.min(1.15, (size.X - 18) / 480, (size.Y - 16) / 370))
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local header = Kit.frame(panel, "Header", UDim2.new(), UDim2.fromOffset(480, 66))
	Kit.corner(header, 13)
	Kit.gradient(header, C.blueLight, C.blue)
	Kit.tiles(header)
	local title = label(header, "Title", "", 37, 12, 6, 392, 54)
	title.Font = Enum.Font.FredokaOne
	local body = Kit.frame(panel, "Prizes", UDim2.new(), UDim2.fromScale(1, 1))
	body.BackgroundTransparency = 1
	local hint = label(panel, "Hint", "", 22, 8, 260, 464, 31)
	hint.TextColor3 = C.yellow
	local pending, celebrating, claimed = false, false, false
	local stamp = 0
	local previous: GuiObject? = nil
	local function close()
		stamp += 1
		root.Visible = false
		body:ClearAllChildren()
		if previous and previous.Parent and previous:IsDescendantOf(game) then
			GuiService.SelectedObject = previous
		elseif GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
	local x = Kit.chunky(panel, "Close", "X", Kit.RED, 35, Kit.BUTTON_HOVER, close)
	x.hitbox.Position = UDim2.fromOffset(410, 5)
	x.hitbox.Size = UDim2.fromOffset(64, 56)
	x.hitbox.ZIndex = 5
	-- Keep a 44 px hit target on short landscape screens.
	local function fitClose()
		local edge = math.max(56, math.ceil(44 / scale.Scale))
		x.hitbox.Size = UDim2.fromOffset(edge, edge)
		x.hitbox.Position = UDim2.fromOffset(474 - edge, 5)
		title.Size = UDim2.fromOffset(450 - edge, 54)
	end
	scale:GetPropertyChangedSignal("Scale"):Connect(fitClose)
	local function claim()
		if pending or celebrating then
			return
		end
		hint.Text = ""
		pending = true
		request:FireServer("Daily", "ComeBack")
		local current = stamp
		task.delay(3, function()
			if current == stamp and pending and not celebrating then
				pending = false
				hint.Text = "Please try again."
			end
		end)
	end
	local take = Kit.chunky(panel, "Claim", "CLAIM", Kit.GREEN, 38, Kit.BUTTON_HOVER, claim)
	local ok = Kit.chunky(panel, "OK", "OK", Kit.BLUE, 36, Kit.BUTTON_HOVER, close)
	local remind = Kit.chunky(panel, "Remind", "REMIND ME", Kit.YELLOW, 31, Kit.BUTTON_HOVER, function()
		request:FireServer("RemindPressed")
		OptIn.Prompt()
	end)
	for _, button in { take, ok, remind } do
		button.hitbox.Position = UDim2.fromOffset(72, 296)
		button.hitbox.Size = UDim2.fromOffset(336, 60)
	end
	local bell = Art.Image(remind.visual, "bell")
	bell.Position = UDim2.fromOffset(12, 6)
	bell.Size = UDim2.fromOffset(48, 48)
	bell.ZIndex = 4
	remind.label.Position = UDim2.fromScale(0.57, 0.5)
	remind.label.Size = UDim2.new(1, -74, 1, -10)
	local function buttons()
		take.hitbox.Visible = not claimed
		remind.hitbox.Visible = claimed and OptIn.Available()
		ok.hitbox.Visible = claimed and not remind.hitbox.Visible
		local selected = GuiService.SelectedObject
		if
			Input.PreferredInput == Enum.PreferredInput.Gamepad
			and (not selected or not selected:IsDescendantOf(root) or not selected.Visible)
		then
			GuiService.SelectedObject = if not claimed
				then take.hitbox
				elseif remind.hitbox.Visible then remind.hitbox
				else ok.hitbox
		end
	end
	OptIn.Changed:Connect(function()
		if root.Visible then
			buttons()
		end
	end)
	Input.InputBegan:Connect(function(input: InputObject)
		if
			root.Visible
			and not OptIn.Busy()
			and (
				input.KeyCode == Enum.KeyCode.ButtonB
				or input.KeyCode == Enum.KeyCode.Escape
				or input.KeyCode == Enum.KeyCode.ButtonStart
			)
		then
			close()
		end
	end)
	local function draw(p: { [string]: any })
		body:ClearAllChildren()
		claimed = p.lastDaily == p.day
		local streak = if claimed then p.dailyStreak elseif p.lastDaily == p.day - 1 then p.dailyStreak + 1 else 1
		title.Text = if claimed then "COME BACK TOMORROW!" else "DAILY REWARD"
		hint.Text = ""
		if claimed then
			reward(body, "DAY " .. (streak + 1), streak + 1, p.skins, 136, false)
			local remaining = Catalog.Settings.dailyChairDay - ((streak - 1) % 7 + 1)
			local skin = Catalog.GetSkin(Catalog.Settings.dailyChairSkin)
			if remaining > 1 and skin and not p.skins[skin.id] then
				hint.Text = skin.name .. " chair in " .. remaining .. " days"
			end
		else
			reward(body, "TODAY", streak, p.skins, 22, false)
			reward(body, "TOMORROW", streak + 1, p.skins, 250, true)
		end
		buttons()
	end
	local function show(p: { [string]: any })
		stamp += 1
		previous = GuiService.SelectedObject
		pending, celebrating = false, false
		take.SetText("CLAIM")
		root.Visible = true
		fit()
		fitClose()
		draw(p)
		OptIn.Refresh()
		request:FireServer("CardShown")
	end
	local function update(p: { [string]: any }, notice: string?)
		if not root.Visible or celebrating then
			return
		end
		if pending and p.lastDaily == p.day and not claimed then
			celebrating = true
			local current = stamp
			local tile = body:FindFirstChild("TODAY") :: Frame
			if not Kit.reduced() then
				local pop = Instance.new("UIScale")
				pop.Parent = tile
				Kit.tween(pop, 0.16, { Scale = 1.06 }, Enum.EasingStyle.Back)
			end
			take.SetText("CLAIMED!")
			task.delay(if Kit.reduced() then 0.15 else 0.45, function()
				if current == stamp then
					celebrating, pending = false, false
					take.SetText("CLAIM")
					draw(p)
				end
			end)
		elseif pending and notice then
			pending = false
			hint.Text = notice
		elseif not pending then
			draw(p)
		end
	end
	return { gui = gui, root = root, Show = show, Update = update, Close = close }
end

return Card
