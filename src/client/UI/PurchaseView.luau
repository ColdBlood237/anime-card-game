--!strict
-- The two five-slot team displays, shared by bidding and the auction summary.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local CardView = require(script.Parent.CardView)
local Style = require(script.Parent.Style)
local Theme = require(script.Parent.Theme)

local C = Style.Colors
local WHITE = C.white
local YELLOW = C.yellow
local BLUE = C.blueLight -- you
local RED = C.red -- opponent
local rect = Theme.SetRect

export type PlayerCards = {
	userId: number,
	name: string,
	budget: number,
	cards: { CardView.CardInfo }?,
}
export type View = {
	root: Frame,
	SetPlayers: (mine: PlayerCards?, rival: PlayerCards?, leaderId: number?) -> (),
	PlaceRails: (width: number, height: number) -> (),
	PlaceRows: (x: number, y: number, width: number) -> (),
}

type Slot = { root: Frame, art: Frame?, question: TextLabel, name: TextLabel, cardId: string? }
type Team = {
	root: Frame,
	avatar: ImageLabel,
	bot: TextLabel,
	name: TextLabel,
	cash: TextLabel,
	label: TextLabel,
	slots: { Slot },
	right: boolean,
}
local PurchaseView = { RowsHeight = 190 }

local function label(parent: Instance, name: string, tint: Color3, size: number): TextLabel
	return Style.Text(parent, name, size, tint, if size >= 22 then Style.TitleFont else Style.LabelFont)
end

local function makeTeam(parent: Frame, name: string, tint: Color3, right: boolean): Team
	local team = Theme.MakeFrame(parent, name, nil, 0)
	local avatar = Instance.new("ImageLabel")
	avatar.Name = "PlayerAvatar"
	avatar.BackgroundColor3 = C.navySoft
	avatar.ScaleType = Enum.ScaleType.Crop
	Theme.AddCorner(avatar, 99)
	Theme.AddStroke(avatar, 3, tint)
	avatar.Parent = team
	local bot = label(avatar, "Bot", WHITE, 22)
	bot.Size = UDim2.fromScale(1, 1)
	bot.Text = "BOT"
	bot.Visible = false
	local who = label(team, "PlayerName", WHITE, 17)
	local cash = label(team, "Budget", YELLOW, 26)
	local caption = label(team, "TeamCount", tint, 16)

	local slots: { Slot } = {}
	for i = 1, Config.CardsPerPlayer do
		local tile = Theme.MakeFrame(team, "Slot" .. i, C.navySoft, 10)
		tile.BackgroundTransparency = 0.1
		tile.ClipsDescendants = true
		Theme.AddStroke(tile, 3, tint)
		local question = label(tile, "EmptySlot", tint, 32)
		question.Text = "?"
		question.Size = UDim2.fromScale(1, 1)
		local title = label(tile, "CharacterName", WHITE, 12)
		title.BackgroundColor3 = C.navy
		title.BackgroundTransparency = 0.18
		title.Position = UDim2.fromScale(0, 0.76)
		title.Size = UDim2.fromScale(1, 0.24)
		title.TextWrapped = true
		title.Visible = false
		slots[i] = { root = tile, art = nil, question = question, name = title, cardId = nil }
	end
	return {
		root = team,
		avatar = avatar,
		bot = bot,
		name = who,
		cash = cash,
		label = caption,
		slots = slots,
		right = right,
	}
end

local function renderTeam(team: Team, state: PlayerCards?, owner: string, leaderId: number?)
	local cards = if state then (state.cards or {}) else {}
	local leader = state ~= nil and state.userId == leaderId
	team.name.Text = owner
	team.cash.Text = if state then Theme.FormatMoney(state.budget) else ""
	team.cash.TextColor3 = if leader then C.green else YELLOW
	team.label.Text =
		string.format("%s %d/%d", if team.right then "THEIR TEAM" else "YOUR TEAM", #cards, Config.CardsPerPlayer)
	team.avatar.Image = if state and state.userId > 0
		then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", state.userId)
		else ""
	team.bot.Visible = state ~= nil and state.userId < 0
	for i, slot in team.slots do
		local card = cards[i]
		local id = if card then card.id else nil
		if id ~= slot.cardId then
			if slot.art then
				slot.art:Destroy()
			end
			slot.art = nil
			slot.cardId = id
			if card then
				local face = CardView.CreatePortrait(card)
				face.Size = UDim2.fromScale(1, 1)
				face.Parent = slot.root
				slot.art = face
				slot.name.Text = card.name
				slot.name.ZIndex = 2
			end
			slot.name.Visible = card ~= nil
			slot.question.Visible = card == nil
		end
	end
end

local function rail(team: Team, viewportWidth: number, height: number)
	local w, y = 193, 59
	local align = if team.right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	rect(team.root, if team.right then viewportWidth - w - 12 else 12, y, w, height - y)
	rect(team.avatar, if team.right then w - 55 else 0, 0, 53, 53)
	team.avatar.Visible = true
	team.name.TextXAlignment = align
	team.cash.TextXAlignment = align
	team.label.TextXAlignment = align
	local labelX = if team.right then 0 else 61
	rect(team.name, labelX, 2, w - 61, 22)
	rect(team.cash, labelX, 24, w - 61, 29)
	rect(team.label, 0, 63, w, 20)
	local slotSize = math.min(72, math.floor((height - y - 141 - 5 * (#team.slots - 1)) / #team.slots))
	for i, slot in team.slots do
		rect(slot.root, if team.right then w - slotSize else 0, 89 + (i - 1) * (slotSize + 5), slotSize, slotSize)
	end
end

local function row(team: Team, x: number, y: number, width: number)
	rect(team.root, x, y, width, 90)
	team.avatar.Visible = false
	team.name.TextXAlignment = Enum.TextXAlignment.Left
	team.cash.TextXAlignment = Enum.TextXAlignment.Right
	team.label.TextXAlignment = Enum.TextXAlignment.Center
	rect(team.name, 3, 0, width * 0.42, 22)
	rect(team.label, width * 0.43, 0, width * 0.30, 22)
	rect(team.cash, width * 0.75, 0, width * 0.25 - 2, 22)
	local slotSize = math.min(64, math.floor((width - 4 * (#team.slots - 1)) / #team.slots))
	local start = math.floor((width - #team.slots * slotSize - (#team.slots - 1) * 4) / 2)
	for i, slot in team.slots do
		rect(slot.root, start + (i - 1) * (slotSize + 4), 25, slotSize, slotSize)
	end
end

function PurchaseView.new(parent: Instance): View
	local root = Theme.MakeFrame(parent, "PurchasedCards", nil, 0)
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 3
	local mine = makeTeam(root, "YourTeam", BLUE, false)
	local rival = makeTeam(root, "OpponentTeam", RED, true)
	return {
		root = root,
		SetPlayers = function(me: PlayerCards?, opponent: PlayerCards?, leaderId: number?)
			renderTeam(mine, me, if me then me.name else "You", leaderId)
			renderTeam(rival, opponent, if opponent then opponent.name else "Opponent", leaderId)
		end,
		PlaceRails = function(width: number, height: number)
			rail(mine, width, height)
			rail(rival, width, height)
		end,
		PlaceRows = function(x: number, y: number, width: number)
			row(mine, x, y, width)
			row(rival, x, y + 94, width)
		end,
	}
end

return PurchaseView
