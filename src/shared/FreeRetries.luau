--!strict
-- Free retries replace the old Tool Credits. When a paid match action (Swap, Steal,
-- Reveal All, Shuffle or a Battle Tower tool) is bought but can no longer apply, the
-- buyer keeps one free use of that same action, saved by CheckoutService. The next time
-- they use that action, the free retry is spent instead of opening the Robux prompt.
--
-- The server publishes the saved counts as a JSON attribute, "FreeRetries" on the
-- Player ({ [kind] = count }); clients only read it to label the buttons ("FREE").
local HttpService = game:GetService("HttpService")

local FreeRetries = {}

FreeRetries.Attribute = "FreeRetries"

function FreeRetries.Encode(counts: { [string]: number }): string
	local clean = {}
	for kind, count in counts do
		if type(count) == "number" and count > 0 then
			clean[kind] = math.floor(count)
		end
	end
	return HttpService:JSONEncode(clean)
end

function FreeRetries.Count(player: Player, kind: string): number
	local raw = player:GetAttribute(FreeRetries.Attribute)
	if type(raw) ~= "string" then
		return 0
	end
	local ok, counts = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(counts) ~= "table" then
		return 0
	end
	local count = (counts :: { [string]: any })[kind]
	return if type(count) == "number" then count else 0
end

function FreeRetries.Changed(player: Player): RBXScriptSignal
	return player:GetAttributeChangedSignal(FreeRetries.Attribute)
end

return FreeRetries
