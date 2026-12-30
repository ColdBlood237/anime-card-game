--!strict
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")

local Config = require(ReplicatedStorage.Shared.Config)
local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local MatchTools = require(ReplicatedStorage.Shared.MatchTools)
local Categories = require(ReplicatedStorage.Shared.Categories)
local Settings = Catalog.Settings
local Cards = require(script.Parent.Parent.Data.Cards)
local Analytics = require(script.Parent.Parent.Analytics)
local Reminder = require(script.Parent.ReminderService)
local Remotes = ReplicatedStorage.Remotes
local request = Remotes.LobbyRequest :: RemoteEvent
local updated = Remotes.LobbyUpdated :: RemoteEvent
local studio = RunService:IsStudio()
local OWNER_PERKS_USER_ID = 3557852510 -- ColdBlood237
local store = DataStoreService:GetDataStore("PlayerProgressV1")
local session = HttpService:GenerateGUID(false)
local LEASE = 240

type Flags = { [string]: boolean }
export type RevealedCard = { id: string, category: string, value: number }
type Build = { avg: number, at: number, cards: { RevealedCard } }
type TowerProgress = { floor: number, earned: number, skips: number, receipts: Flags, operation: string }
type Profile = {
	cash: number,
	ownerCashResetApplied: boolean,
	wins: number,
	botWins: number,
	tutorial: string,
	matches: number,
	streak: number,
	bestStreak: number,
	bestBuilds: { Build },
	firstSeen: number,
	questsClaimed: number,
	floor: number,
	tower: TowerProgress,
	playtime: number,
	spins: number, -- Preserve saved balances while the wheel is unavailable.
	skins: Flags,
	offers: Flags,
	boosts: { [string]: number },
	skin: string,
	title: string,
	titlesBought: Flags,
	titleReceipts: Flags,
	chairReceipts: Flags,
	lastDaily: number,
	comeBackDay: number,
	reminderDay: number,
	reminderId: string,
	reminderAt: number,
	day: number,
	dailyStreak: number,
	lastGift: number,
	quests: { [string]: number },
	claims: Flags,
	-- Card index: copies collected per card id (capped at the rarity’s target), and the
	-- cards whose set reward has been paid.
	cards: { [string]: number },
	cardRewards: Flags,
	voteWeek: number,
	vote: number,
	-- Rewards popup
	playtimeDay: number, -- UTC day that playtimeToday counts
	playtimeToday: number, -- seconds played on playtimeDay (kept across rejoins)
	playtimeClaims: Flags, -- tier index (as a string) -> claimed on playtimeDay
	groupClaimed: boolean, -- the one-time GROUP reward
	rewardReceipts: Flags, -- PurchaseIds already granted through the reward checkout
}
type Record = {
	profile: Profile,
	saving: boolean,
	joined: number,
	lastTick: number,
	gift: boolean,
	friendBoost: number,
	cardDue: boolean,
	reminderJoin: boolean,
	claimed: boolean,
	pressed: boolean,
	lastPrompt: number,
	retryNotice: boolean?,
	shownThisVisit: boolean?,
}

local Progression = {}
local records: { [Player]: Record } = {}
local lastRequest: { [Player]: number } = {}
local left: { [Player]: boolean } = {}
local shuttingDown = false
local week = 0
local liveVotes: { [number]: number } = {}
-- The public challenger tally (this server, this week), read by the lobby vote board.
-- Attributes: Votes1, Votes2 and Week. Ballots themselves stay on the server.
local voteTally = Instance.new("Configuration")
voteTally.Name = "ChallengerVotes"
voteTally:SetAttribute("Votes1", 0)
voteTally:SetAttribute("Votes2", 0)

local function publishVotes()
	local counts = { 0, 0 }
	for _, vote in liveVotes do
		counts[vote] += 1
	end
	voteTally:SetAttribute("Votes1", counts[1])
	voteTally:SetAttribute("Votes2", counts[2])
	voteTally:SetAttribute("Week", week)
end
local boardKeys = { "cash", "wins", "bestStreak", "floor", "playtime" }
-- Each board's top entries. name = display name, username = the Roblox @username.
local rankings: { [string]: { { name: string, username: string, score: number, userId: number } } } = {}
local RANKED = 25 -- entries kept per board (the world boards scroll past the visible rows)

local function defaults(): Profile
	return {
		cash = Settings.startingCash,
		ownerCashResetApplied = false,
		wins = 0,
		botWins = 0,
		tutorial = "new",
		matches = 0,
		streak = 0,
		bestStreak = 0,
		bestBuilds = {},
		firstSeen = 0,
		questsClaimed = 0,
		floor = 0,
		tower = { floor = 0, earned = 0, skips = 0, receipts = {}, operation = "" },
		playtime = 0,
		spins = 0,
		skins = { classic = true },
		offers = {},
		boosts = {},
		skin = "classic",
		title = "rookie",
		titlesBought = {},
		titleReceipts = {},
		chairReceipts = {},
		lastDaily = -1,
		comeBackDay = -1,
		reminderDay = -1,
		reminderId = "",
		reminderAt = 0,
		day = -1,
		dailyStreak = 0,
		lastGift = 0,
		quests = {},
		claims = {},
		cards = {},
		cardRewards = {},
		voteWeek = -1,
		vote = 0,
		playtimeDay = -1,
		playtimeToday = 0,
		playtimeClaims = {},
		groupClaimed = false,
		rewardReceipts = {},
	}
end

-- Every card's set rules (target copies and one-time cash), by card id. Card stats stay
-- in the server's card data; only these rules and the player's counts leave the server.
type CardSet = { name: string, target: number, cash: number }
local CardSets: { [string]: CardSet } = {}
for _, card in Cards.GetUniverseCards(nil) do
	local rarity = Catalog.CardRarity(Cards.GetRarity(card))
	CardSets[card.id] = { name = card.name, target = rarity.target, cash = rarity.cash }
end

