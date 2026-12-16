--!strict
-- The two five-slot team displays, shared by bidding and the auction summary.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BotAvatar = require(ReplicatedStorage.Shared.BotAvatar)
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
	PlaceCompactRails: (width: number, height: number, hasRivalButton: boolean) -> (),
	PlaceRails: (width: number, height: number, narrow: boolean?) -> (),
	PlaceRows: (x: number, y: number, width: number, height: number) -> (),
	GetCardSlot: (userId: number, cardId: string) -> Frame?,
}

type Slot = { root: Frame, art: Frame?, question: TextLabel, name: TextLabel, cardId: string? }
type Team = {
	root: Frame,
	avatar: ImageLabel,
	name: TextLabel,
	cash: TextLabel,
	label: TextLabel,
	slots: { Slot },
	right: boolean,
	userId: number?,
}
local PurchaseView = { RowsHeight = 228 }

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
	local who = label(team, "PlayerName", WHITE, 17)
	local cash = label(team, "Budget", YELLOW, 26)
	local caption = label(team, "TeamCount", tint, 16)

	local slots: { Slot } = {}
	for i = 1, Config.CardsPerPlayer do
		local tile = Theme.MakeFrame(team, "Slot" .. i, C.navySoft, 10)
		tile.BackgroundTransparency = 0.1
		local border = Theme.AddStroke(tile, 2, tint)
		border.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		local question = label(tile, "EmptySlot", tint, 32)
		question.Text = "?"
		question.Size = UDim2.fromScale(1, 1)
		local fighterName = label(team, "FighterName" .. i, WHITE, 15)
		fighterName.TextTruncate = Enum.TextTruncate.AtEnd
		slots[i] = { root = tile, art = nil, question = question, name = fighterName, cardId = nil }
	end
	return {
		root = team,
		avatar = avatar,
		name = who,
		cash = cash,
		label = caption,
		slots = slots,
		right = right,
	}
end

