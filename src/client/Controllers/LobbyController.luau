--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local GroupService = game:GetService("GroupService")
local MarketplaceService = game:GetService("MarketplaceService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")

local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local ChairShowcase = require(script.Parent.ChairShowcaseController)
local Style = require(script.Parent.Parent.UI.Style)
local CardView = require(script.Parent.Parent.UI.CardView)
local MenuTile = require(script.Parent.Parent.UI.MenuTile)
local MobileLobbyLayout = require(script.Parent.Parent.UI.MobileLobbyLayout)
local DailyRewardsView = require(script.Parent.Parent.UI.DailyRewardsView)
local OptIn = require(script.Parent.Parent.UI.NotificationOptIn)
local ComeBackCard = require(script.Parent.Parent.UI.ComeBackCard)
local ShopView = require(script.Parent.Parent.UI.ShopView)
local SkinsView = require(script.Parent.Parent.UI.SkinsView)
local TitlesView = require(script.Parent.Parent.UI.TitlesView)
local IndexView = require(script.Parent.Parent.UI.IndexView)
local ProfileView = require(script.Parent.Parent.UI.ProfileView)
local OfferSlot = require(script.Parent.Parent.UI.OfferSlot)
local LobbyCards = require(script.Parent.Parent.UI.LobbyCards)
local Art = require(script.Parent.Parent.UI.Art)
local PlusButton = require(script.Parent.Parent.UI.PlusButton)
local TopPill = require(script.Parent.Parent.UI.TopPill)
local SoundButton = require(script.Parent.Parent.UI.SoundButton)
local TableWaitView = require(script.Parent.Parent.UI.TableWaitView)
local Config = require(ReplicatedStorage.Shared.Config)
local MatchTools = require(ReplicatedStorage.Shared.MatchTools)
local Theme = require(script.Parent.Parent.UI.Theme)
local C = Style.Colors
local me = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local request = remotes.LobbyRequest :: RemoteEvent
local Lobby = {}

local OFFER_ART: { [string]: { art: string, glow: Color3 } } = {
	starter = { art = "starter", glow = C.green },
	duo = { art = "starter", glow = C.purple },
	doubleStreak = { art = "flame", glow = C.red },
	doubleWins = { art = "trophy", glow = C.yellow },
	vip = { art = "crown", glow = C.yellow },
	doubleCash = { art = "cash", glow = C.green },
}
local PAGE_TINT = {
	Shop = C.yellow,
	Skins = C.blueLight,
	Index = C.blueLight,
	Daily = C.yellow,
	Quests = C.green,
	Free = C.purple,
	Vote = C.yellow,
}
local gui = Instance.new("ScreenGui")
gui.Name = "ArenaLobby"
gui.ResetOnSpawn = false
gui.DisplayOrder = 2
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- clear of the notch and of the Roblox top bar
local safeOrigin = Theme.MakeFrame(gui, "SafeOrigin", nil, 0)
safeOrigin.Size = UDim2.fromOffset(0, 0)
local viewport = Instance.new("ScreenGui")
viewport.Name = "LobbyViewport"
viewport.ResetOnSpawn = false
viewport.ScreenInsets = Enum.ScreenInsets.None
local fullOrigin = Theme.MakeFrame(viewport, "FullOrigin", nil, 0)
fullOrigin.Size = UDim2.fromOffset(0, 0)

local function mobileLayout(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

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
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Visible = false
local modalScale = Instance.new("UIScale")
modalScale.Parent = panel
local modalTween: Tween? = nil
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(720, 550)
limit.Parent = panel
local function sizePanel()
	local compact = gui.AbsoluteSize.X < 780 or gui.AbsoluteSize.Y < 420
	panel.Size = if compact then UDim2.new(1, -28, 1, -28) else UDim2.fromScale(0.7, 0.81)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizePanel)
sizePanel()

local header = Style.Panel(panel, "Header", C.blueLight, C.navySoft, 10)
header.Position = UDim2.fromOffset(5, 5)
header.Size = UDim2.new(1, -10, 0, 50)
local headerGradient = header:FindFirstChildOfClass("UIGradient") :: UIGradient
local heading = Style.Text(header, "Title", 31, C.white, nil, Enum.TextXAlignment.Left)
heading.Position = UDim2.fromOffset(12, 4)
heading.Size = UDim2.new(1, -102, 1, -8)
local list = Instance.new("ScrollingFrame")
list.Name = "Items"
list.Position = UDim2.fromOffset(9, 63)
list.Size = UDim2.new(1, -18, 1, -73)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
list.CanvasSize = UDim2.fromOffset(0, 0)
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = panel

-- Bottom-left wallet: "FRIENDS BOOST: +X%" [+] over [cash] $1,234 [+]. Built below,
-- once invite() and openPage() exist; render() fills in the numbers.
local wallet = Theme.MakeFrame(gui, "Wallet", nil, 0)
local boostLabel: TextLabel
local balanceLabel: TextLabel
-- The wallet's cash counts to a new balance (e.g. down after a Shop purchase) in 0.5 s.
local shownCash = Instance.new("NumberValue")
shownCash.Value = -1
local cashTween: Tween? = nil
local function showBalance(cash: number)
	if shownCash.Value == cash then
		return
	end
	if cashTween then
		cashTween:Cancel()
	end
	if shownCash.Value < 0 or me:GetAttribute("ReduceArenaEffects") == true then
		shownCash.Value = cash
	else
		cashTween = TweenService:Create(shownCash, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Value = cash })
		cashTween:Play()
	end
end
local notice = Style.Text(gui, "Notice", 21, C.yellow)
notice.ZIndex = 21
notice.AnchorPoint = Vector2.new(0.5, 1)
notice.Position = UDim2.fromScale(0.53, 0.98)
notice.Size = UDim2.new(0.60, 0, 0, 48)
notice.TextWrapped = true
local state: { [string]: any } = {}
local opened: string? = nil
local hideArenaSigns: boolean? = nil
local noticeSeq = 0
-- Seated-and-waiting controls (TableWaitView); created once invite() exists.
local tableWait: TableWaitView.View
local wasSeatedWaiting = false

-- While seated and waiting, the camera orbits the tabletop centre instead of the head
-- (like the reference: the table stays centred while the player drags the camera around
-- it), so the avatar, the table and its floating HUD sit above the controls. On sitting it
-- starts across the table, looking back at the player. Restored on standing up or when the
-- match starts.
local CAMERA_DISTANCE = 12
local CAMERA_PITCH = math.rad(22)
-- Diagonally across the table, so the avatar sits to the left of the floating labels
-- instead of behind them (as in the reference).
local CAMERA_YAW = math.rad(-35)
local cameraOffsetSet = false

