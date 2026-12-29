--!strict
-- The only place that calls AnalyticsService (see "Analytics" in game.md for every
-- funnel, event, field and itemSku). Not a Service: modules require it directly.
--
-- Roblox records these only from the published game's server; Studio playtests send
-- nothing. Every call is wrapped in pcall, and bad arguments are dropped quietly, so
-- analytics can never break gameplay. Callers log after the change is real (cash
-- added, save confirmed), never when a button is pressed.
local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")

local Analytics = {}

local FIELD1 = Enum.AnalyticsCustomFieldKeys.CustomField01.Name
local FIELD2 = Enum.AnalyticsCustomFieldKeys.CustomField02.Name
local FIELD3 = Enum.AnalyticsCustomFieldKeys.CustomField03.Name

-- Onboarding funnel (the tutorial). Step numbers and names must never change.
local ONBOARDING_STEPS = {
	"Joined",
	"Seated",
	"First Bid",
	"Auction Done",
	"First Placement",
	"Showdown",
	"Tutorial Complete",
	"Back In Lobby",
}
-- Match funnel steps, in order.
local MATCH_STEPS = {
	"Match Started",
	"Auction Started",
	"Build Started",
	"Showdown Started",
	"Result Seen",
	"Rematch Pressed",
}
local TRANSACTION_TYPES: { [string]: string } = {
	IAP = Enum.AnalyticsEconomyTransactionType.IAP.Name,
	TimedReward = Enum.AnalyticsEconomyTransactionType.TimedReward.Name,
	Onboarding = Enum.AnalyticsEconomyTransactionType.Onboarding.Name,
	Shop = Enum.AnalyticsEconomyTransactionType.Shop.Name,
	Gameplay = Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
}
local CURRENCY = "Cash"

export type TransactionType = "IAP" | "TimedReward" | "Onboarding" | "Shop" | "Gameplay"
export type MatchFields = { mode: string, botLevel: number?, universe: string? }

local function valid(player: Player?): boolean
	return typeof(player) == "Instance" and (player :: Instance):IsA("Player") and player.Parent == Players
end

local function count(value: number?): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

