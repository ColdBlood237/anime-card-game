--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Style = require(script.Parent.Parent.UI.Style)
local CardView = require(script.Parent.Parent.UI.CardView)
local MenuTile = require(script.Parent.Parent.UI.MenuTile)
local OfferSlot = require(script.Parent.Parent.UI.OfferSlot)
local PlusButton = require(script.Parent.Parent.UI.PlusButton)
local TopPill = require(script.Parent.Parent.UI.TopPill)
local Config = require(ReplicatedStorage.Shared.Config)
local ToolCheckout = require(script.Parent.Parent.UI.ToolCheckout)
local Theme = require(script.Parent.Parent.UI.Theme)
local C = Style.Colors
local me = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local request = remotes.LobbyRequest :: RemoteEvent
local tableRequest = remotes.TableAction :: RemoteEvent
local Lobby = {}

local PAGES = {
	"Free",
	"Shop",
	"Skins",
	"Titles",
	"Index",
	"Profile",
	"Daily",
	"Quests",
	"Ranks",
	"Wheel",
	"Vote",
	"Feedback",
	"Watch",
}
local BOARD_NAMES =
	{ cash = "Cash", wins = "Wins", bestStreak = "Streaks", floor = "Tower floors", playtime = "Playtime" }
local gui = Instance.new("ScreenGui")
gui.Name = "ArenaLobby"
gui.ResetOnSpawn = false
gui.DisplayOrder = 2
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- clear of the notch and of the Roblox top bar

-- Left rail: the four big menu tiles (see MenuTile.luau), sized to the screen.
local nav = Theme.MakeFrame(gui, "Menu", nil, 0)
nav.Position = UDim2.fromOffset(14, 58)
local TILES = {
	{ page = "Free", icon = "gift", top = Color3.fromRGB(190, 130, 255), bottom = Color3.fromRGB(112, 60, 220) },
	{ page = "Shop", icon = "basket", top = Color3.fromRGB(255, 214, 90), bottom = Color3.fromRGB(240, 140, 20) },
	{ page = "Skins", icon = "chair", top = Color3.fromRGB(110, 180, 255), bottom = Color3.fromRGB(31, 90, 230) },
	{ page = "Titles", icon = "book", top = Color3.fromRGB(110, 230, 120), bottom = Color3.fromRGB(24, 150, 60) },
}
local TILE_GAP = 8
local menuTiles: { [string]: MenuTile.Tile } = {}

local panel = Style.Panel(gui, "LobbyPanel", C.blue, C.navy, 14)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.53, 0.48)
panel.Size = UDim2.fromScale(0.65, 0.76)
panel.Visible = false
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(720, 550)
limit.Parent = panel

local heading = Style.Text(panel, "Title", 29, C.white)
heading.Position = UDim2.fromOffset(10, 3)
heading.Size = UDim2.new(1, -75, 0, 38)
local list = Instance.new("ScrollingFrame")
list.Name = "Items"
list.Position = UDim2.fromOffset(9, 49)
list.Size = UDim2.new(1, -18, 1, -59)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.CanvasSize = UDim2.fromOffset(0, 0)
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = panel

-- Bottom-left wallet: "FRIENDS BOOST: +X%" [+] over [cash] $1,234 [+]. Built below,
-- once invite() and openPage() exist; render() fills in the numbers.
local wallet = Theme.MakeFrame(gui, "Wallet", nil, 0)
local boostLabel: TextLabel
local balanceLabel: TextLabel
local notice = Style.Text(gui, "Notice", 21, C.yellow)
notice.AnchorPoint = Vector2.new(0.5, 1)
notice.Position = UDim2.fromScale(0.53, 0.98)
notice.Size = UDim2.new(0.60, 0, 0, 48)
notice.TextWrapped = true
local state: { [string]: any } = {}
local opened: string? = nil
local ranking = "wins"
local wheelDial: Frame? = nil
local countdown: TextLabel? = nil
local lastWatchRefresh = 0
local noticeSeq = 0
local focusOffer: string? = nil -- offer to highlight (and scroll to) when the Shop opens
local scrollToFocus = false
local tableButtons = Theme.MakeFrame(gui, "Waiting", nil, 0)
tableButtons.AnchorPoint = Vector2.new(0.5, 1)
tableButtons.Position = UDim2.fromScale(0.55, 0.88)
tableButtons.Size = UDim2.new(0.76, 0, 0, 106)
local waiting = Style.Text(tableButtons, "Mode", 23, C.yellow)
waiting.Size = UDim2.new(1, 0, 0, 48)
local render: () -> ()
local pillsGui: ScreenGui? = nil
local pages: Frame
local rail: Frame
local navButtons: { [string]: Style.Button } = {}

local function toast(message: string)
	noticeSeq += 1
	local seq = noticeSeq
	notice.Text = message
	task.delay(4, function()
		if seq == noticeSeq then
			notice.Text = ""
		end
	end)
end

