--!strict
export type Bot = { UserId: number, DisplayName: string, Name: string }
export type Contestant = Player | Bot

local Contestant = {}

function Contestant.AsPlayer(contestant: Contestant): Player?
	return if typeof(contestant) == "Instance" then contestant :: Player else nil
end

return Contestant