local function call(fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn("[Analytics]", err)
	end
end

local function fields(one: string?, two: string?, three: string?): { [string]: string }
	local result = {}
	if one then
		result[FIELD1] = one
	end
	if two then
		result[FIELD2] = two
	end
	if three then
		result[FIELD3] = three
	end
	return result
end

-- "Duel", "Practice" (Play With AI) or "Party" as dashboard labels; nil for anything else.
function Analytics.ModeLabel(mode: string): string?
	return if mode == "Duel"
		then "Mode - Duel"
		elseif mode == "Practice" then "Mode - AI"
		elseif mode == "Party" then "Mode - Party"
		else nil
end

local function botLabel(level: number?): string
	return if type(level) == "number" then "BotLevel - " .. math.floor(level) else "BotLevel - none"
end

-- Onboarding --------------------------------------------------------------------------------

function Analytics.Onboarding(player: Player, step: number)
	local name = ONBOARDING_STEPS[step]
	if not valid(player) or not name then
		return
	end
	call(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

function Analytics.TutorialSkipped(player: Player, step: number)
	if not valid(player) or not count(step) then
		return
	end
	call(function()
		AnalyticsService:LogCustomEvent(player, "TutorialSkipped", step)
	end)
end

-- Cash economy (one currency) ---------------------------------------------------------------

local function economy(
	player: Player,
	flow: Enum.AnalyticsEconomyFlowType,
	amount: number,
	balance: number,
	kind: TransactionType,
	sku: string
)
	local transaction = TRANSACTION_TYPES[kind]
	if not valid(player) or not transaction or not count(amount) or amount <= 0 or not count(balance) then
		return
	end
	if type(sku) ~= "string" or sku == "" then
		return
	end
	call(function()
		AnalyticsService:LogEconomyEvent(player, flow, CURRENCY, amount, balance, transaction, sku)
	end)
end

-- Cash gained. `balance` is the player's cash after the change.
function Analytics.CashSource(player: Player, amount: number, balance: number, kind: TransactionType, sku: string)
	economy(player, Enum.AnalyticsEconomyFlowType.Source, amount, balance, kind, sku)
end

-- Cash spent. `balance` is the player's cash after the change.
function Analytics.CashSink(player: Player, amount: number, balance: number, kind: TransactionType, sku: string)
	economy(player, Enum.AnalyticsEconomyFlowType.Sink, amount, balance, kind, sku)
end

-- A daily or playtime prize that is a chair instead of cash.
function Analytics.ChairUnlocked(player: Player, source: "Daily" | "Playtime")
	if not valid(player) or (source ~= "Daily" and source ~= "Playtime") then
		return
	end
	call(function()
		AnalyticsService:LogCustomEvent(player, "ChairUnlocked", 1, fields("Source - " .. source))
	end)
end

-- Matches -----------------------------------------------------------------------------------

-- One step of the "Match" funnel. `sessionId` is new for every player and every match.
function Analytics.MatchStep(player: Player, sessionId: string, step: number, info: MatchFields)
	local name = MATCH_STEPS[step]
	local mode = Analytics.ModeLabel(info.mode)
	if not valid(player) or not name or not mode or type(sessionId) ~= "string" or sessionId == "" then
		return
	end
	local universe = "Universe - " .. (info.universe or "pending")
	call(function()
		AnalyticsService:LogFunnelStepEvent(
			player,
			"Match",
			sessionId,
			step,
			name,
			fields(mode, botLabel(info.botLevel), universe)
		)
	end)
end

-- The player's build average at the result (0 for a forfeit win).
function Analytics.MatchResult(
	player: Player,
	average: number,
	info: MatchFields,
	outcome: "Win" | "Loss" | "Tie" | "ForfeitWin"
)
	local mode = Analytics.ModeLabel(info.mode)
	if not valid(player) or not mode or not count(average) then
		return
	end
	call(function()
		AnalyticsService:LogCustomEvent(
			player,
			"MatchResult",
			average,
			fields(mode, "Outcome - " .. outcome, botLabel(info.botLevel))
		)
	end)
end

function Analytics.BotLevelUp(player: Player, level: number)
	if not valid(player) or not count(level) or level < 1 then
		return
	end
	call(function()
		AnalyticsService:LogCustomEvent(player, "BotLevelUp", level, fields("Level - " .. math.floor(level)))
	end)
end

-- Completed matches this visit, logged as the player leaves.
function Analytics.SessionMatches(player: Player, matches: number, lastMode: string)
	local mode = Analytics.ModeLabel(lastMode)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or not mode or not count(matches) or matches < 1 then
		return -- called from PlayerRemoving, so the player may already be leaving
	end
	call(function()
		AnalyticsService:LogCustomEvent(player, "SessionMatches", matches, fields(mode))
	end)
end

-- Battle Tower ------------------------------------------------------------------------------

local function band(floor: number): string
	return if floor <= 10
		then "Band - 1-10"
		elseif floor <= 25 then "Band - 11-25"
		elseif floor <= 50 then "Band - 26-50"
		elseif floor <= 75 then "Band - 51-75"
		else "Band - 76-100"
end

function Analytics.TowerFloor(player: Player, floor: number, outcome: "Clear" | "Loss" | "Skip")
	if not valid(player) or not count(floor) or floor < 1 then
		return
	end
	call(function()
		AnalyticsService:LogCustomEvent(player, "TowerFloor", floor, fields("Outcome - " .. outcome, band(floor)))
	end)
end

function Analytics.ComeBackCard(player: Player, streak: number, result: "Shown" | "Claimed" | "RemindPressed")
	if valid(player) and count(streak) then
		call(function()
			AnalyticsService:LogCustomEvent(player, "ComeBackCard", streak, fields("Result - " .. result))
		end)
	end
end

function Analytics.ReminderScheduled(player: Player)
	if valid(player) then
		call(function()
			AnalyticsService:LogCustomEvent(player, "ReminderScheduled", 1)
		end)
	end
end

function Analytics.ReminderJoin(player: Player, streak: number)
	if valid(player) and count(streak) then
		call(function()
			AnalyticsService:LogCustomEvent(player, "ReminderJoin", streak)
		end)
	end
end

return Analytics
