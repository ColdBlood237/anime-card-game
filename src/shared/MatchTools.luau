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
