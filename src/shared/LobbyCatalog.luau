--!strict
local LobbyCatalog = {}

LobbyCatalog.Settings = {
	startingCash = 250,
	winCash = 100,
	matchCash = 30,
	dailyCash = 150,
	friendPercent = 10,
	maxFriendPercent = 30,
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

-- The card index: each tier's tab name, how many copies of one card complete its set,
-- and the cash paid once when it does. Tiers run lowest to highest (see game.md).
export type CardTier = { id: string, name: string, target: number, cash: number }
LobbyCatalog.CardTiers = {
	{ id = "C", name = "COMMON", target = 10, cash = 500 },
	{ id = "B", name = "RARE", target = 15, cash = 1000 },
	{ id = "A", name = "EPIC", target = 20, cash = 5000 },
	{ id = "S", name = "LEGENDARY", target = 20, cash = 10000 },
} :: { CardTier }

function LobbyCatalog.CardTier(tierId: string): CardTier
	for _, tier in LobbyCatalog.CardTiers do
		if tier.id == tierId then
			return tier
		end
	end
	return LobbyCatalog.CardTiers[1]
end

LobbyCatalog.Skins = {
	{ id = "classic", name = "Classic", price = 0, color = Color3.fromRGB(102, 71, 48) },
	{ id = "arcade", name = "Thunder Ronin", price = 120, color = Color3.fromRGB(31, 107, 255) },
	{ id = "lime", name = "Jade Guardian", price = 140, color = Color3.fromRGB(61, 220, 74) },
	{ id = "sun", name = "Solar Captain", price = 160, color = Color3.fromRGB(255, 210, 31) },
	{ id = "grape", name = "Eclipse Mage", price = 180, color = Color3.fromRGB(139, 92, 246) },
	{ id = "ruby", name = "Ember Sentinel", price = 200, color = Color3.fromRGB(255, 59, 59) },
	{ id = "frost", name = "Frost Shrine", price = 220, color = Color3.fromRGB(150, 252, 240) },
	{ id = "cloudcrest", name = "Cloudcrest", price = 240, color = Color3.fromHex("7AFCFF") },
	{ id = "cinderjet", name = "Cinder Jet", price = 300, color = Color3.fromHex("FFC16A") },
	{ id = "glacier", name = "Glacier Bastion", price = 330, color = Color3.fromHex("A8DCFF") },
	{ id = "sunforge", name = "Sunforge", price = 375, color = Color3.fromHex("FFCA68") },
	{ id = "ferncraft", name = "Ferncraft", price = 180, color = Color3.fromHex("BBDC9A") },
	{ id = "springcoil", name = "Springcoil", price = 260, color = Color3.fromHex("D4FF70") },
	{ id = "lunar", name = "Lunar Arcade", price = 445, color = Color3.fromHex("ACC4FF") },
	{ id = "dawncourt", name = "Dawn Court", price = 550, color = Color3.fromHex("FFF0A3") },
	{ id = "prismrunner", name = "Prism Runner", price = 480, color = Color3.fromHex("FF99E4") },
}

export type Title = {
	id: string,
	name: string,
	wins: number?,
	color: Color3?,
	gradient: { Color3 }?,
	shimmer: boolean?,
}
local rgb = Color3.fromRGB
LobbyCatalog.Titles = {
	{ id = "rookie", name = "Rookie", wins = 0, color = rgb(224, 232, 243) },
	{ id = "contender", name = "Contender", wins = 3, color = rgb(172, 249, 119) },
	{ id = "spark_duelist", name = "Spark Duelist", wins = 6, color = rgb(101, 255, 218) },
	{ id = "champion", name = "Champion", wins = 10, color = rgb(103, 191, 255) },
	{ id = "prism_ace", name = "Prism Ace", wins = 16, color = rgb(205, 159, 255) },
	{ id = "legend", name = "Arena Legend", wins = 25, color = rgb(255, 212, 90) },
	{ id = "bannerbreaker", name = "Bannerbreaker", wins = 40, color = rgb(255, 151, 113) },
	{ id = "crestkeeper", name = "Crestkeeper", wins = 60, gradient = { rgb(177, 255, 176), rgb(43, 221, 175) } },
	{
		id = "rift_tactician",
		name = "Rift Tactician",
		wins = 85,
		gradient = { rgb(218, 183, 255), rgb(147, 122, 255) },
	},
	{ id = "storm_marshal", name = "Storm Marshal", wins = 115, gradient = { rgb(194, 242, 255), rgb(90, 163, 250) } },
	{
		id = "astra_vanguard",
		name = "Astra Vanguard",
		wins = 150,
		gradient = { rgb(218, 251, 255), rgb(109, 211, 255) },
		shimmer = true,
	},
	{
		id = "eclipse_captain",
		name = "Eclipse Captain",
		wins = 200,
		gradient = { rgb(255, 205, 232), rgb(228, 134, 255) },
		shimmer = true,
	},
	{
		id = "dawn_sovereign",
		name = "Dawn Sovereign",
		wins = 275,
		gradient = { rgb(255, 242, 149), rgb(255, 156, 100) },
		shimmer = true,
	},
	{
		id = "arena_ascendant",
		name = "Arena Ascendant",
		wins = 400,
		gradient = { rgb(236, 222, 255), rgb(121, 251, 230) },
		shimmer = true,
	},
	{ id = "vip", name = "VIP", gradient = { rgb(255, 243, 145), rgb(255, 170, 52) } },
} :: { Title }

local titlesById: { [string]: Title } = {}
for _, title in LobbyCatalog.Titles do
	titlesById[title.id] = title
end

function LobbyCatalog.GetTitle(id: string): Title?
	return titlesById[id]
end

-- Shop offers, bought with cash. kind "bundle" = one-time, grants everything in contents
-- (skin = a chair skin id, title = a title id unlocked by owning the bundle, cash = an
-- amount); kind "boost" = a one-win boost. tag: "value" shows the parts' total crossed
-- out, any other text is a short selling line. art: the icon for boosts (ShopView).
export type OfferItem = { skin: string?, title: string?, cash: number? }
export type Offer = {
	id: string,
	name: string,
	price: number,
	description: string,
	kind: string,
	contents: { OfferItem }?,
	tag: string?,
	art: string?,
}
LobbyCatalog.Offers = {
	{
		id = "starter",
		name = "Starter Kit",
		price = 75,
		description = "Thunder Ronin chair",
		kind = "bundle",
		contents = { { skin = "arcade" } },
		tag = "value",
	},
	{
		id = "duo",
		name = "Color Clash Bundle",
		price = 300,
		description = "Ember Sentinel and Eclipse Mage chairs",
		kind = "bundle",
		contents = { { skin = "ruby" }, { skin = "grape" } },
		tag = "value",
	},
	{
		id = "vip",
		name = "VIP Pass",
		price = 500,
		description = "VIP title and Solar Captain chair",
		kind = "bundle",
		contents = { { title = "vip" }, { skin = "sun" } },
		tag = "GOLDEN VIP TITLE",
	},
	{
		id = "doubleCash",
		name = "2× Cash",
		price = 100,
		description = "Double cash on your next win",
		kind = "boost",
		art = "badge2x",
	},
	{
		id = "doubleWins",
		name = "2× Wins",
		price = 160,
		description = "One extra win on your next victory",
		kind = "boost",
		art = "trophy",
	},
	{
		id = "doubleStreak",
		name = "2× Streak",
		price = 140,
		description = "One extra streak point on your next victory",
		kind = "boost",
		art = "flame",
	},
} :: { Offer }

export type TitleOwnership = {
	wins: number,
	titlesBought: { [string]: boolean },
	offers: { [string]: boolean },
}

function LobbyCatalog.OwnsTitle(profile: TitleOwnership, title: Title): boolean
	if title.wins ~= nil and profile.wins >= title.wins then
		return true
	end
	if profile.titlesBought[title.id] == true then
		return true
	end
	for _, offer in LobbyCatalog.Offers do
		if offer.kind == "bundle" and profile.offers[offer.id] == true then
			for _, item in offer.contents or {} do
				if item.title == title.id then
					return true
				end
			end
		end
	end
	return false
end

-- Cash packs sold for Robux (developer products in MatchTools.CashPackProductIds,
-- granted by CheckoutService once per purchase). tag: a tilted ribbon on the card.
LobbyCatalog.CashPacks = {
	{ id = "pocket", name = "Pocket Cash", cash = 500, robux = 25, art = "cash" },
	{ id = "stack", name = "Cash Stack", cash = 1200, robux = 49, art = "cash2" },
	{ id = "chest", name = "Cash Chest", cash = 3000, robux = 99, art = "chestcash", tag = "MOST POPULAR!" },
	{ id = "vault", name = "Cash Vault", cash = 8000, robux = 199, art = "goldchest", tag = "BEST DEAL!" },
} :: { { id: string, name: string, cash: number, robux: number, art: string, tag: string? } }

LobbyCatalog.Quests = {
	{ id = "play", name = "Finish 2 matches", target = 2, cash = 100 },
	{ id = "win", name = "Win a match", target = 1, cash = 120 },
	{ id = "buy", name = "Acquire 5 auction cards", target = 5, cash = 75 },
}

LobbyCatalog.VoteOptions = { "Storm Sentinel", "Solar Striker" }
LobbyCatalog.AuctionActions = { "Swipe", "Trade", "Mist", "Turn", "Splash" }
LobbyCatalog.BuildActions = { "Scan", "Hint", "Cycle", "Exchange", "Reverse", "Odds" }

return LobbyCatalog
