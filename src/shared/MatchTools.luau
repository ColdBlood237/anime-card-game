--!strict
local MatchTools = {
	-- Set to the repeatable Tool Credit developer product for this experience.
	ProductId = 3741173360,
	TowerSkipProductId = 3741184329,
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