local function releaseTableCamera()
	if not cameraOffsetSet then
		return
	end
	cameraOffsetSet = false
	local humanoid = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.CameraOffset = Vector3.zero
	end
end

local function frameTableNow(tableName: string)
	local folder = workspace:FindFirstChild("Lobby")
	local tables = folder and folder:FindFirstChild("Card Tables")
	local model = tables and tables:FindFirstChild(tableName)
	local anchor = model and model:FindFirstChild("HudCenter", true)
	local character = me.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (anchor and anchor:IsA("Attachment") and root and root:IsA("BasePart") and humanoid) then
		return
	end
	-- Aim at a point just above the tabletop centre (the HUD's own anchor).
	local focus = anchor.WorldPosition + Vector3.new(0, 0.6, 0)
	local head = root.Position + Vector3.new(0, 1.5, 0) -- where the default camera aims
	humanoid.CameraOffset = root.CFrame:VectorToObjectSpace(focus - head)
	cameraOffsetSet = true
	local away = Vector3.new(focus.X - root.Position.X, 0, focus.Z - root.Position.Z)
	if away.Magnitude < 0.1 then
		return
	end
	local across = CFrame.Angles(0, CAMERA_YAW, 0):VectorToWorldSpace(away.Unit)
	local from = focus
		+ across * CAMERA_DISTANCE * math.cos(CAMERA_PITCH)
		+ Vector3.new(0, CAMERA_DISTANCE * math.sin(CAMERA_PITCH), 0)
	-- The default camera keeps its own zoom: pin it to this distance for a moment.
	local minZoom, maxZoom = me.CameraMinZoomDistance, me.CameraMaxZoomDistance
	me.CameraMinZoomDistance = math.min(CAMERA_DISTANCE, maxZoom)
	me.CameraMaxZoomDistance = math.max(CAMERA_DISTANCE, minZoom)
	workspace.CurrentCamera.CFrame = CFrame.lookAt(from, focus)
	task.delay(0.1, function() -- after the camera has applied the pinned distance
		me.CameraMinZoomDistance = minZoom
		me.CameraMaxZoomDistance = maxZoom
	end)
end

-- The waiting attributes arrive as the seat is taken; the sit weld moves and turns the
-- character a moment later, so frame once the character is actually in the seat.
local function frameTable(tableName: string)
	task.spawn(function()
		local humanoid = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
		local deadline = os.clock() + 1.5
		while humanoid and not humanoid.SeatPart and os.clock() < deadline do
			task.wait()
		end
		task.wait(0.1)
		if me:GetAttribute("WaitingTable") == tableName and humanoid and humanoid.SeatPart then
			frameTableNow(tableName)
		end
	end)
end
local render: () -> ()
local pillsGui: ScreenGui? = nil
local lobbyPillRow: Frame? = nil
local rail: Frame

local function toast(message: string, aboveWallet: boolean?, duration: number?)
	noticeSeq += 1
	local seq = noticeSeq
	notice.Position = if aboveWallet and UserInputService.TouchEnabled
		then UDim2.fromScale(0.5, 0.22)
		else UDim2.fromScale(0.53, 0.98)
	notice.Text = message
	task.delay(duration or 4, function()
		if seq == noticeSeq then
			notice.Text = ""
		end
	end)
end

local inviting = false
SocialService.GameInvitePromptClosed:Connect(function(player: Player)
	if player == me then
		inviting = false
	end
end)
local function invite()
	inviting = true
	local ok, allowed = pcall(SocialService.CanSendGameInviteAsync, SocialService, me)
	if ok and allowed then
		local openedPrompt = pcall(SocialService.PromptGameInvite, SocialService, me)
		if openedPrompt then
			return
		end
	end
	inviting = false
	toast("Invites are unavailable here.")
end

-- Rewards popup: the top-bar pill ("Daily") always opens DAILY; the FREE tile ("Free")
-- opens the first tab with something to claim (PLAYTIME → GROUP → DAILY), or else the
-- tab the player used last this session (PLAYTIME the first time). Created below.
local dailyView: DailyRewardsView.View? = nil
local lastRewardTab: DailyRewardsView.Tab = "playtime"

local function freeTab(): DailyRewardsView.Tab
	local daily, group, playtime = DailyRewardsView.Claimable(state)
	return if playtime > 0 then "playtime" elseif group then "group" elseif daily then "daily" else lastRewardTab
end

-- Shop popup (ShopView): opened by the Shop tile, the wallet +, the rail offers (focused on
-- that offer) and the Skins tile (scrolled to CHAIR SKINS). Created below.
local shopView: ShopView.View? = nil
-- Chair Skins locker (SkinsView): opened by the Skins tile. Only owned chairs, equip only.
local skinsView: SkinsView.View? = nil
local titlesView: TitlesView.View? = nil
-- The card index popup (IndexView): opened by the right-rail Index tile.
local indexView: IndexView.View? = nil
local profileView: ProfileView.View? = nil
-- Skins tile badge: chairs owned but not yet seen in the locker this session. Chairs owned
-- when the profile first loads count as seen.
local seenSkins: { [string]: boolean }? = nil
local function markSkinsSeen()
	local p = state.profile
	if p and p.skins then
		seenSkins = seenSkins or {}
		for id in p.skins do
			(seenSkins :: { [string]: boolean })[id] = true
		end
	end
end
-- Index tile badge: card sets completed since the player last opened the Index this
-- session. Sets already paid when the profile first loads count as seen.
local seenCardRewards: { [string]: boolean }? = nil
local function markCardRewardsSeen()
	local p = state.profile
	if p and p.cardRewards then
		seenCardRewards = seenCardRewards or {}
		for id in p.cardRewards do
			(seenCardRewards :: { [string]: boolean })[id] = true
		end
	end
end

local card = ComeBackCard.new()
local function openPage(page: string?, focus: ShopView.Focus?)
	if page and card.root.Visible then
		card.Close()
	end
	if profileView and page ~= "Profile" then
		profileView.Close()
	end
	if indexView and page ~= "Index" then
		indexView.Close()
	end
	if page == "Profile" and profileView then
		if dailyView then
			dailyView.Close()
		end
		if shopView then
			shopView.Close()
		end
		if skinsView then
			skinsView.Close()
		end
		if titlesView then
			titlesView.Close()
		end
		opened = page
		panel.Visible = false
		profileView.Open(state)
		render()
		request:FireServer("Snapshot")
		return
	end
	if page == "Titles" and titlesView then
		if dailyView then
			dailyView.Close()
		end
		if shopView then
			shopView.Close()
		end
		if skinsView then
			skinsView.Close()
		end
		opened = page
		panel.Visible = false
		titlesView.Open(state.profile)
		render()
		if not state.profile then
			request:FireServer("Snapshot")
		end
		return
	end
	if titlesView then
		titlesView.Close()
	end
	if page == "Index" and indexView then
		if dailyView then
			dailyView.Close()
		end
		if shopView then
			shopView.Close()
		end
		if skinsView then
			skinsView.Close()
		end
		opened = page
		panel.Visible = false
		indexView.Open(state)
		markCardRewardsSeen()
		render()
		request:FireServer("Snapshot")
		return
	end
	if page == "Skins" and skinsView then
		if dailyView then
			dailyView.Close()
		end
		if shopView then
			shopView.Close()
		end
		opened = page
		panel.Visible = false
		skinsView.Open(state)
		markSkinsSeen()
		render()
		request:FireServer("Snapshot")
		return
	end
	if skinsView then
		skinsView.Close()
	end
	if page == "Shop" and shopView then
		if dailyView then
			dailyView.Close()
		end
		opened = page
		panel.Visible = false
		shopView.Open(state, focus)
		render()
		request:FireServer("Snapshot")
		return
	end
	if shopView then
		shopView.Close()
	end
	local rewardTab: DailyRewardsView.Tab? = if page == "Daily"
		then "daily"
		elseif page == "Free" then freeTab()
		else nil
	if rewardTab and dailyView then
		opened = page
		panel.Visible = false
		dailyView.Open(rewardTab, state)
		render()
		request:FireServer("Snapshot")
		return
	end
	if dailyView then
		dailyView.Close()
	end
	local entering = page ~= nil and page ~= opened
	opened = page
	panel.Visible = page ~= nil
	list.CanvasPosition = Vector2.zero
	render()
	if modalTween then
		modalTween:Cancel()
	end
	if entering and me:GetAttribute("ReduceArenaEffects") ~= true then
		modalScale.Scale = 0.94
		modalTween = TweenService:Create(modalScale, TweenInfo.new(0.20, Enum.EasingStyle.Back), { Scale = 1 })
		modalTween:Play()
	else
		modalScale.Scale = 1
	end
	if page then
		request:FireServer("Snapshot")
	end
end

local feedbackOpen = false
local feedbackReadyAt = 0
local function writeFeedback()
	if feedbackOpen or os.clock() < feedbackReadyAt or me:GetAttribute("InCardMatch") then
		return
	end
	feedbackOpen = true
	if opened then
		openPage(nil)
	end
	if RunService:IsStudio() then
		toast("Open Roblox Player for feedback.", true)
	else
		local ok = pcall(function()
			-- Roblox yields here until the player dismisses or submits the form, or it times out.
			SocialService:PromptFeedbackSubmissionAsync()
		end)
		if not ok then
			toast("Roblox couldn't open the feedback form.", true)
		end
	end
	feedbackReadyAt = os.clock() + Config.FeedbackPromptRetrySeconds
	feedbackOpen = false
end

local REWARD_PRODUCTS = {
	SkipDay = MatchTools.SkipDayProductId,
	ClaimAll = MatchTools.ClaimAllProductId,
	SkipPlaytime = MatchTools.SkipPlaytimeProductId,
}
skinsView = SkinsView.new(gui, {
	onEquip = function(id: string)
		request:FireServer("Equip", id) -- equip-only: the server checks ownership
	end,
	onClose = function()
		openPage(nil)
	end,
})

indexView = IndexView.new(gui, {
	onClose = function()
		openPage(nil)
	end,
})

profileView = ProfileView.new(gui, {
	onClose = function()
		openPage(nil)
	end,
})

local titlePrompt: number? = nil
local boostPrompt: number? = nil
local buying: number? = nil
local joiningGroup = false
local function purchase(id: number)
	buying = id
	if not pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, me, id) then
		buying = nil
	end