local categoryOrder: { [string]: number } = {}
for i, category in Categories do
	categoryOrder[category.id] = i
end

local function validateBuild(cards: any, at: any): Build?
	if type(cards) ~= "table" or #cards ~= #Categories or type(at) ~= "number" or not (at > 0) then
		return nil
	end
	local ordered: { RevealedCard } = table.create(#Categories)
	local seenCards: Flags = {}
	local total = 0
	local count = 0
	for _, entry in ipairs(cards) do
		if type(entry) ~= "table" or type(entry.category) ~= "string" or type(entry.id) ~= "string" then
			return nil
		end
		local index = categoryOrder[entry.category]
		local value = entry.value
		if not index or ordered[index] or not CardSets[entry.id] or seenCards[entry.id] then
			return nil
		end
		if type(value) ~= "number" or value ~= value then
			return nil
		end
		value = math.clamp(value, 20, 100)
		ordered[index] = { id = entry.id, category = entry.category, value = value }
		seenCards[entry.id] = true
		total += value
		count += 1
	end
	if count ~= #Categories then
		return nil
	end
	return { avg = total / #Categories, at = math.min(math.floor(at), os.time()), cards = ordered }
end

local function keepBuild(builds: { Build }, candidate: Build)
	local rank = #builds + 1
	for i, build in builds do
		local duplicate = true
		for slot, card in build.cards do
			local other = candidate.cards[slot]
			if card.id ~= other.id or card.value ~= other.value then
				duplicate = false
				break
			end
		end
		if duplicate then
			return
		end
		if rank > #builds and candidate.avg > build.avg then
			rank = i
		end
	end
	if rank <= 3 then
		table.insert(builds, rank, candidate)
		if #builds > 3 then
			table.remove(builds)
		end
	end
end

-- Returns the cash it added.
local function grantBundleContents(profile: Profile, offer: Catalog.Offer, grantCash: boolean): number
	local added = 0
	for _, item in offer.contents or {} do
		if item.skin and Catalog.IsCashSkin(item.skin) then
			profile.skins[item.skin] = true
		elseif grantCash and item.cash then
			profile.cash += item.cash
			added += item.cash
		end
	end
	return added
end

local vipOffer: Catalog.Offer? = nil
for _, offer in Catalog.Offers do
	if offer.id == "vip" then
		vipOffer = offer
		break
	end
end

local function normalize(value: any): Profile
	local fresh = defaults()
	if type(value) ~= "table" then
		return fresh
	end
	for key, initial in fresh :: any do
		if type(value[key]) == type(initial) then
			(fresh :: any)[key] = value[key]
		end
	end
	if fresh.reminderAt <= os.time() or fresh.reminderId == "" then
		fresh.reminderAt, fresh.reminderId = 0, ""
	end
	if fresh.botWins ~= fresh.botWins or fresh.botWins < 0 or fresh.botWins == math.huge then
		fresh.botWins = 0
	else
		fresh.botWins = math.floor(fresh.botWins)
	end
	if type(value.tower) ~= "table" then
		fresh.tower.floor = fresh.floor -- migrate legacy table Tower progress
	end
	fresh.floor = fresh.tower.floor
	if value.tutorial ~= "new" and value.tutorial ~= "done" and value.tutorial ~= "skipped" then
		fresh.tutorial = if (value.matches or 0) > 0
				or fresh.botWins > 0
				or fresh.tower.floor > 0
				or fresh.cash ~= Settings.startingCash
			then "done"
			else "new"
	end
	fresh.skins.classic = true
	local boosts: { [string]: number } = {}
	for id, count in fresh.boosts :: any do
		if type(id) == "string" then
			if count == true then
				boosts[id] = 1
			elseif type(count) == "number" and count >= 1 then
				boosts[id] = math.floor(count)
			end
		end
	end
	fresh.boosts = boosts
	-- Existing bundle owners receive their updated chairs once through the ownership flags.
	for _, offer in Catalog.Offers do
		if offer.kind == "bundle" and fresh.offers[offer.id] == true then
			grantBundleContents(fresh, offer, false)
		end
	end
	-- Keep earned copies when rarity changes lower the current target.
	-- Missing fields default to empty, so old profiles load unchanged.
	local cards = {}
	if type(value.cards) == "table" then
		for id, count in value.cards do
			if
				type(id) == "string"
				and CardSets[id]
				and type(count) == "number"
				and count >= 0
				and count < math.huge
			then
				cards[id] = math.floor(count)
			end
		end
	end
	fresh.cards = cards
	local rewards = {}
	if type(value.cardRewards) == "table" then
		for id, paid in value.cardRewards do
			if CardSets[id] and paid == true then
				rewards[id] = true
			end
		end
	end
	fresh.cardRewards = rewards
	fresh.bestBuilds = {}
	if type(value.bestBuilds) == "table" then
		for _, raw in ipairs(value.bestBuilds) do
			if type(raw) == "table" then
				local build = validateBuild(raw.cards, raw.at)
				if build then
					keepBuild(fresh.bestBuilds, build)
				end
			end
		end
	end
	if not (fresh.firstSeen > 0 and fresh.firstSeen <= os.time()) then
		fresh.firstSeen = 0
	end
	if type(value.questsClaimed) ~= "number" then
		for _, quest in Catalog.Quests do
			if fresh.claims[quest.id] == true then
				fresh.questsClaimed += 1
			end
		end
	end
	return fresh
end

local function rollDay(profile: Profile)
	local day = math.floor(os.time() / 86400)
	if profile.day ~= day then
		profile.day = day
		profile.quests = {}
		profile.claims = {}
	end
end

local function rollWeek()
	local current = math.floor(os.time() / (7 * 86400))
	if week ~= current then
		week = current
		table.clear(liveVotes)
		publishVotes()
	end
end

local function titleName(profile: Profile): string
	local title = Catalog.GetTitle(profile.title)
	return if title then title.name else "Rookie"
end

-- 5000 -> "5,000"
local function withCommas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- Today's playtime (UTC): a new day starts the count and the tier claims over.
local function rollPlaytime(profile: Profile)
	local today = Catalog.UtcDay()
	if profile.playtimeDay ~= today then
		profile.playtimeDay = today
		profile.playtimeToday = 0
		profile.playtimeClaims = {}
	end
end

local function updateTime(record: Record)
	local now = os.time()
	local played = math.max(0, now - record.lastTick)
	record.profile.playtime += played
	rollPlaytime(record.profile)
	record.profile.playtimeToday += played
	record.lastTick = now
end

local function hasOwnerPerks(player: Player): boolean
	return game.GameId == MatchTools.UniverseId
		and game.CreatorType == Enum.CreatorType.User
		and game.CreatorId == OWNER_PERKS_USER_ID
		and player.UserId == OWNER_PERKS_USER_ID
end

local function applyOwnerProfile(profile: Profile)
	if not profile.ownerCashResetApplied then
		profile.cash = Config.OwnerCashReset
		profile.ownerCashResetApplied = true
	end
	for _, skin in Catalog.Skins do
		profile.skins[skin.id] = true
	end
end

local function send(player: Player, record: Record, notice: string?, titleResult: string?)
	updateTime(record) -- fresh playtime for the PLAYTIME tab's timers
	local p = record.profile
	rollDay(p)
	rollWeek()
	local counts = { 0, 0 }
	for _, vote in liveVotes do
		counts[vote] += 1
	end
	player:SetAttribute("LobbyCash", p.cash)
	player:SetAttribute("LobbyTitle", titleName(p))
	player:SetAttribute("LobbyStreak", p.streak)
	player:SetAttribute("ChairSkin", p.skin)
	local publicProfile = table.clone(p)
	local data = publicProfile :: any
	data.tower = nil -- receipt and operation IDs stay on the server
	data.reminderId, data.reminderAt, data.reminderDay = nil, nil, nil
	data.ownerCashResetApplied = nil
	data.titleReceipts = nil
	data.chairReceipts = nil
	local best = p.bestBuilds[1]
	data.buildGrade = if best then Config.BuildGrade(best.avg) else nil
	data.winRate = if p.matches > 0 then math.round(p.wins / p.matches * 100) else nil
	player:SetAttribute("TowerSkipCredits", p.tower.skips)
	-- This week's confirmed ballot (0 = none), so the voter's own client can mark it.
	player:SetAttribute("ChallengerVote", if p.voteWeek == week then p.vote else 0)
	updated:FireClient(player, {
		profile = publicProfile,
		comeBack = record.cardDue and p.comeBackDay < p.day,
		reminderJoin = record.reminderJoin and p.lastDaily ~= p.day,
		serverTime = os.time(), -- the client ticks today's playtime from here
		friendBoost = record.friendBoost,
		votes = counts,
		rankings = rankings,
		notice = notice,
		titleResult = titleResult,
	})
end

local function retry(action: () -> any): (boolean, any)
	for i = 1, 3 do
		local ok, result = pcall(action)
		if ok then
			return true, result
		end
		if i < 3 then
			task.wait(i)
		else
			warn("[Progression] Storage request failed", result)
		end
	end
	return false, nil
end

-- The stored Tower ledger is authoritative. Merge it into regular saves too,
-- so an acknowledged-late write cannot be overwritten by a stale session snapshot.
local function syncTower(profile: Profile, tower: TowerProgress)
	profile.cash += tower.earned - profile.tower.earned
	profile.tower = tower
	profile.floor = tower.floor
end

-- A write can succeed even if its response is lost. Merge confirmed entitlement
-- grants into every profile write so a stale snapshot cannot undo a purchase.
local function syncEntitlements(profile: Profile, stored: Profile)
	if vipOffer and stored.offers.vip then
		profile.offers.vip = true
		grantBundleContents(profile, vipOffer, false)
	end
	for id, bought in stored.titlesBought do
		if bought == true then
			profile.titlesBought[id] = true
		end
	end
	for purchaseId, granted in stored.titleReceipts do
		if granted == true and not profile.titleReceipts[purchaseId] then
			profile.titleReceipts[purchaseId] = true
			profile.title = stored.title
		end
	end
	for _, skin in Catalog.Skins do
		if skin.robux and stored.skins[skin.id] == true then
			profile.skins[skin.id] = true
		end
	end
	for purchaseId, granted in stored.chairReceipts do
		if granted == true and not profile.chairReceipts[purchaseId] then
			profile.chairReceipts[purchaseId] = true
			profile.skin = stored.skin
		end
	end
end

local function save(player: Player, release: boolean): boolean
	local record = records[player]
	if not record then
		return false
	end
	while record.saving do
		task.wait(0.1)
	end
	if records[player] ~= record then
		return false
	end
	record.saving = true
	local saved = studio
	updateTime(record)
	if not studio then
		local snapshot = HttpService:JSONEncode(record.profile)
		local ok, result = retry(function()
			return store:UpdateAsync(tostring(player.UserId), function(old)
				if type(old) ~= "table" or old.session ~= session then
					return nil
				end
				local copy = normalize(HttpService:JSONDecode(snapshot))
				local stored = normalize(old.profile)
				syncTower(copy, stored.tower)
				syncEntitlements(copy, stored)
				return { profile = copy, session = if release then "" else session, expires = os.time() + LEASE }
			end)
		end)
		if ok and not result and not release then
			records[player] = nil
			updated:FireClient(player, { notice = "Progress is locked by another session. Rejoin to continue." })
		elseif ok and result then
			saved = true
			syncTower(record.profile, result.profile.tower)
			syncEntitlements(record.profile, result.profile)
			if not release and player.Parent then
				send(player, record)
			end
			task.spawn(function()
				for _, key in boardKeys do
					pcall(function()
						DataStoreService:GetOrderedDataStore("Lobby_" .. key)
							:SetAsync(tostring(player.UserId), result.profile[key])
					end)
				end
			end)
		end
	end
	if release then
		records[player] = nil
	end
	record.saving = false
	return saved
end

local vipPrompts: { [Player]: boolean } = {}
local function promptCheckout(player: Player, productId: number): boolean
	player:SetAttribute("LobbyPurchasePending", true)
	local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, productId)
	if not ok then
		player:SetAttribute("LobbyPurchasePending", nil)
	end
	return ok
end
local function promptVipBundle(player: Player, record: Record)
	if
		not vipOffer
		or record.profile.offers.vip
		or vipPrompts[player]
		or player:GetAttribute("InCardMatch")
		or player:GetAttribute("InTower")
	then
		return
	end
	local productId = MatchTools.VipBundleProductId
	if studio or game.GameId ~= MatchTools.UniverseId or productId <= 0 then
		send(player, record, "VIP checkout is unavailable here.")
		return
	end

	vipPrompts[player] = true
	local opened = promptCheckout(player, productId)
	if not opened then
		vipPrompts[player] = nil
		send(player, record, "Roblox couldn't open VIP checkout.")
	end
end

local function loadPlayer(player: Player)
	if records[player] or shuttingDown then
		return
	end
	local profile = defaults()
	local owner = hasOwnerPerks(player)
	local loadedAt = os.time()
	profile.firstSeen = loadedAt
	if not studio then
		local ok, result = retry(function()
			return store:UpdateAsync(tostring(player.UserId), function(old, keyInfo)
				if
					type(old) == "table"
					and old.session ~= session
					and old.session ~= ""
					and (old.expires or 0) > os.time()
				then
					return nil
				end
				local loaded = normalize(if type(old) == "table" then old.profile else nil)
				if owner then
					applyOwnerProfile(loaded)
				end
				if loaded.firstSeen == 0 then
					local created = if keyInfo then math.floor(keyInfo.CreatedTime / 1000) else 0
					loaded.firstSeen = if created > 0 and created <= loadedAt then created else loadedAt
				end
				return {
					profile = loaded,
					session = session,
					expires = os.time() + LEASE,
				}
			end)
		end)
		if not ok or not result then
			if player.Parent then
				updated:FireClient(player, { notice = "Progress is unavailable. Rejoin to retry." })
			end
			left[player] = nil
			return
		end
		profile = normalize(result.profile)
	elseif owner then
		applyOwnerProfile(profile)
	end
	local now = os.time()
	local okJoin, join = pcall(player.GetJoinData, player)
	local fromReminder = okJoin
		and type(join) == "table"
		and join.LaunchData == "daily-reminder"
		and profile.lastDaily ~= Catalog.UtcDay()
	local record: Record = {
		profile = profile,
		saving = false,
		joined = now,
		lastTick = now,
		gift = false,
		friendBoost = 0,
		cardDue = false,
		reminderJoin = fromReminder,
		claimed = false,
		pressed = false,
		lastPrompt = -math.huge,
	}
	records[player] = record
	if left[player] or not player.Parent or shuttingDown then
		save(player, true)
		left[player] = nil
		return
	end
	Reminder.Joined(player)
	if fromReminder then
		Analytics.ReminderJoin(player, profile.dailyStreak)
	end
	rollWeek()
	if profile.voteWeek == week and (profile.vote == 1 or profile.vote == 2) then
		liveVotes[player.UserId] = profile.vote
		publishVotes()
	end
	send(player, record)
end

local function getItem(items: { any }, id: string): any
	for _, item in items do
		if item.id == id then
			return item
		end
	end
	return nil
end

local function buy(player: Player, profile: Profile, id: string): string
	local skin = Catalog.GetSkin(id)
	if skin then
		if skin.robux then
			return "This chair is sold for Robux."
		end
		if profile.skins[id] then
			profile.skin = id
			return "Chair equipped."
		end
		if profile.cash < skin.price then
			return "You need more cash for that chair."
		end
		profile.cash -= skin.price
		profile.skins[id] = true
		profile.skin = id
		Analytics.CashSink(player, skin.price, profile.cash, "Shop", "chair-" .. id)
		return "Chair purchased and equipped."
	end

	local offer = getItem(Catalog.Offers, id)
	if offer and offer.kind == "boost" then
		return "This boost is sold for Robux."
	end
	if offer and offer.robux then
		return "This offer is sold for Robux."
	end
	if not offer or profile.cash < offer.price then
		return "Offer unavailable or you need more cash."
	end
	if profile.offers[id] then
		return "You already have this."
	end
	profile.cash -= offer.price
	Analytics.CashSink(player, offer.price, profile.cash, "Shop", "offer-" .. id)
	-- Everything listed in the offer's contents (titles unlock through offers[id]).
	profile.offers[id] = true
	local bundled = grantBundleContents(profile, offer, true)
	Analytics.CashSource(player, bundled, profile.cash, "Shop", "bundle-" .. id)
	return "Purchased!"
end

-- Pays one daily streak day (cash, or the chair skin on the chair day).
-- Also returns the cash paid and the chair unlocked, if any.
local function grantDaily(p: Profile, streak: number): (string, number, string?)
	local cash, skin = Catalog.DailyPrize(streak, p.skins)
	p.cash += cash
	if skin then
		p.skins[skin] = true
		return "New chair unlocked!", cash, skin
	end
	return "Daily cash claimed!", cash, nil
end

-- GROUP tab: once per account, for members of Config.GroupId only.
local groupChecks: { [Player]: boolean } = {}
local function claimGroup(player: Player, record: Record)
	local p = record.profile
	if Config.GroupId <= 0 then
		send(player, record, "Group rewards are coming soon.")
		return
	end
	if p.groupClaimed or groupChecks[player] then
		return
	end
	groupChecks[player] = true
	local ok, member = pcall(player.IsInGroupAsync, player, Config.GroupId)
	groupChecks[player] = nil
	if records[player] ~= record or p.groupClaimed then
		return -- left, or claimed meanwhile
	end
	if not ok then
		send(player, record, "Couldn't check the group. Try again.")
	elseif member then
		p.groupClaimed = true
		p.cash += Settings.groupCash
		Analytics.CashSource(player, Settings.groupCash, p.cash, "TimedReward", "group")
		send(player, record, "Group reward claimed!")
	else
		updated:FireClient(player, { notice = "Join the group first!", joinGroup = true })
	end
end

local function eligibleResult(player: Player, record: Record)
	local p = record.profile
	record.cardDue = p.comeBackDay < Catalog.UtcDay()
	Reminder.Check(player, p)
end

local function dailyClaimed(player: Player, record: Record)
	local p = record.profile
	record.reminderJoin = false
	Reminder.Claimed(player, p)
end

-- Keep UI acknowledgments independent of the reward cooldown. No client-supplied
-- streak, time, opt-in decision or notification identifier is accepted.
local function onRequest(player: Player, action: unknown, argument: unknown)
	local active = records[player]
	if active and argument == nil then
		local profile = active.profile
		if action == "CardShown" then
			local day = Catalog.UtcDay()
			if
				active.cardDue
				and profile.comeBackDay < day
				and not player:GetAttribute("InCardMatch")
				and not player:GetAttribute("InTower")
				and not player:GetAttribute("WaitingTable")
			then
				profile.comeBackDay = day
				active.cardDue, active.claimed, active.pressed = false, false, false
				active.shownThisVisit = true
				Analytics.ComeBackCard(player, profile.dailyStreak, "Shown")
			end
			return
		elseif action == "ReminderOpened" then
			active.reminderJoin = false
			return
		elseif action == "RemindPressed" then
			if
				not active.pressed
				and active.shownThisVisit
				and profile.comeBackDay == Catalog.UtcDay()
				and profile.lastDaily == profile.comeBackDay
			then
				active.pressed = true
				Analytics.ComeBackCard(player, profile.dailyStreak, "RemindPressed")
			end
			return
		elseif action == "OptInClosed" then
			if os.clock() - active.lastPrompt >= Config.ReminderPromptCooldown then
				active.lastPrompt = os.clock()
				Reminder.Check(player, profile, true)
			end
			return
		end
	end
	if type(action) ~= "string" or os.clock() - (lastRequest[player] or -1) < Settings.actionCooldown then
		if
			action == "Daily"
			and active
			and active.profile.comeBackDay == Catalog.UtcDay()
			and not active.retryNotice
		then
			active.retryNotice = true
			send(player, active, "Please wait a moment and try again.")
			task.delay(Settings.actionCooldown, function()
				active.retryNotice = false
			end)
		end
		return
	end
	lastRequest[player] = os.clock()
	local record = records[player]
	local id = if type(argument) == "string" then argument else ""
	local title = if action == "Title" then Catalog.GetTitle(id) else nil
	if not record then
		updated:FireClient(player, {
			notice = "Progress is loading or unavailable.",
			titleResult = if title then title.id else nil,
		})
		return
	end
	local p = record.profile
	rollDay(p)
	rollWeek()
	local message: string? = nil
	if action == "Group" then
		claimGroup(player, record) -- yields while Roblox checks the membership
		return
	end
	if action == "Snapshot" then
		updateTime(record)
	elseif action == "Buy" then
		message = buy(player, p, id)
	elseif action == "VipBundle" then
		promptVipBundle(player, record)
		return
	elseif action == "ChairProduct" then
		local skin = Catalog.GetSkin(id)
		local productId = MatchTools.ChairProductIds[id]
		if not skin or not skin.robux or player:GetAttribute("InCardMatch") or player:GetAttribute("InTower") then
			return
		end
		if p.skins[id] then
			p.skin = id
			message = "Chair equipped."
		elseif studio or game.GameId ~= MatchTools.UniverseId then
			message = "Robux purchases aren't available in Studio."
		elseif not productId or productId <= 0 then
			message = "This chair isn't available yet."
		else
			local ok = promptCheckout(player, productId)
			if not ok then
				message = "Roblox couldn't open the purchase prompt."
			end
		end
	elseif action == "Equip" then
		-- Chair locker: equip a chair the player owns. Never buys, never touches cash.
		if getItem(Catalog.Skins, id) and p.skins[id] then
			p.skin = id
			message = "Chair equipped."
		else
			message = "You don't own that chair."
		end
	elseif action == "Title" then
		if title and Catalog.OwnsTitle(p, title) then
			p.title = id
		else
			message = "You haven't unlocked that title."
		end
		send(player, record, message, if title then title.id else nil)
		return
	elseif action == "Daily" and p.lastDaily ~= p.day then
		p.dailyStreak = if p.lastDaily == p.day - 1 then p.dailyStreak + 1 else 1
		p.lastDaily = p.day
		local cash: number, chair: string?
		message, cash, chair = grantDaily(p, p.dailyStreak)
		if argument == "ComeBack" and record.shownThisVisit and p.comeBackDay == p.day and not record.claimed then
			record.claimed = true
			Analytics.ComeBackCard(player, p.dailyStreak, "Claimed")
		end
		dailyClaimed(player, record)
		Analytics.CashSource(player, cash, p.cash, "TimedReward", "daily")
		if chair then
			Analytics.ChairUnlocked(player, "Daily")
		end
	elseif action == "Playtime" and type(argument) == "number" then
		-- The old one-shot "Gift" is retired: playtime tiers replace it.
		local index = argument :: number
		local tier = Settings.playtimeTiers[index]
		updateTime(record)
		if tier and index == math.floor(index) and not p.playtimeClaims[tostring(index)] then
			if p.playtimeToday >= tier.minutes * 60 then
				p.playtimeClaims[tostring(index)] = true
				local cash, skin, bonus = Catalog.PlaytimePrize(index, p.skins)
				p.cash += cash
				Analytics.CashSource(player, cash, p.cash, "TimedReward", "playtime-" .. index)
				if skin then
					p.skins[skin] = true
					Analytics.ChairUnlocked(player, "Playtime")
				end
				if bonus then
					p.boosts[bonus] = p.boosts[bonus] or 1
				end
				message = "Playtime reward claimed!"
			end
		end
	elseif action == "Quest" then
		local quest = getItem(Catalog.Quests, id)
		if quest and not p.claims[id] and (p.quests[id] or 0) >= quest.target then
			p.claims[id] = true
			p.questsClaimed += 1
			p.cash += quest.cash
			Analytics.CashSource(player, quest.cash, p.cash, "Gameplay", "quest-" .. id)
			message = "Quest reward claimed!"
		end
	elseif
		action == "Vote"
		and Config.ChallengerVotingEnabled
		and (argument == 1 or argument == 2)
		and p.voteWeek ~= week
	then
		p.vote = argument :: number
		p.voteWeek = week
		liveVotes[player.UserId] = p.vote
		publishVotes()
		message = "Vote counted!"
	end
	send(player, record, message)
end

function Progression.UseShowcaseChair(player: Player, id: string)
	local skin = Catalog.GetSkin(id)
	if skin then
		onRequest(player, if skin.robux then "ChairProduct" else "Buy", id)
	end
end

-- A completed match also collects every card its player won in the auction: one copy per
-- card, capped at its rarity’s set target. Reaching the target pays that card's set reward
-- once (cardRewards), in the same save as the counts.
function Progression.RecordMatch(
	player: Player,
	won: boolean?,
	cardIds: { string },
	mode: string,
	completed: boolean,
	revealed: { RevealedCard }?
)
	local record = records[player]
	if not record then
		return
	end
	local p = record.profile
	rollDay(p)
	if completed and (mode == "Practice" or mode == "Duel" or mode == "Party") then
		eligibleResult(player, record)
	end
	if mode == "Practice" then
		if completed and not won then
			send(player, record)
		end
		if completed and won then
			local previousLevel = Config.BotLevel(p.botWins)
			p.botWins += 1
			p.cash += Settings.botWinCash
			Analytics.CashSource(player, Settings.botWinCash, p.cash, "Gameplay", "bot-win")
			local level = Config.BotLevel(p.botWins)
			if level > previousLevel then
				Analytics.BotLevelUp(player, level)
			end
			local progress = if level > previousLevel then "Bot level up! Level " .. level else "Bot level " .. level
			send(player, record, "+$" .. Settings.botWinCash .. " match reward · " .. progress)
		end
		return
	end
	if completed and mode == "Duel" and revealed then
		local build = validateBuild(revealed, os.time())
		if build then
			keepBuild(p.bestBuilds, build)
		end
	end
	-- The auction supplies these IDs. Forfeits can still count toward the buy quest.
	local bought = 0
	local completedSets: { CardSet } = {}
	for _, id in cardIds do
		local set = CardSets[id]
		if set then
			bought += 1
			if not completed then
				continue
			end
			local count = p.cards[id] or 0
			if count < set.target then
				count += 1
				p.cards[id] = count
			end
			if count >= set.target and not p.cardRewards[id] then
				p.cardRewards[id] = true
				p.cash += set.cash
				Analytics.CashSource(player, set.cash, p.cash, "Gameplay", "index-" .. id)
				table.insert(completedSets, set)
			end
		end
	end
	p.matches += 1
	p.quests.play = (p.quests.play or 0) + 1
	p.quests.buy = (p.quests.buy or 0) + bought
	local payout = if won then Settings.winCash else Settings.matchCash
	if won then
		p.wins += if p.boosts.doubleWins then 2 else 1
		p.streak += if p.boosts.doubleStreak then 2 else 1
		p.bestStreak = math.max(p.bestStreak, p.streak)
		p.quests.win = (p.quests.win or 0) + 1
		if p.boosts.doubleCash then
			payout *= 2
		end
		for _, id in { "doubleCash", "doubleWins", "doubleStreak" } do
			local count = p.boosts[id] or 0
			p.boosts[id] = if count > 1 then count - 1 else nil
		end
	elseif won == false then
		p.streak = 0
	end
	local paid = math.floor(payout * (1 + record.friendBoost / 100))
	p.cash += paid
	Analytics.CashSource(player, paid, p.cash, "Gameplay", if won then "match-win" else "match-play")
	local message = "+$" .. payout .. " match reward"
	for _, set in completedSets do
		message ..= "\nSet complete: " .. set.name .. "! +$" .. withCommas(set.cash)
	end
	send(player, record, message)
end

function Progression.GetTower(player: Player): (number?, number)
	local record = records[player]
	return if record then record.profile.floor else nil, if record then record.profile.tower.skips else 0
end

function Progression.GetBotWins(player: Player): number?
	local record = records[player]
	return if record then record.profile.botWins else nil
end

function Progression.GetTutorial(player: Player): string?
	local record = records[player]
	return if record then record.profile.tutorial else nil
end

function Progression.CompleteTutorial(player: Player): boolean
	local record = records[player]
	if not record or record.profile.tutorial ~= "new" then
		return false
	end
	record.profile.tutorial = "done"
	eligibleResult(player, record)
	record.profile.cash += Settings.tutorialCash
	Analytics.CashSource(player, Settings.tutorialCash, record.profile.cash, "Onboarding", "tutorial")
	send(player, record, "Tutorial complete! +$" .. Settings.tutorialCash)
	return save(player, false)
end

function Progression.SkipTutorial(player: Player)
	local record = records[player]
	if record and record.profile.tutorial == "new" then
		record.profile.tutorial = "skipped"
		send(player, record, "Tutorial skipped")
		save(player, false)
	end
end

function Progression.TutorialLobbyNotice(player: Player)
	local record = records[player]
	if record then
		send(player, record, "Sit at any table to duel players, or tap PLAY WITH AI.")
	end
end

type TowerChange = { floor: number?, reward: number?, receipt: string?, consume: boolean? }

local function writeTower(player: Player, change: TowerChange): boolean
	local record = records[player]
	if not record then
		return false
	end
	while record.saving do
		task.wait(0.1)
	end
	if records[player] ~= record or not player.Parent or shuttingDown then
		return false
	end
	record.saving = true
	local operation = HttpService:GenerateGUID(false)

	local function mutate(profile: Profile): boolean
		local tower = profile.tower
		if tower.operation == operation then
			return true
		end
		if change.receipt then
			if not tower.receipts[change.receipt] then
				tower.receipts[change.receipt] = true
				tower.skips += 1
			end
		else
			local floor = change.floor
			if not floor or floor > Config.TowerFloors then
				return false
			end
			if floor == tower.floor then
				return true
			end -- recover an acknowledged-late write
			if floor ~= tower.floor + 1 then
				return false
			end
			if change.consume then
				if floor >= Config.TowerFloors or tower.skips == 0 then
					return false
				end
				tower.skips -= 1
			end
			local reward = change.reward or 0
			tower.earned += reward
			profile.cash += reward
			tower.floor = floor
			profile.floor = floor
		end
		tower.operation = operation
		return true
	end

	-- Analytics: what the confirmed write added to the live profile (read right around the
	-- live change, never inside UpdateAsync, which can run more than once).
	local earnedBefore = 0
	local confirmed
	if studio then
		earnedBefore = record.profile.tower.earned
		confirmed = change.receipt == nil and mutate(record.profile)
	else
		local snapshot = HttpService:JSONEncode(record.profile)
		local ok, result = retry(function()
			return store:UpdateAsync(tostring(player.UserId), function(old)
				if type(old) ~= "table" or old.session ~= session then
					return nil
				end
				local copy = normalize(HttpService:JSONDecode(snapshot))
				local stored = normalize(old.profile)
				syncTower(copy, stored.tower)
				syncEntitlements(copy, stored)
				if not mutate(copy) then
					return nil
				end
				return { profile = copy, session = session, expires = os.time() + LEASE }
			end)
		end)
		confirmed = ok and result ~= nil
		if confirmed then
			earnedBefore = record.profile.tower.earned
			syncTower(record.profile, result.profile.tower)
			syncEntitlements(record.profile, result.profile)
		end
	end
	record.saving = false
	if confirmed then
		local earned = record.profile.tower.earned - earnedBefore
		Analytics.CashSource(
			player,
			earned,
			record.profile.cash,
			if change.consume then "IAP" else "Gameplay",
			if change.consume then "tower-skip" else "tower-clear"
		)
	end
	if confirmed and player.Parent then
		send(player, record)
	end
	return confirmed
end

function Progression.ClearTowerFloor(player: Player, floor: number): boolean
	return writeTower(player, { floor = floor, reward = Config.TowerReward(floor) })
end

function Progression.UseTowerSkip(player: Player, floor: number): boolean
	return writeTower(player, { floor = floor, reward = Config.TowerReward(floor), consume = true })
end

function Progression.GrantTowerSkip(player: Player, receipt: string): boolean
	return writeTower(player, { receipt = receipt })
end

-- Robux reward products (CheckoutService routes their receipts here). Each is
-- idempotent per PurchaseId: the receipt is saved in the same write as the reward.
local function advanceDaily(profile: Profile)
	if profile.lastDaily ~= profile.day then
		profile.dailyStreak = if profile.lastDaily == profile.day - 1 then profile.dailyStreak + 1 else 1
		profile.lastDaily = profile.day
	else
		profile.dailyStreak += 1 -- today's is claimed: unlock the next day now
	end
	grantDaily(profile, profile.dailyStreak)
end

local function applyProduct(profile: Profile, kind: string, purchaseId: string): boolean
	if string.sub(kind, 1, 6) == "Chair:" then
		local id = string.sub(kind, 7)
		local skin = Catalog.GetSkin(id)
		if not skin or not skin.robux then
			return false
		end
		if not profile.chairReceipts[purchaseId] then
			profile.chairReceipts[purchaseId] = true
			profile.skins[id] = true
			profile.skin = id
		end
		return true
	end
	if string.sub(kind, 1, 6) == "Title:" then
		local id = string.sub(kind, 7)
		local title = Catalog.GetTitle(id)
		if not title or title.wins == nil then
			return false
		end
		if not profile.titleReceipts[purchaseId] then
			profile.titleReceipts[purchaseId] = true
			profile.titlesBought[id] = true
			profile.title = id
		end
		return true
	end
	if profile.rewardReceipts[purchaseId] then
		return true
	end
	if kind == "VipBundle" then
		if not vipOffer then
			return false
		end
		profile.offers.vip = true
		grantBundleContents(profile, vipOffer, false)
		profile.rewardReceipts[purchaseId] = true
		return true
	end
	rollDay(profile)
	rollPlaytime(profile)
	if kind == "SkipDay" then
		advanceDaily(profile)
	elseif kind == "ClaimAll" then
		for _ = 1, 7 do -- every remaining day of this 7-day week
			advanceDaily(profile)
			if profile.dailyStreak % 7 == 0 then
				break
			end
		end
	elseif kind == "SkipPlaytime" then
		local last = Settings.playtimeTiers[#Settings.playtimeTiers]
		profile.playtimeToday = math.max(profile.playtimeToday, last.minutes * 60)
	elseif string.sub(kind, 1, 6) == "Boost:" then
		local id = string.sub(kind, 7)
		local offer = getItem(Catalog.Offers, id)
		if not offer or offer.kind ~= "boost" then
			return false
		end
		profile.boosts[id] = (profile.boosts[id] or 0) + 1
	elseif string.sub(kind, 1, 9) == "CashPack:" then
		local pack = getItem(Catalog.CashPacks, string.sub(kind, 10))
		if not pack then
			return false
		end
		profile.cash += pack.cash
	else
		return false
	end
	profile.rewardReceipts[purchaseId] = true
	return true
end

-- Analytics for a confirmed product: the cash and daily chairs it added to the live profile.
local function logProduct(player: Player, profile: Profile, kind: string, cashBefore: number, skinsBefore: Flags)
	local daily = kind == "SkipDay" or kind == "ClaimAll"
	local record = records[player]
	if daily and record and record.profile == profile then
		dailyClaimed(player, record)
	end
	local sku = if string.sub(kind, 1, 9) == "CashPack:"
		then "cashpack-" .. string.sub(kind, 10)
		elseif daily then "daily"
		elseif kind == "VipBundle" then "bundle-vip"
		else nil
	if sku then
		Analytics.CashSource(player, profile.cash - cashBefore, profile.cash, "IAP", sku)
	end
	if daily then
		for id in profile.skins do
			if not skinsBefore[id] then
				Analytics.ChairUnlocked(player, "Daily")
			end
		end
	end
end

function Progression.GrantRewardProduct(player: Player, kind: string, purchaseId: string): boolean
	local record = records[player]
	if not record then
		return false
	end
	while record.saving do
		task.wait(0.1)
	end
	if records[player] ~= record or not player.Parent or shuttingDown then
		return false
	end
	record.saving = true
	local confirmed
	if studio then
		local cash, skins = record.profile.cash, table.clone(record.profile.skins)
		confirmed = applyProduct(record.profile, kind, purchaseId)
		if confirmed then
			logProduct(player, record.profile, kind, cash, skins)
		end
	else
		updateTime(record)
		local snapshot = HttpService:JSONEncode(record.profile)
		local ok, result = retry(function()
			return store:UpdateAsync(tostring(player.UserId), function(old)
				if type(old) ~= "table" or old.session ~= session then
					return nil
				end
				local stored = normalize(old.profile)
				local copy = normalize(HttpService:JSONDecode(snapshot))
				syncTower(copy, stored.tower)
				syncEntitlements(copy, stored)
				for id in stored.rewardReceipts do
					copy.rewardReceipts[id] = true
				end
				if not applyProduct(copy, kind, purchaseId) then
					return nil
				end
				return { profile = copy, session = session, expires = os.time() + LEASE }
			end)
		end)
		confirmed = ok and result ~= nil
		if confirmed then
			syncEntitlements(record.profile, result.profile)
			local cash, skins = record.profile.cash, table.clone(record.profile.skins)
			applyProduct(record.profile, kind, purchaseId)
			logProduct(player, record.profile, kind, cash, skins)
		end
	end
	record.saving = false
	if confirmed and player.Parent then
		send(player, record)
	end
	return confirmed
end

function Progression.IsLoaded(player: Player): boolean
	return records[player] ~= nil
end

function Progression.GetRankings()
	return rankings
end

local function refreshRankings()
	local fresh = {}
	for _, key in boardKeys do
		local entries = {}
		if not studio then
			pcall(function()
				local page =
					DataStoreService:GetOrderedDataStore("Lobby_" .. key):GetSortedAsync(false, RANKED):GetCurrentPage()
				local ids = {}
				for _, result in page do
					local userId = tonumber(result.key)
					if userId then
						table.insert(ids, userId)
					end
				end
				-- One batched lookup for display names and @usernames.
				local infos = {}
				local ok, found = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, ids)
				if ok and type(found) == "table" then
					for _, info in found do
						infos[info.Id] = info
					end
				end
				for _, result in page do
					local userId = tonumber(result.key)
					if userId then
						local info = infos[userId]
						local fallback = "Player " .. result.key
						table.insert(entries, {
							name = if info then info.DisplayName else fallback,
							username = if info then info.Username else fallback,
							score = result.value,
							userId = userId,
						})
					end
				end
			end)
		end
		if #entries == 0 then
			for player, record in records do
				table.insert(entries, {
					name = player.DisplayName,
					username = player.Name,
					score = (record.profile :: any)[key],
					userId = player.UserId,
				})
			end
			table.sort(entries, function(a, b)
				return a.score > b.score
			end)
		end
		fresh[key] = entries
	end
	rankings = fresh
end

function Progression.Start()
	rollWeek()
	publishVotes()
	voteTally.Parent = ReplicatedStorage
	request.OnServerEvent:Connect(onRequest)
	MarketplaceService.PromptProductPurchaseFinished:Connect(
		function(userId: number, productId: number, bought: boolean)
			local buyer = Players:GetPlayerByUserId(userId)
			if buyer then
				buyer:SetAttribute("LobbyPurchasePending", nil)
			end
			if productId == MatchTools.VipBundleProductId and not bought then
				local player = Players:GetPlayerByUserId(userId)
				if player then
					vipPrompts[player] = nil
				end
			end
		end
	)
	Players.PlayerAdded:Connect(loadPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
		vipPrompts[player] = nil
		if records[player] then
			save(player, true)
		else
			left[player] = true
			task.delay(LEASE, function()
				left[player] = nil
			end)
		end
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end
	game:BindToClose(function()
		shuttingDown = true
		local pending = 0
		for player in records do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
	task.spawn(function()
		while not shuttingDown do
			for player, record in records do
				task.spawn(function()
					local count = 0
					for other in records do
						if other ~= player then
							local ok, isFriend = pcall(player.IsFriendsWithAsync, player, other.UserId)
							if ok and isFriend then
								count += 1
							end
						end
					end
					record.friendBoost = math.min(Settings.maxFriendPercent, count * Settings.friendPercent)
					if records[player] == record and player.Parent then
						updateTime(record)
						send(player, record)
					end
				end)
			end
			task.wait(20)
		end
	end)
	while not shuttingDown do
		refreshRankings()
		task.wait(Settings.playtimeSaveSeconds)
		for player in records do
			task.spawn(save, player, false)
		end
	end
end

return Progression
