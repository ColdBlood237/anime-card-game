--!strict
-- The lobby's world leaderboards: which boards exist, their look, and how scores read.
-- Used by LeaderboardService (server: monuments, podiums, #1 avatars) and
-- LeaderboardController (client: the rows on each board).
local Leaderboards = {}

export type Board = {
	key: string, -- the profile field ranked (ProgressionService boardKeys)
	title: string,
	header: { Color3 }, -- header gradient, top to bottom
	neon: Color3, -- light strip along the monument's top
	icon: string, -- see LeaderboardController's ICONS
}
export type Entry = { userId: number, name: string, username: string, score: number }

-- Left to right as seen from the walkway.
Leaderboards.Boards = {
	{
		key = "cash",
		title = "TOP CASH",
		header = { Color3.fromRGB(80, 225, 110), Color3.fromRGB(22, 150, 70) },
		neon = Color3.fromRGB(255, 222, 60),
		icon = "cash",
	},
	{
		key = "wins",
		title = "TOP WINS",
		header = { Color3.fromRGB(255, 216, 70), Color3.fromRGB(232, 150, 20) },
		neon = Color3.fromRGB(90, 220, 255),
		icon = "trophy",
	},
	{
		key = "bestStreak",
		title = "TOP STREAKS",
		header = { Color3.fromRGB(255, 130, 60), Color3.fromRGB(222, 50, 50) },
		neon = Color3.fromRGB(255, 222, 60),
		icon = "flame",
	},
	{
		key = "playtime",
		title = "TOP PLAYTIME",
		header = { Color3.fromRGB(196, 96, 255), Color3.fromRGB(122, 40, 214) },
		neon = Color3.fromRGB(110, 255, 60), -- lime, as in the reference
		icon = "clock",
	},
	{
		key = "floor",
		title = "TOP TOWER",
		header = { Color3.fromRGB(84, 172, 255), Color3.fromRGB(30, 92, 230) },
		neon = Color3.fromRGB(255, 110, 200),
		icon = "crown",
	},
} :: { Board }

local function withCommas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function short(n: number): string
	if n < 10000 then
		return withCommas(n)
	end
	for _, step in { { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		local size, suffix = step[1] :: number, step[2] :: string
		if n >= size then
			local text = string.format("%.1f", n / size):gsub("%.0$", "")
			return text .. suffix
		end
	end
	return withCommas(n)
end

-- Compact, comparable score text: "$12.4K", "5d 12h", "1,204".
function Leaderboards.FormatScore(key: string, score: number): string
	score = math.max(0, math.floor(score))
	if key == "playtime" then -- seconds
		local days, hours, minutes = score // 86400, (score % 86400) // 3600, (score % 3600) // 60
		if days > 0 then
			return string.format("%dd %dh", days, hours)
		elseif hours > 0 then
			return string.format("%dh %dm", hours, minutes)
		end
		return string.format("%dm", minutes)
	elseif key == "cash" then
		return "$" .. short(score)
	end
	return short(score)
end

return Leaderboards
