--!strict
export type PaidAuctionKind = "swap" | "steal"
export type PaidBuildKind = "revealAll" | "shuffle"
export type PaidTowerKind = "towerReroll" | "towerReveal" | "towerSeeBest"
export type PaidMatchKind = PaidAuctionKind | PaidBuildKind | PaidTowerKind
local MatchTools = {
	-- Set to the repeatable Tool Credit developer product for this experience.
	ProductId = 3741173360,
	SwapProductId = 3742525975,
	SwapPrice = 15,
	StealProductId = 3742540762,
	StealPrice = 19,
	RevealAllProductId = 3742590130,
	RevealAllPrice = 20,
	ShuffleProductId = 3742590108,
	ShufflePrice = 40,
	TowerSkipProductId = 3743235216,
	TowerSkipLegacyProductId = 3741184329,
	TowerSkipPrice = 39,
	-- Battle Tower build tools (0 = not on sale: the button shows "Unavailable").
	TowerRerollProductId = 3743244137, -- Tower Reroll, R$5
	TowerRerollPrice = 5,
	TowerRevealProductId = 3743244141, -- Tower Reveal All, R$15
	TowerRevealPrice = 15,
	TowerSeeBestProductId = 3743244150, -- Tower See Best, R$9
	TowerSeeBestPrice = 9,
	-- Rewards popup developer products (0 = not created yet; see Config.RewardProductsEnabled).
	SkipDayProductId = 3743269382, -- unlock the next daily reward now, R$25
	ClaimAllProductId = 3743269387, -- claim every remaining day of this daily week, R$45
	SkipPlaytimeProductId = 3743269393, -- unlock every playtime tier for today, R$49
	RewardPrices = table.freeze({ SkipDay = 25, ClaimAll = 45, SkipPlaytime = 49 }), -- Robux, for the badges
	-- Shop cash packs (LobbyCatalog.CashPacks): one developer product per pack (0 = none;
	-- the pack then stays hidden outside Studio). Prices must match LobbyCatalog robux.
	CashPackProductIds = table.freeze({
		pocket = 3742079501, -- Pocket Cash, R$25
		stack = 3742079552, -- Cash Stack, R$49
		chest = 3742079554, -- Cash Chest, R$99
		vault = 3742079559, -- Cash Vault, R$199
	} :: { [string]: number }),
	-- Main experience title products. A missing or zero ID hides the buy button.
	TitleProductIds = table.freeze({
		prism_ace = 3742108933, -- R$19
		rift_tactician = 3742108953, -- R$39
		eclipse_captain = 3742108971, -- R$79
	} :: { [string]: number }),
	BoostPrice = 6,
	BoostProductIds = table.freeze({
		doubleCash = 3742614211,
		doubleWins = 3742614244,
		doubleStreak = 3742614273,
	} :: { [string]: number }),
	ChairProductIds = table.freeze({ frostflame = 3742372445 } :: { [string]: number }),
	VipBundleProductId = 3743269397, -- VIP Bundle (VIP title + Sunforge chair), R$99
	RobuxIcon = "rbxasset://textures/ui/common/robux.png",
	UniverseId = 10781428212,
}
return table.freeze(MatchTools)
