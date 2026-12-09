--!strict
local LobbyCatalog = {}

LobbyCatalog.Settings = {
	startingCash = 250,
	winCash = 100,
	matchCash = 30,
	dailyCash = 150,
	friendPercent = 10,
	maxFriendPercent = 30,
	rotationSeconds = 900,
	giftSeconds = 300, -- retired one-shot gift (replaced by playtimeTiers)
	groupCash = 250, -- GROUP tab: one-time reward for group members (Config.GroupId)
	-- DAILY tab: one day in each 7-day week gives a chair skin on a ray burst instead of
	-- cash (or double cash if the player already owns it).
	dailyChairDay = 4,
	dailyChairSkin = "frost",
	-- PLAYTIME tab: today's (UTC) playtime unlocks each tier; each is claimed once a day.
	-- bonus "doubleCash" = 2x cash on the next win. skin = a chair skin (or its price in
	-- cash if already owned).
	playtimeTiers = {
		{ minutes = 5, cash = 40 },
		{ minutes = 10, cash = 60 },
		{ minutes = 15, cash = 80 },
		{ minutes = 30, cash = 120 },
		{ minutes = 60, cash = 200, bonus = "doubleCash" },
		{ minutes = 120, cash = 300, skin = "ruby" },
	} :: { { minutes: number, cash: number, bonus: string?, skin: string? } },
	playtimeSaveSeconds = 60,
	actionCooldown = 0.3,
	maxFloor = 100,
}

function LobbyCatalog.DailyReward(streak: number): number
	return LobbyCatalog.Settings.dailyCash + 25 * math.clamp(streak - 1, 0, 6)
end

-- The prize for a given streak day: cash, plus a chair skin on the chair day of the week.
-- ownedSkins: the player's skins (a skin they own turns into double cash instead).
function LobbyCatalog.DailyPrize(streak: number, ownedSkins: { [string]: boolean }): (number, string?)
	local settings = LobbyCatalog.Settings
	local dayInWeek = (streak - 1) % 7 + 1
	if dayInWeek == settings.dailyChairDay then
		if not ownedSkins[settings.dailyChairSkin] then
			return 0, settings.dailyChairSkin
		end
		return 2 * LobbyCatalog.DailyReward(streak), nil
	end
	return LobbyCatalog.DailyReward(streak), nil
end

-- A playtime tier's prize: cash, optional skin (if not owned yet) and optional bonus.
function LobbyCatalog.PlaytimePrize(index: number, ownedSkins: { [string]: boolean }): (number, string?, string?)
	local tier = LobbyCatalog.Settings.playtimeTiers[index]
	local cash, skin = tier.cash, tier.skin
	if skin and ownedSkins[skin] then
		for _, item in LobbyCatalog.Skins do
			if item.id == skin then
				cash += item.price -- already owned: its price in cash instead
			end
		end
		skin = nil
	end
	return cash, skin, tier.bonus
end

-- The current UTC day number (rewards reset at midnight UTC).
function LobbyCatalog.UtcDay(now: number?): number
	return math.floor((now or os.time()) / 86400)
end

LobbyCatalog.Skins = {
	{ id = "classic", name = "Classic", price = 0, color = Color3.fromRGB(102, 71, 48) },
	{ id = "arcade", name = "Thunder Ronin", price = 120, color = Color3.fromRGB(31, 107, 255) },
	{ id = "lime", name = "Jade Guardian", price = 140, color = Color3.fromRGB(61, 220, 74) },
	{ id = "sun", name = "Solar Captain", price = 160, color = Color3.fromRGB(255, 210, 31) },
	{ id = "grape", name = "Eclipse Mage", price = 180, color = Color3.fromRGB(139, 92, 246) },
	{ id = "ruby", name = "Ember Sentinel", price = 200, color = Color3.fromRGB(255, 59, 59) },
	{ id = "frost", name = "Frost Shrine", price = 220, color = Color3.fromRGB(150, 252, 240) },
}

LobbyCatalog.Titles = {
	{ id = "rookie", name = "Rookie", wins = 0 },
	{ id = "contender", name = "Contender", wins = 3 },
	{ id = "champion", name = "Champion", wins = 10 },
	{ id = "legend", name = "Arena Legend", wins = 25 },
}

LobbyCatalog.Offers = {
	{ id = "starter", name = "Starter Kit", price = 75, description = "Thunder Ronin chair" },
	{ id = "duo", name = "Color Clash Bundle", price = 300, description = "Ember Sentinel and Eclipse Mage chairs" },
	{ id = "doubleCash", name = "2× Cash", price = 100, description = "Double cash on your next win" },
	{ id = "doubleWins", name = "2× Wins", price = 160, description = "One extra win on your next victory" },
	{
		id = "doubleStreak",
		name = "2× Streak",
		price = 140,
		description = "One extra streak point on your next victory",
	},
	{ id = "vip", name = "VIP Pass", price = 500, description = "VIP title and Solar Captain chair" },
}

LobbyCatalog.Quests = {
	{ id = "play", name = "Finish 2 matches", target = 2, cash = 100 },
	{ id = "win", name = "Win a match", target = 1, cash = 120 },
	{ id = "buy", name = "Acquire 5 auction cards", target = 5, cash = 75 },
}

LobbyCatalog.VoteOptions = { "Storm Sentinel", "Solar Striker" }
LobbyCatalog.AuctionActions = { "Swipe", "Trade", "Mist", "Turn", "Splash" }
LobbyCatalog.BuildActions = { "Scan", "Hint", "Cycle", "Exchange", "Reverse", "Odds" }

function LobbyCatalog.GetStock(now: number): ({ string }, number)
	local duration = LobbyCatalog.Settings.rotationSeconds
	local rotation = math.floor(now / duration)
	local stock = {}
	for i = 1, 3 do
		table.insert(stock, LobbyCatalog.Skins[2 + (rotation + i - 1) % (#LobbyCatalog.Skins - 1)].id)
	end
	return stock, (rotation + 1) * duration
end

return LobbyCatalog
