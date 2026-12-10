--!strict
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Tools = require(ReplicatedStorage.Shared.MatchTools)
local store = DataStoreService:GetDataStore("MatchToolWalletV1")
local notice = ReplicatedStorage.Remotes.MatchToolNotice :: RemoteEvent
local HOLD_SECONDS = 120
local checkout = {}
local Progression = require(script.Parent.ProgressionService)

type Wallet = { credits: number, receipts: { [string]: boolean }, holds: { [string]: number } }
type Receipt = { PlayerId: number, ProductId: number, PurchaseId: string }
local redeeming: { [Player]: boolean } = {}
local onlineOps = 0
local closing = false

local function enabled(): boolean
	return Tools.ProductId > 0 and Tools.UniverseId == game.GameId and not RunService:IsStudio()
end

local function update(userId: number, change: (Wallet) -> Wallet?): (boolean, Wallet?)
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return store:UpdateAsync(tostring(userId), function(old)
				local wallet: Wallet = old or { credits = 0, receipts = {}, holds = {} }
				local now = os.time()
				for id, expires in wallet.holds do
					if expires <= now then
						wallet.holds[id] = nil
						wallet.credits += 1
					end
				end
				return change(wallet)
			end)
		end)
		if ok then
			return true, result
		end
		if attempt < 3 then
			task.wait(attempt * 0.35)
		end
	end
	return false, nil
end

local function publishBalance(player: Player, wallet: Wallet?)
	if player.Parent and wallet then
		player:SetAttribute("MatchToolCredits", wallet.credits)
	end
end

function checkout.Notify(player: Player, message: string)
	if player.Parent then
		notice:FireClient(player, message)
	end
end

-- Reserve before changing the transient match. A failed action refunds the hold.
-- An abandoned hold expires so a disconnected buyer can recover the same credit.
function checkout.Redeem(player: Player, activate: () -> boolean)
	if not enabled() then
		checkout.Notify(player, "Robux tools are unavailable in this session.")
		return
	end
	if closing or redeeming[player] then
		return
	end
	redeeming[player] = true
	onlineOps += 1
	local id = HttpService:GenerateGUID(false)
	local ok, wallet = update(player.UserId, function(value)
		if value.holds[id] then
			return value
		end
		if value.credits < 1 then
			return nil
		end
		value.credits -= 1
		value.holds[id] = os.time() + HOLD_SECONDS
		return value
	end)

	if not ok then
		checkout.Notify(player, "The wallet couldn’t be reached. Try again.")
	elseif not wallet then
		player:SetAttribute("MatchToolCredits", 0)
		checkout.Notify(player, "Buy a Tool Credit to use this action.")
	else
		publishBalance(player, wallet)
		local appliedOk, result = pcall(function()
			return player.Parent == Players and not closing and activate()
		end)
		local used = appliedOk and result == true
		if not appliedOk then
			warn("[Checkout] Match tool failed:", result)
		end
		local settled, finalWallet = update(player.UserId, function(value)
			if value.holds[id] then
				value.holds[id] = nil
				if not used then
					value.credits += 1
				end
			end
			return value
		end)
		publishBalance(player, finalWallet)
		if settled and used then
			checkout.Notify(player, "Tool used.")
		elseif settled then
			checkout.Notify(player, "Tool unavailable. Your credit was returned.")
		else
			checkout.Notify(player, "Wallet update pending. Unsettled credits recover automatically.")
		end
	end
	onlineOps -= 1
	redeeming[player] = nil
end

local function processReceipt(receipt: Receipt): Enum.ProductPurchaseDecision
	if closing or Tools.UniverseId ~= game.GameId or RunService:IsStudio() then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if receipt.ProductId == Tools.TowerSkipProductId then
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		onlineOps += 1
		local deadline = os.clock() + 8
		while
			player.Parent == Players
			and not closing
			and Progression.GetTower(player) == nil
			and os.clock() < deadline
		do
			task.wait(0.25)
		end
		local saved = Progression.GrantTowerSkip(player, receipt.PurchaseId)
		onlineOps -= 1
		return if saved
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local rewardKind = if receipt.ProductId <= 0
		then nil
		elseif receipt.ProductId == Tools.SkipDayProductId then "SkipDay"
		elseif receipt.ProductId == Tools.ClaimAllProductId then "ClaimAll"
		elseif receipt.ProductId == Tools.SkipPlaytimeProductId then "SkipPlaytime"
		else nil
	for pack, productId in Tools.CashPackProductIds do
		if productId > 0 and receipt.ProductId == productId then
			rewardKind = "CashPack:" .. pack -- Shop cash pack
		end
	end
	for titleId, productId in Tools.TitleProductIds do
		if productId > 0 and receipt.ProductId == productId then
			rewardKind = "Title:" .. titleId
			break
		end
	end
	if rewardKind then
		-- Lobby products are granted into the saved profile once per PurchaseId.
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		onlineOps += 1
		local deadline = os.clock() + 8
		while player.Parent == Players and not closing and not Progression.IsLoaded(player) and os.clock() < deadline do
			task.wait(0.25)
		end
		local saved = Progression.GrantRewardProduct(player, rewardKind, receipt.PurchaseId)
		onlineOps -= 1
		return if saved
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not enabled() or receipt.ProductId ~= Tools.ProductId then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	onlineOps += 1
	local ok, wallet = update(receipt.PlayerId, function(value)
		if not value.receipts[receipt.PurchaseId] then
			value.receipts[receipt.PurchaseId] = true
			value.credits += 1
		end
		return value
	end)
	onlineOps -= 1
	if not ok or not wallet then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if player then
		-- A redemption already in progress will publish its final balance.
		if not redeeming[player] then
			publishBalance(player, wallet)
		end
		checkout.Notify(player, "Purchase confirmed. Your Tool Credit is ready.")
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function loadBalance(player: Player)
	local ok, wallet = update(player.UserId, function(value)
		return value
	end)
	if ok and not redeeming[player] then
		publishBalance(player, wallet)
	end
end

function checkout.Init()
	MarketplaceService.ProcessReceipt = processReceipt
	if not enabled() then
		return
	end
	Players.PlayerAdded:Connect(loadBalance)
	for _, player in Players:GetPlayers() do
		task.spawn(loadBalance, player)
	end
	game:BindToClose(function()
		closing = true
		local deadline = os.clock() + 25
		while onlineOps > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return checkout
