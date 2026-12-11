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
local paidResult = ReplicatedStorage.Remotes.PaidMatchResult :: RemoteEvent
type Kind = Tools.PaidMatchKind
local HOLD_SECONDS = 120
local checkout = {}
local Progression = require(script.Parent.ProgressionService)

type SwapHold = { token: string, prompt: string?, expires: number }
type Wallet = {
	credits: number,
	receipts: { [string]: boolean },
	holds: { [string]: number },
	-- Keep the saved field names so pending reservations from the Swap-only wallet still settle.
	swapPrompt: string?,
	swapPromptProductId: number?,
	swapHolds: { [string]: SwapHold }?,
}
type Receipt = { PlayerId: number, ProductId: number, PurchaseId: string }
type PaidPrompt = {
	kind: Kind,
	productId: number,
	token: string,
	valid: () -> boolean,
	activate: () -> boolean,
	processing: boolean,
}
type PaidWork = { kind: Kind, token: string, applied: boolean?, prompt: string? }
local redeeming: { [Player]: boolean } = {}
local paidPrompts: { [number]: PaidPrompt } = {}
local paidWork: { [string]: PaidWork } = {}
local processingPaid: { [string]: boolean } = {}
local onlineOps = 0
local closing = false

local function enabled(): boolean
	return Tools.ProductId > 0 and Tools.UniverseId == game.GameId and not RunService:IsStudio()
end

local products: { [Kind]: number } = {
	swap = Tools.SwapProductId,
	steal = Tools.StealProductId,
	revealAll = Tools.RevealAllProductId,
	shuffle = Tools.ShuffleProductId,
	towerReroll = Tools.TowerRerollProductId,
	towerReveal = Tools.TowerRevealProductId,
	towerSeeBest = Tools.TowerSeeBestProductId,
}
local labels: { [Kind]: string } = {
	swap = "Swap",
	steal = "Steal",
	revealAll = "Reveal All",
	shuffle = "Shuffle",
	towerReroll = "Reroll",
	towerReveal = "Reveal All",
	towerSeeBest = "See Best",
}

local function paidEnabled(): boolean
	return Tools.UniverseId == game.GameId and not RunService:IsStudio()
end

local function paidKind(productId: number): Kind?
	if productId > 0 then
		for kind, id in products do
			if id == productId then
				return kind
			end
		end
	end
	return nil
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
				for id, hold in wallet.swapHolds or {} do
					if hold.expires <= now then
						(wallet.swapHolds :: { [string]: SwapHold })[id] = nil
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

local function reportPaid(userId: number, kind: Kind, status: string, message: string?)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		paidResult:FireClient(player, kind, status, message)
	end
end

local function publishPaidPending(userId: number, pending: boolean)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		player:SetAttribute("PaidMatchPurchasePending", pending)
	end
end

local function hasSavedPaid(wallet: Wallet): boolean
	return wallet.swapPrompt ~= nil or next(wallet.swapHolds or {}) ~= nil
end

local function dismissPaid(userId: number, pending: PaidPrompt, status: string, message: string?)
	onlineOps += 1
	local function release(wallet: Wallet): Wallet
		if wallet.swapPrompt == pending.token then
			wallet.swapPrompt = nil
			wallet.swapPromptProductId = nil
		end
		return wallet
	end
	local ok, wallet = update(userId, release)
	onlineOps -= 1
	if paidPrompts[userId] == pending then
		paidPrompts[userId] = nil
	end
	if ok and wallet then
		publishPaidPending(userId, hasSavedPaid(wallet))
		reportPaid(userId, pending.kind, status, message)
	else
		reportPaid(userId, pending.kind, "Rejected", "The wallet couldn’t be reached. Try again.")
		-- A declined native prompt can be released safely whenever the wallet recovers.
		task.spawn(function()
			while not closing do
				task.wait(5)
				local cleared, clearedWallet = update(userId, release)
				if cleared and clearedWallet then
					publishPaidPending(userId, hasSavedPaid(clearedWallet))
					return
				end
			end
		end)
	end
end

