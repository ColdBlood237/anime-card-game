--!strict
local MatchTools = {
	-- Set to the repeatable Tool Credit developer product for this experience.
	ProductId = 3741173360,
	TowerSkipProductId = 3741184329,
	-- Rewards popup developer products (0 = not created yet; see Config.RewardProductsEnabled).
	SkipDayProductId = 0, -- unlock the next daily reward now
	ClaimAllProductId = 0, -- claim every remaining day of this daily week
	SkipPlaytimeProductId = 0, -- unlock every playtime tier for today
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
	UniverseId = 10781428212,
	Paid = table.freeze({
		Swipe = true,
		Trade = true,
		Scan = true,
		Hint = true,
		Cycle = true,
		Exchange = true,
		Reverse = true,
	} :: { [string]: boolean }),
}
return table.freeze(MatchTools)