local function renderTeam(team: Team, state: PlayerCards?, owner: string, leaderId: number?)
	local cards = if state then (state.cards or {}) else {}
	team.userId = if state then state.userId else nil
	local leader = state ~= nil and state.userId == leaderId
	team.name.Text = owner
	team.cash.Text = if state then Theme.FormatMoney(state.budget) else ""
	team.cash.TextColor3 = if leader then C.green else YELLOW
	team.label.Text =
		string.format("%s %d/%d", if team.right then "THEIR TEAM" else "YOUR TEAM", #cards, Config.CardsPerPlayer)
	BotAvatar.SetHeadshot(team.avatar, team.userId, "focused")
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
				local face = CardView.CreatePortrait(card, if team.right then RED else BLUE)
				face.Size = UDim2.fromScale(1, 1)
				face.Parent = slot.root
				slot.art = face
			end
			slot.question.Visible = card == nil
			slot.name.Text = if card then card.name else ""
		end
	end
end

local function placeSlot(slot: Slot, x: number, y: number, edge: number, nameWidth: number, nameHeight: number)
	rect(slot.root, x, y, edge, edge)
	rect(slot.name, x + (edge - nameWidth) / 2, y + edge + CardView.SlotEffectPadding(edge) + 1, nameWidth, nameHeight)
end

local function showHeader(team: Team, visible: boolean)
	team.name.Visible = visible
	team.cash.Visible = visible
end

-- Compact budgets are drawn by AuctionView. Center each roster below its budget.
local function compactRail(team: Team, width: number, height: number)
	local w = 96
	local top = 51
	rect(team.root, if team.right then width - w - 8 else 8, top, w, height - top)
	team.avatar.Visible = false
	showHeader(team, false)
	team.label.TextXAlignment = Enum.TextXAlignment.Center
	rect(team.label, 0, 0, w, 14)
	local pitch = (height - top - 20) / #team.slots
	local nameHeight = math.clamp(math.floor(pitch * 0.26), 9, 14)
	local edge = math.clamp(math.floor((pitch - nameHeight - 4) / CardView.SlotEffectReach), 1, 44)
	local padding = CardView.SlotEffectPadding(edge)
	for i, slot in team.slots do
		placeSlot(slot, (w - edge) / 2, 16 + (i - 1) * pitch + padding, edge, w - 8, nameHeight)
	end
end

local function rail(team: Team, viewportWidth: number, height: number, narrow: boolean?)
	local w, y = if narrow then 92 else 193, 59
	local align = if team.right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	rect(team.root, if team.right then viewportWidth - w - 12 else 12, y, w, height - y)
	rect(team.avatar, if team.right then w - 55 else 0, 0, 53, 53)
	showHeader(team, true)
	team.avatar.Visible = not narrow
	team.name.TextXAlignment = align
	team.cash.TextXAlignment = align
	team.label.TextXAlignment = align
	local labelX = if team.right or narrow then 0 else 61
	local labelWidth = if narrow then w else w - 61
	rect(team.name, labelX, 2, labelWidth, if narrow then 14 else 22)
	rect(team.cash, labelX, if narrow then 17 else 24, labelWidth, if narrow then 16 else 29)
	rect(team.label, 0, if narrow then 35 else 63, w, if narrow then 14 else 20)
	local firstSlot = if narrow then 51 else 89
	local nameHeight = if narrow then 13 else 17
	local pitch = math.max(nameHeight + 8, math.floor((height - y - firstSlot - 4) / #team.slots))
	local slotSize =
		math.clamp(math.floor((pitch - nameHeight - 5) / CardView.SlotEffectReach), 1, if narrow then 48 else 72)
	local padding = CardView.SlotEffectPadding(slotSize)
	pitch = math.min(pitch, slotSize + 2 * padding + nameHeight + 6)
	local nameWidth = if narrow then 88 else math.min(w, math.max(98, slotSize + 18))
	local x = (nameWidth - slotSize) / 2
	for i, slot in team.slots do
		placeSlot(
			slot,
			if team.right then w - slotSize - x else x,
			firstSlot + (i - 1) * pitch + padding,
			slotSize,
			nameWidth,
			nameHeight
		)
	end
end

local function row(team: Team, x: number, y: number, width: number, height: number)
	showHeader(team, true)
	rect(team.root, x, y, width, height)
	team.avatar.Visible = false
	team.name.TextXAlignment = Enum.TextXAlignment.Left
	team.cash.TextXAlignment = Enum.TextXAlignment.Right
	team.label.TextXAlignment = Enum.TextXAlignment.Center
	rect(team.name, 3, 0, width * 0.42, 22)
	rect(team.label, width * 0.43, 0, width * 0.30, 22)
	rect(team.cash, width * 0.75, 0, width * 0.25 - 2, 22)
	local nameHeight = 15
	local pitch = math.floor((width - 8) / #team.slots)
	local reach = CardView.SlotEffectReach
	local slotSize = math.max(1, math.floor(math.min(64, (pitch - 5) / reach, (height - 24 - nameHeight - 5) / reach)))
	local start = (width - (#team.slots - 1) * pitch - slotSize) / 2
	for i, slot in team.slots do
		placeSlot(
			slot,
			start + (i - 1) * pitch,
			24 + CardView.SlotEffectPadding(slotSize),
			slotSize,
			pitch - 4,
			nameHeight
		)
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
		PlaceCompactRails = function(width: number, height: number, hasRivalButton: boolean)
			compactRail(mine, width, height)
			compactRail(rival, width, height - (if hasRivalButton then 54 else 0))
		end,
		PlaceRails = function(width: number, height: number, narrow: boolean?)
			rail(mine, width, height, narrow)
			rail(rival, width, height, narrow)
		end,
		PlaceRows = function(x: number, y: number, width: number, height: number)
			local half = (height - 4) / 2
			row(mine, x, y, width, half)
			row(rival, x, y + half + 4, width, half)
		end,
		GetCardSlot = function(userId: number, cardId: string): Frame?
			for _, team in { mine, rival } do
				if team.userId == userId then
					for _, slot in team.slots do
						if slot.cardId == cardId then
							return slot.root
						end
					end
				end
			end
			return nil
		end,
	}
end

return PurchaseView