function checkout.PromptPaidMatchAction(player: Player, kind: Kind, valid: () -> boolean, activate: () -> boolean)
	local userId = player.UserId
	local productId = products[kind]
	if closing or not paidEnabled() or productId <= 0 then
		reportPaid(userId, kind, "Rejected", "Robux purchases are unavailable here.")
		return
	end
	if paidPrompts[userId] or redeeming[player] then
		reportPaid(userId, kind, "Rejected", "A purchase is already pending.")
		return
	end
	local pending: PaidPrompt = {
		kind = kind,
		productId = productId,
		token = HttpService:GenerateGUID(false),
		valid = valid,
		activate = activate,
		processing = false,
	}
	paidPrompts[userId] = pending
	publishPaidPending(userId, true)
	onlineOps += 1
	-- Roblox supplies the PurchaseId only with the receipt. Serialize paid match prompts
	-- across servers so a delayed receipt cannot be assigned to a later selection.
	local ok, wallet = update(userId, function(value)
		if
			(value.swapPrompt and value.swapPrompt ~= pending.token)
			or next(value.swapHolds or {})
			or next(value.holds)
		then
			return nil
		end
		value.swapPrompt = pending.token
		value.swapPromptProductId = productId
		return value
	end)
	onlineOps -= 1
	if not ok then
		dismissPaid(userId, pending, "Rejected", "The wallet couldn’t be reached. Try again.")
		return
	end
	if not wallet then
		paidPrompts[userId] = nil
		reportPaid(userId, kind, "Rejected", "A previous purchase is awaiting confirmation.")
		return
	end
	if closing or player.Parent ~= Players or not valid() then
		dismissPaid(userId, pending, "Rejected", "That selection is no longer available.")
		return
	end
	local prompted = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, productId)
	if not prompted then
		dismissPaid(userId, pending, "Rejected", "Roblox couldn’t open the purchase prompt.")
	end
end

-- Reserve before changing the transient match. A failed action refunds the hold.
-- An abandoned hold expires so a disconnected buyer can recover the same credit.
function checkout.Redeem(player: Player, activate: () -> boolean)
	if not enabled() then
		checkout.Notify(player, "Robux tools are unavailable in this session.")
		return
	end
	if closing or redeeming[player] or paidPrompts[player.UserId] then
		return
	end
	redeeming[player] = true
	onlineOps += 1
	local id = HttpService:GenerateGUID(false)
	local ok, wallet = update(player.UserId, function(value)
		if value.holds[id] then
			return value
		end
		if hasSavedPaid(value) or next(value.holds) or value.credits < 1 then
			return nil
		end
		value.credits -= 1
		value.holds[id] = os.time() + HOLD_SECONDS
		return value
	end)

	if not ok then
		checkout.Notify(player, "The wallet couldn’t be reached. Try again.")
	elseif not wallet then
		checkout.Notify(player, "A Tool Credit could not be reserved.")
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

local function notifySettledPaid(userId: number, wallet: Wallet, work: PaidWork)
	local pending = paidPrompts[userId]
	local matchesPrompt = pending ~= nil and pending.token == work.prompt
	if matchesPrompt then
		paidPrompts[userId] = nil
	end
	publishPaidPending(userId, hasSavedPaid(wallet) or paidPrompts[userId] ~= nil)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		publishBalance(player, wallet)
	end
	if work.applied == nil then
		return
	end
	if player then
		local label = labels[work.kind]
		checkout.Notify(
			player,
			if work.applied then label .. " complete!" else label .. " unavailable. You received one Tool Credit."
		)
	end
	if matchesPrompt then
		reportPaid(userId, work.kind, if work.applied then "Applied" else "Fallback")
	end
end

