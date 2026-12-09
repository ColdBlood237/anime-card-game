--!strict
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")

local Config = require(ReplicatedStorage.Shared.Config)
local Catalog = require(ReplicatedStorage.Shared.LobbyCatalog)
local Settings = Catalog.Settings
local Remotes = ReplicatedStorage.Remotes
local request = Remotes.LobbyRequest :: RemoteEvent
local updated = Remotes.LobbyUpdated :: RemoteEvent
local studio = RunService:IsStudio()
local store = DataStoreService:GetDataStore("PlayerProgressV1")
local session = HttpService:GenerateGUID(false)
local LEASE = 240

type Flags = { [string]: boolean }
type TowerProgress = { floor: number, earned: number, skips: number, receipts: Flags, operation: string }
type Profile = {
	cash: number,
	wins: number,
	matches: number,
	streak: number,
	bestStreak: number,
	floor: number,
	tower: TowerProgress,
	playtime: number,
	spins: number, -- Preserve saved balances while the wheel is unavailable.
	skins: Flags,
	offers: Flags,
	boosts: Flags,
	skin: string,
	title: string,
	lastDaily: number,
	day: number,
	dailyStreak: number,
	lastGift: number,
	quests: { [string]: number },
	claims: Flags,
	voteWeek: number,
	vote: number,
}
type Record =
	{ profile: Profile, saving: boolean, joined: number, lastTick: number, gift: boolean, friendBoost: number }

local Progression = {}
local records: { [Player]: Record } = {}
local lastRequest: { [Player]: number } = {}
local left: { [Player]: boolean } = {}
local shuttingDown = false
local feedback: { [number]: string } = {}
local feedbackCounts = Instance.new("Folder")
feedbackCounts.Name = "ArenaFeedbackTally"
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
		wins = 0,
		matches = 0,
		streak = 0,
		bestStreak = 0,
		floor = 0,
		tower = { floor = 0, earned = 0, skips = 0, receipts = {}, operation = "" },
		playtime = 0,
		spins = 0,
		skins = { classic = true },
		offers = {},
		boosts = {},
		skin = "classic",
		title = "rookie",
		lastDaily = -1,
		day = -1,
		dailyStreak = 0,
		lastGift = 0,
		quests = {},
		claims = {},
		voteWeek = -1,
		vote = 0,
	}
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
	if type(value.tower) ~= "table" then
		fresh.tower.floor = fresh.floor -- migrate legacy table Tower progress
	end
	fresh.floor = fresh.tower.floor
	fresh.skins.classic = true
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
	if profile.title == "vip" then
		return "VIP"
	end
	for _, title in Catalog.Titles do
		if title.id == profile.title then
			return title.name
		end
	end
	return "Rookie"
end

local function send(player: Player, record: Record, notice: string?)
	local p = record.profile
	rollDay(p)
	rollWeek()
	local counts = { 0, 0 }
	for _, vote in liveVotes do
		counts[vote] += 1
	end
	local stock, refresh = Catalog.GetStock(os.time())
	player:SetAttribute("LobbyCash", p.cash)
	player:SetAttribute("LobbyTitle", titleName(p))
	player:SetAttribute("LobbyStreak", p.streak)
	player:SetAttribute("ChairSkin", p.skin)
	local publicProfile = table.clone(p)
	local data = publicProfile :: any
	data.tower = nil -- receipt and operation IDs stay on the server
	player:SetAttribute("TowerSkipCredits", p.tower.skips)
	-- This week's confirmed ballot (0 = none), so the voter's own client can mark it.
	player:SetAttribute("ChallengerVote", if p.voteWeek == week then p.vote else 0)
	updated:FireClient(player, {
		profile = publicProfile,
		stock = stock,
		refresh = refresh,
		gift = record.gift,
		giftAt = math.max(record.joined, p.lastGift) + Settings.giftSeconds,
		friendBoost = record.friendBoost,
		votes = counts,
		rankings = rankings,
		notice = notice,
	})
end

local function updateTime(record: Record)
	local now = os.time()
	record.profile.playtime += math.max(0, now - record.lastTick)
	record.lastTick = now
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

local function save(player: Player, release: boolean)
	local record = records[player]
	if not record then
		return
	end
	while record.saving do
		task.wait(0.1)
	end
	if records[player] ~= record then
		return
	end
	record.saving = true
	updateTime(record)
	if not studio then
		local snapshot = HttpService:JSONEncode(record.profile)
		local ok, result = retry(function()
			return store:UpdateAsync(tostring(player.UserId), function(old)
				if type(old) ~= "table" or old.session ~= session then
					return nil
				end
				local copy = normalize(HttpService:JSONDecode(snapshot))
				syncTower(copy, normalize(old.profile).tower)
				return { profile = copy, session = if release then "" else session, expires = os.time() + LEASE }
			end)
		end)
		if ok and not result and not release then
			records[player] = nil
			updated:FireClient(player, { notice = "Progress is locked by another session. Rejoin to continue." })
		elseif ok and result then
			syncTower(record.profile, result.profile.tower)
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
end

