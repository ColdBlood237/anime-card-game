--!strict
local BuildRules = {}

function BuildRules.OpponentIndex(ownIndex: number, count: number, round: number): number
	return (ownIndex + (round - 1) % (count - 1)) % count + 1
end

return BuildRules
