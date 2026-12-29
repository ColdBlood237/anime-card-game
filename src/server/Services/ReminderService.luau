--!strict
-- One worker per profile serializes opt-in checks, creation and early claims.
local Http = game:GetService("HttpService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Catalog = require(Shared.LobbyCatalog)
local Analytics = require(script.Parent.Parent.Analytics)

export type State = { reminderDay: number, reminderId: string, reminderAt: number, lastDaily: number }
type Job = { check: boolean, claim: boolean, running: boolean, reconciled: boolean }
local jobs: { [Player]: Job } = setmetatable({}, { __mode = "k" }) :: any
local Reminder = {}
local key: Secret? = nil
local category = "DailyReminder"
local universe = "universes/" .. game.GameId

function Reminder.Init()
	if not game:GetService("RunService"):IsStudio() and Config.ReminderMessageId ~= "" then
		local ok, secret = pcall(Http.GetSecret, Http, "NOTIFICATIONS_API_KEY")
		if ok then
			key = secret
		end
	end
	if not key then
		warn("[Reminder] Disabled in Studio or missing message ID / notification secret.")
	end
end

local function request(method: string, route: string, body: string?): (any, boolean)
	local ok, response = pcall(function()
		return Http:RequestAsync({
			Url = "https://apis.roblox.com/cloud/v2/" .. route,
			Method = method,
			Headers = { ["x-api-key"] = key, ["Content-Type"] = "application/json" },
			Body = body,
		})
	end)
	if not ok then
		return nil, false
	end
	if not response.Success then
		local status = response.StatusCode
		return nil, status == 429 or (status >= 500 and status < 600)
	end
	local decoded, result = pcall(Http.JSONDecode, Http, response.Body)
	return if decoded and type(result) == "table" then result else nil, false
end

local function fetch(method: string, route: string): any
	for attempt = 1, 3 do
		local result, retry = request(method, route)
		if not retry or attempt == 3 then
			return result
		end
		task.wait(attempt)
	end
	return nil
end

local function clearExpired(p: State)
	if p.reminderAt <= os.time() then
		p.reminderAt, p.reminderId = 0, ""
	end
end

-- A server can close after a POST but before the next autosave. Recover the ID
-- from Roblox on first use and before retrying an ambiguous create.
local function reconcile(p: State, user: string): boolean
	local filter = 'universe=="' .. universe .. '"&&user=="' .. user .. '"&&state==Scheduled'
	local route = "notifications?filter=" .. Http:UrlEncode(filter)
	local token = ""
	repeat
		local page = fetch("GET", route .. token)
		if not page then
			return false
		end
		for _, item in page.notifications or {} do
			local payload = item.payload
			if type(payload) == "string" then
				payload = Http:JSONDecode(payload)
			end
			if payload and payload.analyticsData and payload.analyticsData.category == category then
				local date = DateTime.fromIsoDate(item.scheduleTime or payload.scheduleTime or "")
				if not date or type(item.id) ~= "string" or item.id == "" then
					return false
				end
				if date.UnixTimestamp > os.time() then
					p.reminderId, p.reminderAt = item.id, date.UnixTimestamp
					p.reminderDay = Catalog.UtcDay(p.reminderAt - Config.ReminderDelaySeconds)
					return true
				end
			end
		end
		token = if page.nextPageToken and page.nextPageToken ~= ""
			then "&pageToken=" .. Http:UrlEncode(page.nextPageToken)
			else ""
	until token == ""
	return true
end

local function process(player: Player, p: State, job: Job, check: boolean)
	local user = "users/" .. player.UserId
	clearExpired(p)
	if check then
		local opt = fetch(
			"GET",
			"notification-opt-in?user=" .. Http:UrlEncode(user) .. "&universe=" .. Http:UrlEncode(universe)
		)
		if not opt or opt.isOptedIn ~= true then
			return
		end
	end
	if not job.reconciled and p.reminderId == "" then
		if not reconcile(p, user) then
			return
		end
	end
	job.reconciled = true
	clearExpired(p)
	if p.reminderId ~= "" and p.lastDaily >= Catalog.UtcDay(p.reminderAt) then
		if not fetch("POST", "notifications/" .. Http:UrlEncode(p.reminderId) .. ":cancel") then
			return
		end
		p.reminderId, p.reminderAt = "", 0
		job.check = true -- the claimed day's reminder is gone: schedule the next one
	end
	if not check or p.reminderId ~= "" or p.reminderDay >= Catalog.UtcDay() then
		return
	end
	local now = os.time()
	local due = now + Config.ReminderDelaySeconds
	local body = Http:JSONEncode({
		source = { universe = universe },
		payload = {
			type = "MOMENT",
			messageId = Config.ReminderMessageId,
			joinExperience = { launchData = "daily-reminder" },
			analyticsData = { category = category },
			scheduleTime = DateTime.fromUnixTimestamp(due):ToIsoDate(),
		},
	})
	for attempt = 1, 3 do
		if p.lastDaily >= Catalog.UtcDay(due) then
			return
		end
		job.reconciled = false
		local result, retry = request("POST", user .. "/notifications", body)
		if result and type(result.id) == "string" and result.id ~= "" then
			p.reminderDay, p.reminderId, p.reminderAt = Catalog.UtcDay(now), result.id, due
			job.reconciled = true
			Analytics.ReminderScheduled(player)
			return
		end
		if not retry or attempt == 3 then
			return
		end
		task.wait(attempt)
		if not reconcile(p, user) or p.reminderId ~= "" then
			return
		end
	end
end

local function enqueue(player: Player, profile: State, check: boolean)
	if not key then
		return
	end
	local job = jobs[player] or { check = false, claim = false, running = false, reconciled = false }
	jobs[player] = job
	if check then
		job.check = true
	else
		job.claim = true
	end
	if job.running then
		return
	end
	job.running = true
	task.defer(function()
		while job.claim or job.check do
			local schedule = not job.claim
			if schedule then
				job.check = false
			else
				job.claim = false
			end
			pcall(process, player, profile, job, schedule)
		end
		job.running = false
	end)
end

function Reminder.Check(player: Player, profile: State)
	enqueue(player, profile, true)
end

function Reminder.Claimed(player: Player, profile: State)
	enqueue(player, profile, false)
end

return Reminder