end
MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number)
	if userId ~= me.UserId then
		return
	end
	if productId == MatchTools.TowerSkipProductId then
		me:SetAttribute("TowerCheckoutOpen", nil)
	end
	if buying == productId then
		buying = nil
	end
	if productId == titlePrompt then
		titlePrompt = nil
	end
	if productId == boostPrompt then
		boostPrompt = nil
	end
end)
titlesView = TitlesView.new(gui, {
	onEquip = function(id: string)
		request:FireServer("Title", id)
	end,
	onBuy = function(productId: number)
		if RunService:IsStudio() then
			toast("Robux purchases aren't available in Studio.")
		elseif game.GameId ~= MatchTools.UniverseId then
			toast("Title purchases aren't available here.")
		elseif not titlePrompt then
			titlePrompt = productId
			local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, me, productId)
			if not ok then
				titlePrompt = nil
				toast("Roblox couldn't open the purchase prompt.")
			end
		end
	end,
	onClose = function()
		if not titlePrompt then
			openPage(nil)
		end
	end,
	onTimeout = function()
		toast("Couldn't confirm the title change. Try again.")
	end,
})

local function tryBoostCheckout(id: string): boolean
	local productId = MatchTools.BoostProductIds[id]
	if not productId then
		return false
	end

	local profile = state.profile
	if profile and profile.boosts[id] then
		toast("This boost is already active.")
	elseif RunService:IsStudio() then
		toast("Robux purchases aren't available in Studio.")
	elseif game.GameId ~= MatchTools.UniverseId or productId <= 0 then
		toast("Boost checkout is unavailable here.")
	elseif not boostPrompt then
		boostPrompt = productId
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, me, productId)
		if not ok then
			boostPrompt = nil
			toast("Couldn't open boost checkout. Try again.")
		end
	end
	return true
end

shopView = ShopView.new(gui, {
	onBuy = function(id: string)
		if tryBoostCheckout(id) then
			return
		end
		if id == "vip" then
			request:FireServer("VipBundle")
			return
		end
		local skin = Catalog.GetSkin(id)
		request:FireServer(if skin and skin.robux then "ChairProduct" else "Buy", id)
	end,
	onBuyPack = function(id: string)
		local productId = MatchTools.CashPackProductIds[id] or 0
		if RunService:IsStudio() then
			toast("Robux purchases aren't available in Studio.")
		elseif productId <= 0 then
			toast("Not available yet.")
		else
			purchase(productId)
		end
	end,
	onClose = function()
		openPage(nil)
	end,
})