local function invite()
	local ok, allowed = pcall(SocialService.CanSendGameInviteAsync, SocialService, me)
	if ok and allowed then
		local openedPrompt = pcall(SocialService.PromptGameInvite, SocialService, me)
		if openedPrompt then
			return
		end
	end
	toast("Invites are unavailable here.")
end

local feedbackOpen = false
local function writeFeedback()
	if feedbackOpen then
		return
	end
	if RunService:IsStudio() then
		toast("Open the published game in Roblox to test written feedback.")
		return
	end
	feedbackOpen = true
	local ok = pcall(function()
		SocialService:PromptFeedbackSubmissionAsync()
	end)
	feedbackOpen = false
	if not ok then
		toast("Roblox could not open the feedback form. Try again later.")
	end
end

local function openPage(page: string?)
	if page ~= "Shop" then
		focusOffer = nil
	end
	opened = page
	panel.Visible = page ~= nil
	list.CanvasPosition = Vector2.zero
	render()
	if page then
		request:FireServer("Snapshot")
	end
end

-- Wallet rows (see the comment where `wallet` is declared).
local function hudText(parent: Instance, name: string, size: number, color: Color3): TextLabel
	local label = Style.Text(parent, name, size, color)
	label.TextScaled = false
	label.TextSize = size
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, size + 6)
	local sizeLimit = label:FindFirstChildOfClass("UITextSizeConstraint")
	if sizeLimit then
		sizeLimit:Destroy()
	end
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Thickness = 4
	end
	return label
end
local function hudRow(name: string, order: number, gap: number): Frame
	local row = Theme.MakeFrame(wallet, name, nil, 0)
	row.LayoutOrder = order
	row.AutomaticSize = Enum.AutomaticSize.XY
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = row
	return row
end
do
	wallet.AnchorPoint = Vector2.new(0, 1)
	wallet.AutomaticSize = Enum.AutomaticSize.XY
	local stack = Instance.new("UIListLayout")
	stack.SortOrder = Enum.SortOrder.LayoutOrder
	stack.Padding = UDim.new(0, 2)
	stack.Parent = wallet
	local walletScale = Instance.new("UIScale")
	walletScale.Parent = wallet

	local boostRow = hudRow("Boost", 1, 10)
	boostLabel = hudText(boostRow, "BoostText", 36, C.yellow)
	boostLabel.LayoutOrder = 1
	local invitePlus = PlusButton.new(boostRow, "InviteFriends", "yellow", invite)
	invitePlus.hitbox.LayoutOrder = 2
	invitePlus.hitbox.Size = UDim2.fromOffset(48, 48)

	local cashRow = hudRow("Cash", 2, 8)
	local icon = Instance.new("ImageLabel")
	icon.Name = "CashIcon"
	icon.BackgroundTransparency = 1
	icon.Image = "rbxassetid://131462996962337" -- offer atlas, cash stack cell (OfferSlot.luau)
	icon.ImageRectOffset = Vector2.new(256, 256)
	icon.ImageRectSize = Vector2.new(256, 256)
	icon.Size = UDim2.fromOffset(64, 64)
	icon.LayoutOrder = 1
	icon.Parent = cashRow
	balanceLabel = hudText(cashRow, "Balance", 56, Color3.fromRGB(150, 255, 60))
	balanceLabel.LayoutOrder = 2
	local shopPlus = PlusButton.new(cashRow, "CashShop", "green", function()
		openPage("Shop")
	end)
	shopPlus.hitbox.LayoutOrder = 3
	shopPlus.hitbox.Size = UDim2.fromOffset(48, 48)

	-- Bottom-left, scaled down on small screens; on touch screens it starts to the right
	-- of the movement joystick so neither + sits under the thumb controls.
	local function layoutWallet()
		local size = gui.AbsoluteSize
		if size.Y < 1 then
			return
		end
		walletScale.Scale = math.clamp(size.Y / 760, 0.62, 1)
		local x = 14
		if UserInputService.TouchEnabled then
			local touch = me.PlayerGui:FindFirstChild("TouchGui")
			local stick = touch and touch:FindFirstChild("ThumbstickFrame", true)
			x = if stick
					and stick:IsA("GuiObject")
					and stick.Visible
				then math.floor(stick.AbsolutePosition.X + stick.AbsoluteSize.X + 8)
				else 150
		end
		wallet.Position = UDim2.new(0, x, 1, -8)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutWallet)
	task.defer(layoutWallet)
	task.delay(2, layoutWallet) -- the touch controls appear a moment after spawning
end