local function loadPlayer(player: Player)
	if records[player] or shuttingDown then
		return
	end
	local profile = defaults()
	if not studio then
		local ok, result = retry(function()
			return store:UpdateAsync(tostring(player.UserId), function(old)
				if
					type(old) == "table"
					and old.session ~= session
					and old.session ~= ""
					and (old.expires or 0) > os.time()
				then
					return nil
				end
				return {
					profile = normalize(if type(old) == "table" then old.profile else nil),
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
	end
	local now = os.time()
	local record = { profile = profile, saving = false, joined = now, lastTick = now, gift = false, friendBoost = 0 }
	records[player] = record
	if left[player] or not player.Parent or shuttingDown then
		save(player, true)
		left[player] = nil
		return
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

local function buy(profile: Profile, id: string): string
	local skin = getItem(Catalog.Skins, id)
	if skin then
		if profile.skins[id] then
			profile.skin = id
			return "Chair equipped."
		end
		local stock = Catalog.GetStock(os.time())
		if not table.find(stock, id) or profile.cash < skin.price then
			return "Chair is out of stock or you need more cash."
		end
		profile.cash -= skin.price
		profile.skins[id] = true
		profile.skin = id
		return "Chair purchased and equipped."
	end

	local offer = getItem(Catalog.Offers, id)
	if not offer or profile.cash < offer.price then
		return "Offer unavailable or you need more cash."
	end
	if profile.offers[id] or profile.boosts[id] then
		return "You already have this."
	end
	profile.cash -= offer.price
	if id == "starter" then
		profile.offers[id] = true
		profile.skins.arcade = true
	elseif id == "duo" then
		profile.offers[id] = true
		profile.skins.ruby = true
		profile.skins.grape = true
	elseif id == "vip" then
		profile.offers[id] = true
		profile.skins.sun = true
	else
		profile.boosts[id] = true
	end
	return "Purchased!"
end

local function onRequest(player: Player, action: unknown, argument: unknown)
	if type(action) ~= "string" or os.clock() - (lastRequest[player] or -1) < Settings.actionCooldown then
		return
	end
	lastRequest[player] = os.clock()
	local record = records[player]
	if not record then
		updated:FireClient(player, { notice = "Progress is loading or unavailable." })
		return
	end
	local p = record.profile
	rollDay(p)
	rollWeek()
	local message: string? = nil
	local id = if type(argument) == "string" then argument else ""
	if action == "Snapshot" then
		updateTime(record)
	elseif action == "Buy" then
		message = buy(p, id)
	elseif action == "Title" then
		local title = getItem(Catalog.Titles, id)
		if (title and p.wins >= title.wins) or (id == "vip" and p.offers.vip) then
			p.title = id
			message = "Title equipped."
		end
	elseif action == "Daily" and p.lastDaily ~= p.day then
		p.dailyStreak = if p.lastDaily == p.day - 1 then p.dailyStreak + 1 else 1
		p.lastDaily = p.day
		p.cash += Catalog.DailyReward(p.dailyStreak)
		message = "Daily cash claimed!"
	elseif
		action == "Gift"
		and not record.gift
		and os.time() >= math.max(record.joined, p.lastGift) + Settings.giftSeconds
	then
		record.gift = true
		p.lastGift = os.time()
		p.cash += 100
		message = "Free gift claimed!"
	elseif action == "Quest" then
		local quest = getItem(Catalog.Quests, id)
		if quest and not p.claims[id] and (p.quests[id] or 0) >= quest.target then
			p.claims[id] = true
			p.cash += quest.cash
			message = "Quest reward claimed!"
		end
	elseif action == "Vote" and (argument == 1 or argument == 2) and p.voteWeek ~= week then
		p.vote = argument :: number
		p.voteWeek = week
		liveVotes[player.UserId] = p.vote
		publishVotes()
		message = "Vote counted!"
	elseif action == "Feedback" and table.find({ "Balance", "Controls", "Lobby", "Connection" }, id) then
		local prior = feedback[player.UserId]
		if prior ~= id then
			if prior then
				feedbackCounts:SetAttribute(prior, ((feedbackCounts:GetAttribute(prior) or 1) :: number) - 1)
			end
			feedbackCounts:SetAttribute(id, ((feedbackCounts:GetAttribute(id) or 0) :: number) + 1)
			feedback[player.UserId] = id
		end
		message = "Feedback recorded for this server."
	end
	send(player, record, message)
end

function Progression.RecordMatch(player: Player, won: boolean?, bought: number, mode: string)
	local record = records[player]
	if not record then
		return
	end
	local p = record.profile
	rollDay(p)
	if mode == "Practice" then
		return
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
		p.boosts.doubleCash, p.boosts.doubleWins, p.boosts.doubleStreak = nil, nil, nil
	elseif won == false then
		p.streak = 0
	end
	p.cash += math.floor(payout * (1 + record.friendBoost / 100))
	send(player, record, "+$" .. payout .. " match reward")
end

function Progression.GetTower(player: Player): (number?, number)
	local record = records[player]
	return if record then record.profile.floor else nil, if record then record.profile.tower.skips else 0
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

	local confirmed
	if studio then
		confirmed = change.receipt == nil and mutate(record.profile)
	else
		local snapshot = HttpService:JSONEncode(record.profile)
		local ok, result = retry(function()
			return store:UpdateAsync(tostring(player.UserId), function(old)
				if type(old) ~= "table" or old.session ~= session then
					return nil
				end
				local copy = normalize(HttpService:JSONDecode(snapshot))
				syncTower(copy, normalize(old.profile).tower)
				if not mutate(copy) then
					return nil
				end
				return { profile = copy, session = session, expires = os.time() + LEASE }
			end)
		end)
		confirmed = ok and result ~= nil
		if confirmed then
			syncTower(record.profile, result.profile.tower)
		end
	end
	record.saving = false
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
	feedbackCounts.Parent = ServerStorage
	rollWeek()
	publishVotes()
	voteTally.Parent = ReplicatedStorage
	request.OnServerEvent:Connect(onRequest)
	Players.PlayerAdded:Connect(loadPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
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