dailyView = DailyRewardsView.new(gui, {
	onClaim = function(action: string, argument: any?)
		request:FireServer(action, argument) -- "Daily", "Group" or "Playtime" + tier
	end,
	onTab = function(tab: DailyRewardsView.Tab)
		lastRewardTab = tab
		if dailyView then
			dailyView.Open(tab, state)
		end
		request:FireServer("Snapshot")
	end,
	onClose = function()
		openPage(nil)
	end,
	onBuy = function(product: string)
		local id = REWARD_PRODUCTS[product] or 0
		if RunService:IsStudio() then
			toast("Robux purchases aren't available in Studio.")
		elseif not Config.RewardProductsEnabled or id <= 0 then
			toast("Not available yet.")
		else
			purchase(id)
		end
	end,
	onJoinGroup = function()
		task.spawn(function()
			joiningGroup = true
			local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, Config.GroupId)
			joiningGroup = false
			if
				ok
				and (status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember)
			then
				toast("Welcome to the group! Claim your reward.")
			elseif not ok then
				toast("Couldn't open the group prompt.")
			end
		end)
	end,
	onNotice = function(text: string)
		toast(text)
	end,
})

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
local function setupWallet()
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

	local function setLabel(label: TextLabel, textSize: number, rowHeight: number, minWidth: number?)
		label.TextSize = textSize
		label.Size = UDim2.fromOffset(minWidth or 0, rowHeight)
		label.TextXAlignment = if minWidth then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	end

	return function(size: Vector2, scale: number, edge: number, bottom: number, stick: Rect?): Rect
		local mobile = mobileLayout()
		if not mobile then
			walletScale.Scale = math.clamp(size.Y / 760, 0.62, 1)
			setLabel(boostLabel, 36, 42)
			setLabel(balanceLabel, 56, 62)
			icon.Size = UDim2.fromOffset(64, 64)
			for _, plus in { invitePlus, shopPlus } do
				plus.hitbox.Size = UDim2.fromOffset(48, 48)
				plus.visual.Size = UDim2.fromScale(1, 1)
			end
			stack.Padding = UDim.new(0, 2)
			wallet.Position = UDim2.new(0, 14, 1, -8)
			return Rect.new(0, 0, 0, 0)
		end

		local edgeSize = math.round(30 * scale)
		local rowHeight = math.max(25, edgeSize)
		local boostSize = math.max(13, math.round(23 * scale))
		local cashSize = math.max(16, math.round(27 * scale))
		setLabel(boostLabel, boostSize, rowHeight, math.round(250 * scale))
		setLabel(balanceLabel, cashSize, rowHeight, math.round(137 * scale))
		walletScale.Scale = 1
		stack.Padding = UDim.new(0, 1)
		icon.Size = UDim2.fromOffset(rowHeight, rowHeight)
		for _, plus in { invitePlus, shopPlus } do
			plus.hitbox.Size = UDim2.fromOffset(44, rowHeight)
			plus.visual.Size = UDim2.fromOffset(edgeSize, edgeSize)
		end
		local function textWidth(label: TextLabel): number
			return math.max(
				label.Size.X.Offset,
				math.ceil(TextService:GetTextSize(label.Text, label.TextSize, label.Font, Vector2.new(2048, 64)).X)
			)
		end
		local width = math.max(textWidth(boostLabel) + 54, textWidth(balanceLabel) + rowHeight + 60)
		local bounds = MobileLobbyLayout.wallet(size, width, rowHeight * 2 + 1, edge, bottom, stick)
		wallet.Position = UDim2.fromOffset(bounds.Min.X, bounds.Max.Y)
		return bounds
	end
end
local layoutWallet = setupWallet()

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
shownCash.Changed:Connect(function(value: number)
	balanceLabel.Text = "$" .. withCommas(value)
end)

local exits = Style.Button(header, "Close", "CLOSE", "red", function()
	openPage(nil)
end)
exits.button.Position = UDim2.new(1, -78, 0, 3)
exits.button.Size = UDim2.fromOffset(74, 44)
local function addRow(text: string, label: string?, action: (() -> ())?, swatch: Color3?)
	local row = Theme.MakeFrame(list, "Row", C.navy, 7)
	row.LayoutOrder = #list:GetChildren()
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

local function updateBillboard(instance: Instance)
	if instance:IsA("BillboardGui") then
		instance.Enabled = gui.Enabled
	end
end