-- 3280 -> "3,280"
local function withCommas(n: number): string
	local text = tostring(math.floor(n))
	local sign, digits = string.match(text, "^(%-?)(%d+)$")
	if not digits then
		return text
	end
	local grouped = string.reverse((string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")))
	return sign .. (string.gsub(grouped, "^,", ""))
end

local exits = Style.Button(panel, "Close", "CLOSE", "red", function()
	openPage(nil)
end)
exits.button.Position = UDim2.new(1, -63, 0, 5)
exits.button.Size = UDim2.fromOffset(58, 38)

local function addRow(text: string, label: string?, action: (() -> ())?, swatch: Color3?)
	local row = Theme.MakeFrame(list, "Row", C.navy, 7)
	row.Size = UDim2.new(1, -9, 0, 48)
	if swatch then
		local chip = Theme.MakeFrame(row, "Swatch", swatch, 5)
		chip.Position = UDim2.fromOffset(5, 9)
		chip.Size = UDim2.fromOffset(30, 30)
	end
	local caption = Style.Text(row, "Caption", 18, C.white, Style.LabelFont)
	caption.Text = text
	caption.TextXAlignment = Enum.TextXAlignment.Left
	caption.TextWrapped = true
	local x = if swatch then 42 else 8
	caption.Position = UDim2.fromOffset(x, 3)
	caption.Size = UDim2.new(if action then 0.70 else 1, -x - 4, 1, -6)
	if action and label then
		local control = Style.Button(row, "Action", label, "blue", action)
		control.button.Position = UDim2.new(0.70, 0, 0, 2)
		control.button.Size = UDim2.new(0.30, -3, 1, -4)
	end
	return row, caption
end

local function buttonRow(text: string, label: string, action: string, argument: any?, color: Color3?)
	return addRow(text, label, function()
		request:FireServer(action, argument)
	end, color)
end

local function timeLeft(seconds: number): string
	seconds = math.max(0, seconds)
	return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function showCatalog()
	local folder = ReplicatedStorage:FindFirstChild("PublicCardIndex")
	local items = if folder then folder:GetChildren() else {}
	table.sort(items, function(a, b)
		local first, second = tostring(a:GetAttribute("Series")), tostring(b:GetAttribute("Series"))
		if first == second and a:IsA("StringValue") and b:IsA("StringValue") then
			return a.Value < b.Value
		end
		return first < second
	end)
	for _, item in items do
		if item:IsA("StringValue") then
			local series = item:GetAttribute("Series") :: string
			local tier = item:GetAttribute("Tier") :: string
			local size = item:GetAttribute("RectSize")
			local imageRect = if type(size) == "number"
				then { x = item:GetAttribute("RectX") :: number, y = item:GetAttribute("RectY") :: number, size = size }
				else nil
			local row = addRow(item.Value .. " · " .. series .. " · " .. tier, nil, nil, C.navy)
			local portrait = CardView.CreatePortrait({
				id = item.Name,
				name = item.Value,
				anime = series,
				image = item:GetAttribute("Portrait") :: string,
				imageRect = imageRect,
				tier = tier,
			})
			portrait.Position = UDim2.fromOffset(5, 6)
			portrait.Size = UDim2.fromOffset(32, 36)
			portrait.Parent = row
		end
	end
end

local function createWheel()
	local row = Theme.MakeFrame(list, "Wheel", C.navy, 10)
	row.Size = UDim2.new(1, -9, 0, 164)
	local dial = Theme.MakeFrame(row, "Dial", C.navySoft, 80)
	dial.AnchorPoint = Vector2.new(0.5, 0.5)
	dial.Position = UDim2.fromScale(0.5, 0.53)
	dial.Size = UDim2.fromOffset(137, 137)
	Theme.AddStroke(dial, 3, C.yellow)
	wheelDial = dial
	for i, prize in Catalog.Prizes do
		local angle = (i - 1) * 2 * math.pi / #Catalog.Prizes
		local chip = Theme.MakeFrame(dial, prize.name, Color3.fromHSV(i / #Catalog.Prizes, 0.78, 0.92), 16)
		chip.AnchorPoint = Vector2.new(0.5, 0.5)
		chip.Position = UDim2.fromScale(0.5 + 0.35 * math.sin(angle), 0.5 - 0.35 * math.cos(angle))
		chip.Size = UDim2.fromOffset(26, 26)
		local number = Style.Text(chip, "Number", 15, C.white)
		number.Size = UDim2.fromScale(1, 1)
		number.Text = tostring(i)
	end
	local arrow = Style.Text(row, "Pointer", 21, C.yellow)
	arrow.AnchorPoint = Vector2.new(0.5, 0)
	arrow.Position = UDim2.fromScale(0.5, 0)
	arrow.Size = UDim2.fromOffset(26, 24)
	arrow.Text = "▼"
end

function render()
	local p = state.profile
	boostLabel.Text = string.format("FRIENDS BOOST: +%d%%", state.friendBoost or 0)
	balanceLabel.Text = if p then "$" .. withCommas(p.cash) else "…"
	local active = me:GetAttribute("InCardMatch") == true or me:GetAttribute("InTower") == true
	local matchGui = me.PlayerGui:FindFirstChild("MatchUI")
	gui.Enabled = not active and not (matchGui and matchGui:IsA("ScreenGui") and matchGui.Enabled)
	if pillsGui then
		pillsGui.Enabled = gui.Enabled
	end
	nav.Visible = not panel.Visible
	rail.Visible = not panel.Visible
	pages.Visible = not panel.Visible
	tableButtons.Visible = not panel.Visible and me:GetAttribute("WaitingTable") ~= nil
	waiting.Text = string.format(
		"%s · %s/%s",
		me:GetAttribute("WaitingMode") or "Duel",
		me:GetAttribute("TableOccupancy") or 0,
		me:GetAttribute("TableSeats") or 2
	)

	if not panel.Visible then
		return
	end
	local scroll = list.CanvasPosition
	wheelDial = nil
	countdown = nil
	list:ClearAllChildren()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.Parent = list
	heading.Text = if opened == "Feedback" then "MAILBOX" else string.upper(opened or "")
	if opened == "Feedback" then
		addRow("Send a suggestion or report a bug to the developers.", "Write", writeFeedback)
		addRow("For a bug, include what you were doing and how to reproduce it.")
	end
	if not p then
		if opened == "Feedback" then
			return
		end
		addRow("Your profile is still loading.")
		return
	end
	if opened == "Skins" then
		local _, label = addRow("Fresh stock in " .. timeLeft((state.refresh or os.time()) - os.time()))
		countdown = label
		for _, skin in Catalog.Skins do
			if p.skins[skin.id] then
				if p.skin == skin.id then
					addRow(skin.name .. " · Equipped", nil, nil, skin.color)
				else
					buttonRow(skin.name, "Equip", "Buy", skin.id, skin.color)
				end
			elseif table.find(state.stock or {}, skin.id) then
				buttonRow(skin.name, "$" .. skin.price, "Buy", skin.id, skin.color)
			else
				addRow(skin.name .. " · Out of stock", nil, nil, skin.color)
			end
		end
	elseif opened == "Shop" then
		addRow(
			"Match Tool Credits · " .. tostring(me:GetAttribute("MatchToolCredits") or 0) .. " owned",
			if ToolCheckout.Available() then "Robux" else "Unavailable",
			function()
				local issue = ToolCheckout.Prompt()
				if issue then
					toast(issue)
				end
			end
		)
		addRow("Cosmetics and progression boosts use game cash.")
		for _, offer in Catalog.Offers do
			local title = offer.name .. " · " .. offer.description
			local row
			if p.offers[offer.id] or p.boosts[offer.id] then
				row = addRow(title .. " · Owned")
			else
				row = buttonRow(title, "$" .. offer.price, "Buy", offer.id)
			end
			if offer.id == focusOffer then
				-- Opened from a rail offer: highlight it and bring it into view once.
				Theme.AddStroke(row, 3, C.yellow)
				if scrollToFocus then
					scrollToFocus = false
					task.defer(function()
						if row.Parent then
							local y = row.AbsolutePosition.Y - list.AbsolutePosition.Y + list.CanvasPosition.Y
							list.CanvasPosition = Vector2.new(0, math.max(0, y - 8))
						end
					end)
				end
			end
		end
	elseif opened == "Titles" then
		for _, title in Catalog.Titles do
			if p.title == title.id then
				addRow(title.name .. " · Equipped")
			elseif p.wins >= title.wins then
				buttonRow(title.name, "Equip", "Title", title.id)
			else
				addRow(title.name .. " · " .. title.wins .. " wins required")
			end
		end
		if p.offers.vip and p.title ~= "vip" then
			buttonRow("VIP", "Equip", "Title", "vip")
		end
	elseif opened == "Index" then
		showCatalog()
	elseif opened == "Profile" then
		addRow(me.DisplayName .. " · " .. tostring(me:GetAttribute("LobbyTitle") or "Rookie"))
		addRow(string.format("%d matches  /  %d wins  /  %d best streak", p.matches, p.wins, p.bestStreak))
		addRow(string.format("Tower floor %d  /  %d minutes played", p.floor, math.floor(p.playtime / 60)))
		addRow("Friends boost +" .. (state.friendBoost or 0) .. "%", "Invite", invite)
	elseif opened == "Daily" then
		addRow("Daily streak: " .. p.dailyStreak)
		if p.lastDaily == math.floor(os.time() / 86400) then
			addRow("Claimed today. Resets at midnight UTC.")
		else
			buttonRow("Daily cash and a free spin", "Claim", "Daily", nil)
		end
	elseif opened == "Free" then
		if state.gift then
			addRow("You claimed this session's gift.")
		elseif os.time() < (state.giftAt or 0) then
			local _, label = addRow("Free gift in " .. timeLeft(state.giftAt - os.time()))
			countdown = label
		else
			buttonRow("100 cash and a spin", "Claim", "Gift", nil)
		end
	elseif opened == "Quests" then
		for _, quest in Catalog.Quests do
			local count = math.min(p.quests[quest.id] or 0, quest.target)
			local caption = string.format("%s · %d/%d · $%d", quest.name, count, quest.target, quest.cash)
			if p.claims[quest.id] or count < quest.target then
				addRow(caption .. (if p.claims[quest.id] then " · Claimed" else ""))
			else
				buttonRow(caption, "Claim", "Quest", quest.id)
			end
		end
	elseif opened == "Wheel" then
		createWheel()
		buttonRow("Prize wheel · " .. p.spins .. " spins", "Spin", "Spin", nil)
		buttonRow("Buy a spin", "$80", "Buy", "spin")
		for i, prize in Catalog.Prizes do
			local chance = if p.boosts.lucky then (if i == 4 then 2 else 1) / 6 else 1 / 5
			addRow(string.format("%d. %s · %.1f%%", i, prize.name, chance * 100))
		end
	elseif opened == "Ranks" then
		for _, key in { "cash", "wins", "bestStreak", "playtime", "floor" } do
			addRow(BOARD_NAMES[key], if key == ranking then "Selected" else "View", function()
				ranking = key
				render()
			end)
		end
		local ranks = state.rankings and state.rankings[ranking] or {}
		if #ranks == 0 then
			addRow("Leaderboard is warming up.")
		end
		for i, entry in ranks do
			if i > 10 then
				break
			end
			addRow(
				string.format(
					"#%d   %s   ·   %s",
					i,
					entry.name,
					if ranking == "playtime" then math.floor(entry.score / 60) .. "m" else tostring(entry.score)
				)
			)
		end
	elseif opened == "Vote" then
		local total = (state.votes[1] or 0) + (state.votes[2] or 0)
		addRow("Enjoying the game? Give it a thumbs-up on the Anime Card Game page in Roblox.")
		addRow("Community vote · Choose the next original challenger. Everyone can vote.")
		for i, name in Catalog.VoteOptions do
			local percentage = if total > 0 then math.floor(100 * (state.votes[i] or 0) / total) else 0
			buttonRow(name .. " · " .. percentage .. "%", if p.vote == i then "Voted" else "Vote", "Vote", i)
		end
	elseif opened == "Feedback" then
		addRow("Quick poll · Which part should we improve next?")
		local reduced = me:GetAttribute("ReduceArenaEffects") == true
		addRow("Party effects", if reduced then "Enable" else "Reduce", function()
			me:SetAttribute("ReduceArenaEffects", not reduced)
			render()
		end)
		for _, category in { "Balance", "Controls", "Lobby", "Connection" } do
			buttonRow(category, "Send", "Feedback", category)
		end
	elseif opened == "Watch" then
		local count = 0
		for _, model in CollectionService:GetTagged("GameTable") do
			local status = model:GetAttribute("PublicMatch")
			if model:IsA("Model") and type(status) == "string" then
				count += 1
				addRow(model.Name .. " · " .. status, "Watch", function()
					opened = nil
					panel.Visible = false
					render()
					local camera = workspace.CurrentCamera
					if not camera then
						return
					end
					local point = model:GetPivot().Position
					camera.CameraType = Enum.CameraType.Scriptable
					camera.CFrame = CFrame.lookAt(point + Vector3.new(12, 9, 12), point)
					toast("Watching " .. model.Name .. " for 10 seconds")
					task.delay(10, function()
						if camera.CameraType == Enum.CameraType.Scriptable then
							camera.CameraType = Enum.CameraType.Custom
						end
					end)
				end)
			end
		end
		if count == 0 then
			addRow("No matches to watch yet.")
		end
	end
	list.CanvasPosition = scroll
end

pages = Theme.MakeFrame(gui, "PageButtons", nil, 0)
pages.AnchorPoint = Vector2.new(1, 0)
pages.Position = UDim2.new(1, -10, 0, 10)
pages.Size = UDim2.fromOffset(278, 92)
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(88, 44)
grid.CellPadding = UDim2.fromOffset(4, 4)
grid.Parent = pages
for _, tile in TILES do
	menuTiles[tile.page] = MenuTile.new(nav, {
		name = tile.page,
		label = tile.page,
		icon = tile.icon,
		top = tile.top,
		bottom = tile.bottom,
		onActivate = function()
			openPage(if opened == tile.page then nil else tile.page)
		end,
	})
end
-- Keeps the tiles square, stacked tight, and clear of the wallet line (and, on touch
-- screens, of the joystick in the bottom-left). Short phones get a 2 × 2 block.
local function layoutTiles()
	local height = gui.AbsoluteSize.Y
	if height < 1 then
		return
	end
	local reserve = if UserInputService.TouchEnabled then 140 else 64
	local available = height - 58 - reserve
	local columnSize = math.floor((available - TILE_GAP * (#TILES - 1)) / #TILES)
	local columns = if columnSize >= 64 then 1 else 2
	local rows = math.ceil(#TILES / columns)
	local size = math.clamp(math.floor((available - TILE_GAP * (rows - 1)) / rows), 48, 104)
	nav.Size = UDim2.fromOffset(columns * size + (columns - 1) * TILE_GAP + 16, rows * size + (rows - 1) * TILE_GAP)
	for i, tile in TILES do
		local hitbox = menuTiles[tile.page].hitbox
		local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
		hitbox.Position = UDim2.fromOffset(column * (size + TILE_GAP), row * (size + TILE_GAP))
		hitbox.Size = UDim2.fromOffset(size, size)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutTiles)
task.defer(layoutTiles)

for i, page in PAGES do
	if i <= #TILES or page == "Index" or page == "Profile" or page == "Daily" or page == "Quests" then
		continue -- big tiles on the left / right rails, or pills in the top bar
	end
	local item = Style.Button(
		pages,
		page,
		if page == "Feedback" then "Mailbox" else page,
		if i % 3 == 0 then "purple" elseif i % 3 == 1 then "blue" else "yellow",
		function()
			openPage(if opened == page then nil else page)
		end
	)
	item.button.Size = UDim2.fromOffset(104, 44)
	navButtons[page] = item
end
local confetti = Style.Button(pages, "PartyPop", "Party Pop", "purple", function()
	(remotes.MatchAction :: RemoteEvent):FireServer("Confetti")
end)
confetti.button.Size = UDim2.fromOffset(104, 44)

-- Right rail: Index and Profile tiles, the Starter Pack and a rotating featured offer.
rail = Theme.MakeFrame(gui, "OfferRail", nil, 0)
rail.AnchorPoint = Vector2.new(1, 0)
local RAIL_GAP = 10
local function pickIndexCard(window: Frame)
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild("PublicCardIndex", 30)
		if not folder or not window.Parent then
			return
		end
		local best: StringValue? = nil
		for _, item in folder:GetChildren() do -- a fixed S-tier face for the Index tile
			if item:IsA("StringValue") and item:GetAttribute("Tier") == "S" then
				if not best or item.Value < best.Value then
					best = item
				end
			end
		end
		if not best then
			return
		end
		local size = best:GetAttribute("RectSize")
		local portrait = CardView.CreatePortrait({
			id = best.Name,
			name = best.Value,
			anime = best:GetAttribute("Series") :: string,
			image = best:GetAttribute("Portrait") :: string,
			imageRect = if type(size) == "number"
				then { x = best:GetAttribute("RectX") :: number, y = best:GetAttribute("RectY") :: number, size = size }
				else nil,
			tier = "S",
		})
		portrait.Size = UDim2.fromScale(1, 1)
		portrait.ZIndex = 3
		for _, child in portrait:GetDescendants() do -- above the window frame
			if child:IsA("GuiObject") then
				child.ZIndex = 4
			end
		end
		portrait.Parent = window
	end)
end
local indexTile = MenuTile.new(rail, {
	name = "Index",
	label = "Index",
	content = pickIndexCard,
	motion = "lift",
	top = Color3.fromRGB(176, 120, 255),
	bottom = Color3.fromRGB(100, 50, 210),
	onActivate = function()
		openPage(if opened == "Index" then nil else "Index")
	end,
})
local profileTile = MenuTile.new(rail, {
	name = "Profile",
	label = "Profile",
	content = function(window: Frame)
		window.BackgroundColor3 = Color3.fromRGB(255, 236, 244)
		local face = Instance.new("ImageLabel")
		face.BackgroundTransparency = 1
		face.Size = UDim2.fromScale(1, 1)
		face.ZIndex = 3
		face.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", me.UserId)
		face.Parent = window
	end,
	motion = "lift",
	top = Color3.fromRGB(255, 140, 190),
	bottom = Color3.fromRGB(225, 50, 120),
	onActivate = function()
		openPage(if opened == "Profile" then nil else "Profile")
	end,
})

-- Offer art per shop item (names, prices and ownership come from LobbyCatalog / the profile).
local OFFER_ART: { [string]: { art: string, glow: Color3 } } = {
	starter = { art = "starter", glow = Color3.fromRGB(80, 255, 120) },
	doubleStreak = { art = "flame", glow = Color3.fromRGB(255, 80, 60) },
	doubleWins = { art = "trophy", glow = Color3.fromRGB(255, 210, 60) },
	vip = { art = "crown", glow = Color3.fromRGB(255, 190, 40) },
	doubleCash = { art = "cash", glow = Color3.fromRGB(80, 255, 120) },
}
local FEATURED = { "doubleStreak", "doubleWins", "vip", "doubleCash" }
local function offerEntry(id: string): OfferSlot.Entry?
	for _, offer in Catalog.Offers do
		if offer.id == id then
			local p = state.profile
			local owned = p ~= nil and (p.offers[id] or p.boosts[id]) ~= nil
			local look = OFFER_ART[id]
			return {
				id = id,
				label = offer.name,
				price = if owned then "OWNED" else "$" .. offer.price,
				art = look.art,
				glow = look.glow,
			}
		end
	end
	return nil
end
local function openOffer(id: string)
	focusOffer = id
	scrollToFocus = true
	openPage("Shop")
end
local starterSlot = OfferSlot.new(rail, "StarterPack", openOffer)
local featuredSlot = OfferSlot.new(rail, "FeaturedOffer", openOffer)

-- Featured offers the player doesn't own yet (all of them if everything is owned).
local function featuredList(): { string }
	local p = state.profile
	local ids = {}
	for _, id in FEATURED do
		if not (p and (p.offers[id] or p.boosts[id])) then
			table.insert(ids, id)
		end
	end
	return if #ids > 0 then ids else FEATURED
end
local featuredIndex = 1
local function refreshOffers(animate: boolean)
	local starter = offerEntry("starter")
	if starter then
		starterSlot.Show(starter, false)
	end
	local ids = featuredList()
	featuredIndex = (featuredIndex - 1) % #ids + 1
	local entry = offerEntry(ids[featuredIndex])
	if entry then
		featuredSlot.Show(entry, animate)
	end
end
-- Rotate the featured slot every few seconds, but never while it's hovered, focused or
-- pressed, so the player can always pick the offer they're looking at.
task.spawn(function()
	local shown = 0
	while gui do
		task.wait(0.1)
		if featuredSlot.Busy() or not rail.Visible then
			continue
		end
		shown += 0.1
		if shown >= Config.LobbyOfferRotateSeconds then
			shown = 0
			featuredIndex += 1
			refreshOffers(true)
		end
	end
end)

-- Rail and page buttons share the right side: rail at the edge, page buttons to its left.
-- Short (phone) screens use a 2 × 2 block that stays above the jump button.
local function layoutRail()
	local size = gui.AbsoluteSize
	if size.Y < 1 then
		return
	end
	local touch = UserInputService.TouchEnabled
	local available = size.Y - 10 - (if touch then 120 else 64)
	-- One column: tile, tile, offer, offer (offers are 1.3× a tile).
	local tile = math.floor((available - 3 * RAIL_GAP) / 4.6)
	local columns = if tile >= 64 then 1 else 2
	if columns == 2 then
		tile = math.floor((available - RAIL_GAP) / 2.3)
	end
	tile = math.clamp(tile, 44, 104)
	local offer = math.floor(tile * 1.3)
	local items = {
		{ indexTile.hitbox, tile },
		{ profileTile.hitbox, tile },
		{ starterSlot.hitbox, offer },
		{ featuredSlot.hitbox, offer },
	}
	local width, height
	if columns == 1 then
		width = offer
		local y = 0
		for _, item in items do
			local box, side = item[1], item[2]
			box.Position = UDim2.fromOffset(math.floor((offer - side) / 2), y)
			box.Size = UDim2.fromOffset(side, side)
			y += side + RAIL_GAP
		end
		height = y - RAIL_GAP
	else
		width = 2 * offer + RAIL_GAP
		for i, item in items do
			local box, side = item[1], item[2]
			local column = (i - 1) % 2
			local y = if i <= 2 then 0 else tile + RAIL_GAP
			local slotWidth = offer
			box.Position = UDim2.fromOffset(column * (offer + RAIL_GAP) + math.floor((slotWidth - side) / 2), y)
			box.Size = UDim2.fromOffset(side, side)
		end
		height = tile + RAIL_GAP + offer
	end
	rail.Size = UDim2.fromOffset(width, height)
	rail.Position = UDim2.new(1, -12, 0, 12)
	pages.Position = UDim2.new(1, -(width + 12 + 12), 0, 10)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutRail)
task.defer(layoutRail)

-- Top-bar pills: Daily Rewards and Quests, in the Roblox top bar row (TopbarSafeInsets),
-- or below the native controls (under the page buttons) when the top bar is too narrow.
local topGui = Instance.new("ScreenGui")
pillsGui = topGui
topGui.Name = "TopBarPills"
topGui.ResetOnSpawn = false
topGui.DisplayOrder = 3
pcall(function()
	topGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
end)
local pillRow = Theme.MakeFrame(topGui, "Pills", nil, 0)
local PILL_GAP = 10
local dailyPill = TopPill.new(pillRow, "DailyRewards", "Daily Rewards", "gift", function()
	openPage(if opened == "Daily" then nil else "Daily")
end)
local questsPill = TopPill.new(pillRow, "Quests", "Quests", "scroll", function()
	openPage(if opened == "Quests" then nil else "Quests")
end)
local function layoutPills()
	local widths = { dailyPill.Width(), questsPill.Width() }
	local total = widths[1] + widths[2] + PILL_GAP
	local inTopBar = topGui.AbsoluteSize.X >= total + 16 and topGui.AbsoluteSize.Y >= 28
	local height = if inTopBar then math.clamp(topGui.AbsoluteSize.Y - 10, 30, 44) else 34
	if inTopBar then
		pillRow.Parent = topGui
		pillRow.AnchorPoint = Vector2.new(1, 0.5)
		pillRow.Position = UDim2.new(1, -8, 0.5, 0)
	else
		pillRow.Parent = gui -- below the native controls, right-aligned under the page buttons
		pillRow.AnchorPoint = Vector2.new(1, 0)
		pillRow.Position = pages.Position + UDim2.fromOffset(0, pages.Size.Y.Offset + 8)
	end
	pillRow.Size = UDim2.fromOffset(total, height)
	local x = 0
	for i, pill in { dailyPill, questsPill } do
		pill.hitbox.Position = UDim2.fromOffset(x, 0)
		pill.hitbox.Size = UDim2.fromOffset(widths[i], height)
		x += widths[i] + PILL_GAP
	end
end
topGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutPills)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	task.defer(layoutPills) -- after layoutRail has moved the page buttons
end)
task.defer(layoutPills)

-- Badges from the server's profile: Daily = today's reward is claimable,
-- Quests = completed quests not claimed yet. Hidden at zero.
local function updatePills()
	local p = state.profile
	if not p then
		return
	end
	dailyPill.SetBadge(if p.lastDaily ~= math.floor(os.time() / 86400) then 1 else 0)
	local ready = 0
	for _, q in Catalog.Quests do
		if not p.claims[q.id] and (p.quests[q.id] or 0) >= q.target then
			ready += 1
		end
	end
	questsPill.SetBadge(ready)
end

for i, entry in { { "Mode", "Mode" }, { "Play Bot", "Bot" }, { "Invite", "Invite" }, { "Leave", "Leave" } } do
	local item = Style.Button(
		tableButtons,
		entry[2],
		entry[1],
		if entry[2] == "Leave" then "red" else "blue",
		function()
			if entry[2] == "Invite" then
				invite()
			elseif entry[2] == "Leave" then
				(remotes.LeaveTable :: RemoteEvent):FireServer()
			elseif entry[2] == "Bot" and me:GetAttribute("TableSeats") ~= 2 then
				toast("Use a two-seat table to play a bot.")
			else
				tableRequest:FireServer(entry[2])
			end
		end
	)
	item.button.Position = UDim2.new((i - 1) * 0.25, 2, 0, 48)
	item.button.Size = UDim2.new(0.25, -4, 0, 44)
end

function Lobby.Start()
	gui.Parent = me.PlayerGui
	if pillsGui then
		pillsGui.Parent = me.PlayerGui
	end
	local matchGui = me.PlayerGui:WaitForChild("MatchUI")
	matchGui:GetPropertyChangedSignal("Enabled"):Connect(render)
	for _, name in { "WaitingTable", "WaitingMode", "TableOccupancy", "InCardMatch", "InTower", "MatchToolCredits" } do
		me:GetAttributeChangedSignal(name):Connect(render)
	end
	(remotes.LobbyUpdated :: RemoteEvent).OnClientEvent:Connect(function(update)
		if update.profile then
			state = update
		end
		if update.openPage then
			openPage(update.openPage)
		end
		if update.wheelIndex and opened == "Wheel" and wheelDial then
			local dial = wheelDial
			local angle = (update.wheelIndex - 1) * 360 / #Catalog.Prizes
			dial.Rotation = 0
			TweenService:Create(dial, TweenInfo.new(1.3, Enum.EasingStyle.Quart), { Rotation = 1080 - angle }):Play()
			task.delay(1.3, function()
				if update.notice then
					toast(update.notice)
				end
			end)
			return
		end
		if update.notice then
			toast(update.notice)
		end
		render()
		refreshOffers(false)
		updatePills()
	end)
	request:FireServer("Snapshot")
	while gui.Parent do
		local p = state.profile
		if p then
			-- Tile badges from real state: what's waiting for the player in each page.
			menuTiles.Free.SetBadge(if not state.gift and os.time() >= (state.giftAt or math.huge) then 1 else 0)
			local affordable = 0
			for _, offer in Catalog.Offers do
				if not (p.offers[offer.id] or p.boosts[offer.id]) and (p.cash or 0) >= offer.price then
					affordable += 1
				end
			end
			menuTiles.Shop.SetBadge(affordable)
			local skins = 0
			for _, skin in Catalog.Skins do
				if not p.skins[skin.id] and table.find(state.stock or {}, skin.id) and (p.cash or 0) >= skin.price then
					skins += 1
				end
			end
			menuTiles.Skins.SetBadge(skins)
			local titles = 0
			for _, title in Catalog.Titles do
				if p.title ~= title.id and p.wins >= title.wins and title.id ~= "rookie" then
					titles += 1
				end
			end
			menuTiles.Titles.SetBadge(titles)
			updatePills()
		end
		if opened == "Watch" and os.clock() >= lastWatchRefresh + 4 then
			lastWatchRefresh = os.clock()
			render()
		elseif opened == "Free" and countdown and state.giftAt then
			if state.giftAt <= os.time() then
				render()
			else
				countdown.Text = "Free gift in " .. timeLeft(state.giftAt - os.time())
			end
		elseif opened == "Skins" and countdown and state.refresh then
			countdown.Text = "Fresh stock in " .. timeLeft(state.refresh - os.time())
			if os.time() >= state.refresh then
				request:FireServer("Snapshot")
			end
		end
		task.wait(1)
	end
end

return Lobby
