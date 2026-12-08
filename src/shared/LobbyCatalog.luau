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
	giftSeconds = 300,
	playtimeSaveSeconds = 60,
	actionCooldown = 0.3,
	maxFloor = 100,
}

function LobbyCatalog.DailyReward(streak: number): number
	return LobbyCatalog.Settings.dailyCash + 25 * math.clamp(streak - 1, 0, 6)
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
	{ id = "starter", name = "Starter Kit", price = 75, description = "Thunder Ronin chair and a wheel spin" },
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
	{ id = "lucky", name = "Lucky Spin Boost", price = 90, description = "Two grand-prize tickets on your next spin" },
	{ id = "spin", name = "Wheel Spin", price = 80, description = "Earn or buy spins with game cash" },
}

LobbyCatalog.Prizes = {
	{ name = "75 cash", cash = 75 },
	{ name = "150 cash", cash = 150 },
	{ name = "Bonus spin", spin = 1 },
	{ name = "Frost Shrine chair", skin = "frost", cash = 250 },
	{ name = "40 cash", cash = 40 },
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