function render()
	local p = state.profile
	boostLabel.Text = string.format("FRIENDS BOOST: +%d%%", state.friendBoost or 0)
	if p then
		showBalance(p.cash)
	else
		balanceLabel.Text = "…"
	end
	local active = me:GetAttribute("InCardMatch") == true or me:GetAttribute("InTower") == true
	local matchGui = me.PlayerGui:FindFirstChild("MatchUI")
	gui.Enabled = not active and not (matchGui and matchGui:IsA("ScreenGui") and matchGui.Enabled)
	if hideArenaSigns ~= not gui.Enabled then
		hideArenaSigns = not gui.Enabled
		for _, sign in CollectionService:GetTagged("ArenaBillboard") do
			updateBillboard(sign)
		end
	end
	if pillsGui then
		pillsGui.Enabled = gui.Enabled
	end
	-- Seated at a waiting table: the screen clears for the table controls, like the
	-- reference (the side tiles, offers and wallet come back when the player stands up).
	-- The Daily Rewards popup clears them too (its tabs need the bottom of small screens).
	local rewardsOpen = dailyView ~= nil and dailyView.IsOpen()
	local shopOpen = (shopView ~= nil and shopView.IsOpen()) or (skinsView ~= nil and skinsView.IsOpen())
	local indexOpen = indexView ~= nil and indexView.IsOpen()
	local titlesOpen = titlesView ~= nil and titlesView.IsOpen()
	local profileOpen = profileView ~= nil and profileView.IsOpen()
	if lobbyPillRow and lobbyPillRow.Parent == gui then
		lobbyPillRow.Visible = not profileOpen
	end
	if shopView and shopOpen then
		shopView.Update(state)
	end
	local seatedWaiting = me:GetAttribute("WaitingTable") ~= nil
	local framing = seatedWaiting and gui.Enabled
	if framing and not wasSeatedWaiting then
		frameTable(me:GetAttribute("WaitingTable") :: string)
	elseif not framing then
		releaseTableCamera()
	end
	wasSeatedWaiting = framing
	nav.Visible = not panel.Visible
		and not rewardsOpen
		and not shopOpen
		and not indexOpen
		and not titlesOpen
		and not profileOpen
		and not seatedWaiting
	rail.Visible = nav.Visible
	wallet.Visible = not panel.Visible and not rewardsOpen and not profileOpen and not seatedWaiting
	tableWait.Set(
		not panel.Visible and not rewardsOpen and not indexOpen and not titlesOpen and not profileOpen and seatedWaiting,
		me:GetAttribute("TableOccupancy") == 1 and me:GetAttribute("TableSeats") == 2
	)

	if not panel.Visible then
		list:ClearAllChildren()
		return
	end
	if opened == "Daily" or opened == "Free" then
		limit.MaxSize = Vector2.new(600, 170)
	elseif opened == "Quests" then
		limit.MaxSize = Vector2.new(650, 310)
	else
		limit.MaxSize = Vector2.new(720, 550)
	end
	local scroll = list.CanvasPosition
	list:ClearAllChildren()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local tint = PAGE_TINT[opened or ""] or C.blueLight
	headerGradient.Color = ColorSequence.new(tint:Lerp(C.navySoft, 0.24), tint:Lerp(C.navy, 0.72))
	heading.Text = if opened == "Daily" then "DAILY REWARDS" else string.upper(opened or "")
	heading.Size = UDim2.new(1, if opened == "Shop" then -208 else -102, 1, -8)
	if not p then
		addRow("Your profile is still loading.")
		return
	end
	if opened == "Quests" then
		for _, quest in Catalog.Quests do
			local count = math.min(p.quests[quest.id] or 0, quest.target)
			local caption = string.format("%s · %d/%d · $%d", quest.name, count, quest.target, quest.cash)
			local row, label
			if p.claims[quest.id] or count < quest.target then
				row, label = addRow(caption .. (if p.claims[quest.id] then " · Claimed" else ""))
			else
				row, label = buttonRow(caption, "Claim", "Quest", quest.id)
			end
			row.Size = UDim2.new(1, -9, 0, 66)
			label.Size = label.Size - UDim2.fromOffset(0, 12)
			local track = Theme.MakeFrame(row, "QuestProgress", C.navySoft, 4)
			track.Position = UDim2.new(0, 8, 1, -12)
			track.Size = UDim2.new(label.Size.X.Scale, -16, 0, 6)
			if count > 0 then
				local fill = Theme.MakeFrame(track, "Fill", if count >= quest.target then C.green else C.blue, 4)
				fill.Size = UDim2.fromScale(count / quest.target, 1)
			end
		end
	elseif opened == "Vote" and not Config.ChallengerVotingEnabled then
		addRow("Coming soon.")
	elseif opened == "Vote" then
		local votes = state.votes or {}
		local total = (votes[1] or 0) + (votes[2] or 0)
		LobbyCards.Section(list, "PICK THE NEXT CHALLENGER", C.yellow)
		for i, name in Catalog.VoteOptions do
			local count = votes[i] or 0
			local percentage = if total > 0 then math.floor(100 * count / total) else 0
			local selected = p.vote == i
			LobbyCards.Entry(list, {
				title = name,
				detail = string.format("%d%%  ·  %d votes", percentage, count),
				accent = if selected then C.green else C.blueLight,
				image = function(parent)
					return Art.Image(parent, if i == 1 then "ability" else "strength")
				end,
				action = if selected then "Voted" else "Vote",
				onAction = if selected
					then nil
					else function()
						request:FireServer("Vote", i)
					end,
			})
		end
		addRow("Enjoying the game? Give it a thumbs-up on its Roblox page.")
	end
	list.CanvasPosition = scroll