local function settlePaid(receipt: Receipt, kind: Kind): Enum.ProductPurchaseDecision
	local userId, id = receipt.PlayerId, receipt.PurchaseId
	local work = paidWork[id]
	if not work then
		work = { kind = kind, token = HttpService:GenerateGUID(false), applied = nil }
		paidWork[id] = work
	end
	local claim = work.token
	local pending = paidPrompts[userId]

	local ok, wallet = update(userId, function(value)
		if not value.receipts[id] then
			local holds = value.swapHolds or {}
			local prompt = if (value.swapPromptProductId or Tools.SwapProductId) == receipt.ProductId
				then value.swapPrompt
				else nil
			holds[id] = { token = claim, prompt = prompt, expires = os.time() + HOLD_SECONDS }
			value.swapHolds = holds
			value.receipts[id] = true
			if prompt then
				value.swapPrompt = nil
				value.swapPromptProductId = nil
			end
		end
		return value
	end)
	if not ok or not wallet then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local hold = if wallet.swapHolds then wallet.swapHolds[id] else nil
	if not hold then
		notifySettledPaid(userId, wallet, work)
		paidWork[id] = nil
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	work.prompt = hold.prompt
	if hold.token ~= claim then
		-- Another server owns settlement. Its durable hold will refund if it disappears.
		paidWork[id] = nil
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if pending and pending.token == hold.prompt then
		pending.processing = true
	end

	if work.applied == nil then
		local applied = false
		if pending and pending.token == hold.prompt and pending.valid() and not closing then
			local activated, result = pcall(pending.activate)
			applied = activated and result == true
			if not activated then
				warn("[Checkout] Paid match action failed:", result)
			end
		end
		work.applied = applied
	end
	local applied = work.applied == true
	local settled, final = update(userId, function(value)
		local holds = value.swapHolds
		if holds and holds[id] and holds[id].token == claim then
			holds[id] = nil
			if not applied then
				value.credits += 1
			end
		end
		return value
	end)
	if not settled or not final then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	paidWork[id] = nil
	notifySettledPaid(userId, final, work)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function processReceipt(receipt: Receipt): Enum.ProductPurchaseDecision
	if closing or Tools.UniverseId ~= game.GameId or RunService:IsStudio() then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local kind = paidKind(receipt.ProductId)
	if kind then
		local id = receipt.PurchaseId
		if processingPaid[id] then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		processingPaid[id] = true
		onlineOps += 1
		local ok, decision = pcall(settlePaid, receipt, kind)
		onlineOps -= 1
		processingPaid[id] = nil
		if not ok then
			warn("[Checkout] Paid match receipt settlement failed:", decision)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return decision
	end
	if
		receipt.ProductId > 0
		and (receipt.ProductId == Tools.TowerSkipProductId or receipt.ProductId == Tools.TowerSkipLegacyProductId)
	then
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
		elseif receipt.ProductId == Tools.VipBundleProductId then "VipBundle"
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
	for chairId, productId in Tools.ChairProductIds do
		if productId > 0 and receipt.ProductId == productId then
			rewardKind = "Chair:" .. chairId
			break
		end
	end
	for boost, productId in Tools.BoostProductIds do
		if productId > 0 and receipt.ProductId == productId then
			rewardKind = "Boost:" .. boost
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
		publishBalance(player, wallet)
		checkout.Notify(player, "Purchase confirmed. Your Tool Credit is ready.")
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function loadBalance(player: Player)
	local ok, wallet = update(player.UserId, function(value)
		return value
	end)
	if ok then
		publishBalance(player, wallet)
	end
	if ok and wallet then
		publishPaidPending(player.UserId, hasSavedPaid(wallet) or paidPrompts[player.UserId] ~= nil)
	end
end

function checkout.Init()
	MarketplaceService.ProcessReceipt = processReceipt
	if not enabled() and not paidEnabled() then
		return
	end
	if paidEnabled() then
		MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
			local pending = paidPrompts[userId]
			if pending and productId == pending.productId and not purchased and not pending.processing then
				pending.processing = true
				dismissPaid(userId, pending, "Declined")
			end
		end)
		Players.PlayerRemoving:Connect(function(player)
			local userId = player.UserId
			local pending = paidPrompts[userId]
			if pending then
				-- Give the native cancellation signal time to release the wallet prompt.
				task.delay(30, function()
					if paidPrompts[userId] == pending then
						paidPrompts[userId] = nil
					end
				end)
			end
		end)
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