end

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
local function layoutTiles()
	local height = gui.AbsoluteSize.Y
	if height < 1 then
		return
	end
	local available = height - 58 - 64
	local columnSize = math.floor((available - TILE_GAP * (#TILES - 1)) / #TILES)
	local columns = if columnSize >= 64 then 1 else 2
	local rows = math.ceil(#TILES / columns)
	local size = math.clamp(math.floor((available - TILE_GAP * (rows - 1)) / rows), 48, 104)
	nav.Size = UDim2.fromOffset(columns * size + (columns - 1) * TILE_GAP + 16, rows * size + (rows - 1) * TILE_GAP)
	nav.Position = UDim2.fromOffset(14, 58)
	for i, tile in TILES do
		local hitbox = menuTiles[tile.page].hitbox
		local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
		hitbox.Position = UDim2.fromOffset(column * (size + TILE_GAP), row * (size + TILE_GAP))
		hitbox.Size = UDim2.fromOffset(size, size)
	end
end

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
		for _, item in folder:GetChildren() do -- a fixed Legendary face for the Index tile
			if item:IsA("StringValue") and item:GetAttribute("Rarity") == "legendary" then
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
			rarity = "legendary",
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
				price = if offer.kind == "boost"
					then (if owned then "ACTIVE" else "R$" .. MatchTools.BoostPrice)
					elseif owned then "OWNED"
					elseif offer.robux then "R$" .. offer.robux
					else "$" .. offer.price,
				art = look.art,
				glow = look.glow,
			}
		end
	end
	return nil
end
local function openOffer(id: string)
	if not tryBoostCheckout(id) then
		openPage("Shop", { offer = id })
	end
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

local function layoutRail()
	local size = gui.AbsoluteSize
	if size.Y < 1 then
		return
	end
	local available = size.Y - 10 - 64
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
	rail.AnchorPoint = Vector2.new(1, 0)
	rail.Position = UDim2.new(1, -12, 0, 12)
	starterSlot.SetVisualEdge(nil)
	featuredSlot.SetVisualEdge(nil)
end

-- Top-bar pills: Daily Rewards and Quests, in the Roblox top bar row (TopbarSafeInsets),
-- or below the native controls (left of the right rail) when the top bar is too narrow.
local topGui = Instance.new("ScreenGui")
pillsGui = topGui
topGui.Name = "TopBarPills"
topGui.ResetOnSpawn = false
topGui.DisplayOrder = 3
pcall(function()
	topGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
end)
local pillRow = Theme.MakeFrame(topGui, "Pills", nil, 0)
local topOrigin = Theme.MakeFrame(topGui, "TopbarOrigin", nil, 0)
topOrigin.Size = UDim2.fromOffset(0, 0)
lobbyPillRow = pillRow
local PILL_GAP = 10
-- Invite sits left of Daily Rewards: it opens Roblox's friend invite prompt.
local invitePill = TopPill.new(pillRow, "InviteFriends", "Invite", "friends", function()
	invite()
end)
local dailyPill = TopPill.new(pillRow, "DailyRewards", "Daily Rewards", "gift", function()
	openPage(if opened == "Daily" then nil else "Daily")
end)
local questsPill = TopPill.new(pillRow, "Quests", "Quests", "scroll", function()
	openPage(if opened == "Quests" then nil else "Quests")
end)
local function layoutPills()
	local pills = { invitePill, dailyPill, questsPill }
	invitePill.hitbox.Visible = true
	local widths = {}
	local total = PILL_GAP * (#pills - 1)
	for i, pill in pills do
		pill.SetMobileHeight(nil)
		widths[i] = pill.Width()
		total += widths[i]
	end
	local inTopBar = topGui.AbsoluteSize.X >= total + 16 + SoundButton.ReservedWidth and topGui.AbsoluteSize.Y >= 28
	local height = if inTopBar then math.clamp(topGui.AbsoluteSize.Y - 10, 30, 44) else 34
	if inTopBar then
		pillRow.Parent = topGui
		pillRow.AnchorPoint = Vector2.new(1, 0.5)
		pillRow.Position = UDim2.new(1, -8, 0.5, 0)
	else
		pillRow.Parent = gui -- below the native controls, top right, left of the right rail
		pillRow.AnchorPoint = Vector2.new(1, 0)
		pillRow.Position = UDim2.new(1, -(rail.Size.X.Offset + 24), 0, 10)
	end
	pillRow.Visible = inTopBar or not (profileView and profileView.IsOpen())
	pillRow.Size = UDim2.fromOffset(total, height)
	local x = 0
	for i, pill in pills do
		pill.hitbox.Position = UDim2.fromOffset(x, 0)
		pill.hitbox.Size = UDim2.fromOffset(widths[i], height)
		x += widths[i] + PILL_GAP
	end
end

local function layoutMobilePills(size: Vector2, inset: Vector2, fullWidth: number, scale: number): number
	invitePill.hitbox.Visible = false
	local desiredHeight = math.max(44, math.round(66 * scale))
	local gap = math.max(8, math.round(12 * scale))
	local targetRight = math.round(fullWidth - 79 * scale)
	local rewardWidth = math.max(119, math.round(214 * scale))
	local questWidth = math.max(81, math.round(147 * scale))
	local topInset = GuiService.TopbarInset
	local topWidth = math.min(topGui.AbsoluteSize.X, topInset.Width)
	local topHeight = math.min(topGui.AbsoluteSize.Y, topInset.Height)
	local origin = topOrigin.AbsolutePosition - fullOrigin.AbsolutePosition
	local topRight = math.min(targetRight - origin.X, topWidth - 8)
	local inTopBar = topHeight >= 38 and topRight >= rewardWidth + questWidth + gap + SoundButton.ReservedWidth + 8
	local height = if inTopBar then desiredHeight else 44
	if inTopBar then
		pillRow.Parent = topGui
		pillRow.AnchorPoint = Vector2.new(1, 0)
		pillRow.Position = UDim2.fromOffset(topRight, math.round(18 * scale - origin.Y))
	else
		pillRow.Parent = gui
		pillRow.AnchorPoint = Vector2.new(1, 0)
		local right = math.clamp(targetRight - inset.X, size.X * 0.70, size.X - math.min(10, size.X * 0.30))
		pillRow.Position = UDim2.fromOffset(right, 8)
		local room = math.max(2, right - gap - 10)
		if rewardWidth + questWidth > room then
			rewardWidth = math.floor(room * 0.59)
			questWidth = room - rewardWidth
		end
	end
	pillRow.Visible = inTopBar or not (profileView and profileView.IsOpen())
	pillRow.Size = UDim2.fromOffset(rewardWidth + questWidth + gap, height)
	dailyPill.hitbox.Position = UDim2.fromOffset(0, 0)
	questsPill.hitbox.Position = UDim2.fromOffset(rewardWidth + gap, 0)
	dailyPill.hitbox.Size = UDim2.fromOffset(rewardWidth, height)
	questsPill.hitbox.Size = UDim2.fromOffset(questWidth, height)
	dailyPill.SetMobileHeight(height)
	questsPill.SetMobileHeight(height)
	return if inTopBar then 0 else height + 16
end

-- The dynamic thumbstick frame is the region where a gesture can start. Only fixed,
-- visible controls take up permanent space on the left.
local FIXED_MOVEMENT_CONTROLS = { ThumbstickFrame = true, DPadFrame = true }
local function touchBounds(guiObject: GuiObject, touchGui: ScreenGui): Rect?
	local ancestor: Instance? = guiObject
	while ancestor and ancestor ~= touchGui do
		if ancestor:IsA("GuiObject") and not ancestor.Visible then
			return nil
		end
		ancestor = ancestor.Parent
	end
	if not ancestor or not touchGui.Enabled or guiObject.AbsoluteSize.X < 1 or guiObject.AbsoluteSize.Y < 1 then
		return nil
	end
	local position = guiObject.AbsolutePosition - safeOrigin.AbsolutePosition
	return Rect.new(position, position + guiObject.AbsoluteSize)
end

local function layoutMobile(size: Vector2, touchGui: ScreenGui?)
	local fullSize = viewport.AbsoluteSize
	if fullSize.X < 1 or fullSize.Y < 1 then
		return
	end
	-- Both markers are reported in Roblox UI coordinates. Their difference is the
	-- actual origin of the safe rectangle inside the full reference frame.
	local inset = safeOrigin.AbsolutePosition - fullOrigin.AbsolutePosition
	local scale = math.clamp(fullSize.Y / 610, 0.32, 1.08)
	local leftEdge = math.max(0, math.round(85 * scale - inset.X))

	local stick: Rect? = nil
	local jump: Rect? = nil
	if touchGui then
		for _, control in touchGui:GetDescendants() do
			if not control:IsA("GuiObject") then
				continue
			end
			if FIXED_MOVEMENT_CONTROLS[control.Name] then
				stick = touchBounds(control, touchGui) or stick
			elseif control.Name == "JumpButton" then
				jump = touchBounds(control, touchGui)
			end
		end
	else
		-- Reserve space for Jump while Roblox is mounting its touch controls.
		jump = Rect.new(size.X * 0.79, size.Y * 0.77, size.X, size.Y)
	end

	local bottomInset = fullSize.Y - size.Y - inset.Y
	local bottom = math.max(0, math.round(12 * scale - bottomInset))
	local walletEdge = math.max(0, math.round(83 * scale - inset.X))
	local walletBounds = layoutWallet(size, scale, walletEdge, bottom, stick)
	local left = MobileLobbyLayout.leftRail(size, inset.Y, scale, walletBounds, stick, leftEdge)
	nav.Position = UDim2.fromOffset(left.x, left.y)
	nav.Size = UDim2.fromOffset(left.tile, left.height)
	for i, entry in TILES do
		local hitbox = menuTiles[entry.page].hitbox
		hitbox.Position = UDim2.fromOffset(0, (i - 1) * (left.tile + left.gap))
		hitbox.Size = UDim2.fromOffset(left.tile, left.tile)
	end

	local pillsBottom = layoutMobilePills(size, inset, fullSize.X, scale)
	local slots = MobileLobbyLayout.rightRail(size, inset, fullSize.X, scale, pillsBottom, jump)
	local leftX = math.min(slots[1].x, slots[3].x)
	local rightX = math.max(slots[1].x + slots[1].edge, slots[3].x + slots[3].edge)
	rail.AnchorPoint = Vector2.zero
	rail.Position = UDim2.fromOffset(leftX, slots[1].y)
	rail.Size = UDim2.fromOffset(rightX - leftX, slots[4].y + slots[4].edge - slots[1].y)
	for index, hitbox in { indexTile.hitbox, profileTile.hitbox, starterSlot.hitbox, featuredSlot.hitbox } do
		local slot = slots[index]
		hitbox.Position = UDim2.fromOffset(slot.x - leftX, slot.y - slots[1].y)
		hitbox.Size = UDim2.fromOffset(slot.edge, slot.targetHeight)
	end
	starterSlot.SetVisualEdge(slots[3].edge)
	featuredSlot.SetVisualEdge(slots[4].edge)
end

local function watchHudLayout(playerGui: PlayerGui)
	local touchGui: ScreenGui? = nil
	local touchConnections: { RBXScriptConnection } = {}
	local queued = false
	local function queueLayout()
		if queued then
			return
		end
		queued = true
		task.defer(function()
			queued = false
			local size = gui.AbsoluteSize
			if size.X < 1 or size.Y < 1 then
				return
			end
			if mobileLayout() then
				layoutMobile(size, touchGui)
			else
				layoutWallet(size, 1, 14, 8, nil)
				layoutTiles()
				layoutRail()
				layoutPills()
			end
		end)
	end

	local function bindTouch()
		for _, connection in touchConnections do
			connection:Disconnect()
		end
		table.clear(touchConnections)
		local touch = playerGui:FindFirstChild("TouchGui")
		touchGui = if touch and touch:IsA("ScreenGui") then touch else nil
		if touch and touch:IsA("ScreenGui") then
			local function watchControl(item: Instance)
				if not item:IsA("GuiObject") then
					return
				end
				if
					FIXED_MOVEMENT_CONTROLS[item.Name]
					or item.Name == "JumpButton"
					or item.Name == "TouchControlFrame"
				then
					for _, property in { "Visible", "AbsolutePosition", "AbsoluteSize" } do
						table.insert(touchConnections, item:GetPropertyChangedSignal(property):Connect(queueLayout))
					end
				end
			end
			for _, descendant in touch:GetDescendants() do
				watchControl(descendant)
			end
			table.insert(
				touchConnections,
				touch.DescendantAdded:Connect(function(item)
					watchControl(item)
					queueLayout()
				end)
			)
			table.insert(touchConnections, touch.DescendantRemoving:Connect(queueLayout))
			table.insert(touchConnections, touch:GetPropertyChangedSignal("Enabled"):Connect(queueLayout))
		end
		queueLayout()
	end
	local function touchChanged(child: Instance)
		if child.Name == "TouchGui" then
			bindTouch()
		end
	end
	playerGui.ChildAdded:Connect(touchChanged)
	playerGui.ChildRemoved:Connect(touchChanged)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(queueLayout)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(queueLayout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueLayout)
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueLayout)
	safeOrigin:GetPropertyChangedSignal("AbsolutePosition"):Connect(queueLayout)
	fullOrigin:GetPropertyChangedSignal("AbsolutePosition"):Connect(queueLayout)
	topOrigin:GetPropertyChangedSignal("AbsolutePosition"):Connect(queueLayout)
	topGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueLayout)
	for _, label in { boostLabel, balanceLabel } do
		label:GetPropertyChangedSignal("Text"):Connect(function()
			if mobileLayout() then
				queueLayout()
			end
		end)
	end
	bindTouch()
end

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

tableWait = TableWaitView.new(gui, {
	onPlayWithAi = function()
		(remotes:WaitForChild("StartAiMatch") :: RemoteEvent):FireServer()
	end,
	onHowToPlay = function()
		(remotes:WaitForChild("TutorialAction") :: RemoteEvent):FireServer("Replay")
	end,
	onInvite = invite,
	onLeave = function()
		(remotes.LeaveTable :: RemoteEvent):FireServer()
	end,
})

-- Wait for a continuous stretch of clear lobby time, including the result exit animation.
local function watchReturn(matchGui: Instance)
	local clearSince: number? = nil
	local shown = -1
	local routed = false
	local function blocked(): boolean
		local tower = me.PlayerGui:FindFirstChild("BattleTower")
		local vote = me.PlayerGui:FindFirstChild("LikeVote")
		local humanoid = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
		return not gui.Enabled
			or (matchGui :: ScreenGui).Enabled
			or not me:GetAttribute("LoadingDone")
			or not humanoid
			or humanoid.Health <= 0
			or humanoid.Sit
			or humanoid.SeatPart ~= nil
			or me:GetAttribute("WaitingTable") ~= nil
			or me:GetAttribute("InCardMatch") == true
			or me:GetAttribute("InTower") == true
			or (tower ~= nil and tower:IsA("ScreenGui") and tower.Enabled)
			or (vote ~= nil and vote:IsA("ScreenGui") and vote.Enabled)
			or opened ~= nil
			or not nav.Visible
			or GuiService.MenuIsOpen
			or feedbackOpen
			or inviting
			or me:GetAttribute("TowerCheckoutOpen") == true
			or titlePrompt ~= nil
			or boostPrompt ~= nil
			or buying ~= nil
			or joiningGroup
			or OptIn.Busy()
			or me:GetAttribute("PaidMatchPurchasePending") == true
			or me:GetAttribute("LobbyPurchasePending") == true
	end
	task.spawn(function()
		while gui.Parent do
			task.wait(0.1)
			local p = state.profile
			if not p then
				continue
			end
			local join = state.reminderJoin and not routed and p.lastDaily ~= p.day and p.tutorial ~= "new"
			local due = state.comeBack and shown ~= p.day
			if not join and not due and not card.root.Visible then
				clearSince = nil
				continue
			end
			if
				card.root.Visible
				and OptIn.Busy()
				and gui.Enabled
				and not me:GetAttribute("WaitingTable")
				and not me:GetAttribute("InTower")
			then
				continue
			end
			if blocked() then
				clearSince = nil
				if card.root.Visible then
					card.Close()
				end
			elseif card.root.Visible then
				if p.day ~= shown then
					card.Close()
				end
			else
				clearSince = clearSince or os.clock()
				if os.clock() - clearSince >= Config.ComeBackDelaySeconds then
					clearSince = nil
					if join then
						routed = true
						request:FireServer("ReminderOpened")
						openPage("Daily")
					elseif due then
						shown = p.day
						card.Show(p)
					end
				end
			end
		end
	end)
end

function Lobby.Start()
	CollectionService:GetInstanceAddedSignal("ArenaBillboard"):Connect(updateBillboard)
	gui.Parent = me.PlayerGui
	viewport.Parent = me.PlayerGui
	card.gui.Parent = me.PlayerGui
	SoundButton.mount(me.PlayerGui)
	if pillsGui then
		pillsGui.Parent = me.PlayerGui
	end
	watchHudLayout(me.PlayerGui)
	local matchGui = me.PlayerGui:WaitForChild("MatchUI")
	matchGui:GetPropertyChangedSignal("Enabled"):Connect(render)
	watchReturn(matchGui)
	for _, name in { "WaitingTable", "TableOccupancy", "TableSeats", "InCardMatch", "InTower" } do
		me:GetAttributeChangedSignal(name):Connect(render)
	end
	-- Popups and notices wait for the loading screen (ReplicatedFirst) to close, so nothing
	-- opens underneath it. 30 s fallback in case the loading screen never ran.
	local function afterLoadingScreen(fn: () -> ())
		if me:GetAttribute("LoadingDone") then
			fn()
			return
		end
		task.spawn(function()
			local deadline = os.clock() + 30
			while not me:GetAttribute("LoadingDone") and os.clock() < deadline do
				task.wait(0.1)
			end
			fn()
		end)
	end
	afterLoadingScreen(function()
		if not me.Character then
			me.CharacterAdded:Wait()
		end
		(remotes:WaitForChild("TutorialAction") :: RemoteEvent):FireServer("Ready")
	end)
	local lobbyUpdated = remotes.LobbyUpdated :: RemoteEvent
	lobbyUpdated.OnClientEvent:Connect(function(update)
		if update.writeFeedback then
			writeFeedback()
			return
		end
		if update.profile then
			state = update
			card.Update(update.profile, update.notice)
			ChairShowcase.UpdateProfile(update.profile)
			state.receivedAt = os.time() -- the popup ticks today's playtime on from here
			me:SetAttribute("LobbyReady", true) -- the loading screen's last milestone
		end
		if update.joinGroup and dailyView then
			dailyView.PulseJoin()
		end
		if update.openPage and not feedbackOpen then
			afterLoadingScreen(function()
				if not feedbackOpen then
					openPage(update.openPage)
				end
			end)
		end
		if update.notice then
			afterLoadingScreen(function()
				toast(
					update.notice,
					nil,
					if update.notice == "Sit at any table to duel players, or tap PLAY WITH AI." then 6 else nil
				)
			end)
		end
		render()
		refreshOffers(false)
		if dailyView then
			dailyView.Update(state)
		end
		if shopView then
			shopView.Update(state)
		end
		if titlesView then
			titlesView.Update(state.profile, update.titleResult)
		end
		if profileView then
			profileView.Update(state)
		end
		if skinsView then
			skinsView.Update(state)
			if skinsView.IsOpen() then
				markSkinsSeen() -- chairs gained while the locker is open are seen
			end
		end
		if indexView then
			indexView.Update(state)
			if indexView.IsOpen() then
				markCardRewardsSeen() -- sets completed while the Index is open are seen
			end
		end
		if seenSkins == nil then
			markSkinsSeen() -- first profile: what the player already owns isn't "new"
		end
		if seenCardRewards == nil then
			markCardRewardsSeen() -- first profile: sets already complete aren't "new"
		end
		updatePills()
	end)
	request:FireServer("Snapshot")
	while gui.Parent do
		local p = state.profile
		if p then
			-- Tile badges from real state: what's waiting for the player in each page.
			-- FREE counts everything claimable across the popup's three tabs.
			local daily, group, playtime = DailyRewardsView.Claimable(state)
			menuTiles.Free.SetBadge((if daily then 1 else 0) + (if group then 1 else 0) + playtime)
			local affordable = 0
			for _, offer in Catalog.Offers do
				if
					offer.kind == "bundle"
					and not offer.robux
					and not p.offers[offer.id]
					and (p.cash or 0) >= offer.price
				then
					affordable += 1
				end
			end
			menuTiles.Shop.SetBadge(affordable)
			-- Skins: newly owned chairs the player hasn't seen in the locker yet.
			local unseen = 0
			for id in p.skins do
				if seenSkins and not seenSkins[id] then
					unseen += 1
				end
			end
			menuTiles.Skins.SetBadge(unseen)
			-- Index: card sets completed that the player hasn't seen in the Index yet.
			local unseenSets = 0
			for id in p.cardRewards or {} do
				if seenCardRewards and not seenCardRewards[id] then
					unseenSets += 1
				end
			end
			indexTile.SetBadge(unseenSets)
			local titles = 0
			for _, title in Catalog.Titles do
				if p.title ~= title.id and Catalog.OwnsTitle(p, title) then
					titles += 1
				end
			end
			menuTiles.Titles.SetBadge(titles)
			updatePills()
		end
		task.wait(1)
	end
end

return Lobby
