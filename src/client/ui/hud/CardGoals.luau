--!strict
-- What the two quest cards say on a phone, and how wide that makes them: wide enough for the whole goal at a size that
-- reads, up to a share of the screen (see HudLayout.cardWidth). It is so for the slim cards while building and for the
-- full ones, and both cards are the same width. The width doesn't follow the numbers as they change: a digit counts as
-- the widest one, and a Rush Quest's time as its longest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require("../HudLayout")
local Measure = require("../Measure")
local QuestCard = require("../../state/QuestCard")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local CardGoals = {}

-- How a slim card is laid out on a phone: its picture on the left, and beside it the goal over its bar, in design
-- pixels. `text` is 12.6 points on the smallest phone. The Core Quest's is `lower`, as it has no time under its bar.
CardGoals.COMPACT =
	{ lip = 3, icon = 34, pad = 6, text = 14, title = 3, bar = 22, lower = 2, barHeight = 17, barText = 13 }

-- The full cards on a phone, in design pixels: the Core Quest's, whose goal is drawn no smaller than `least`, and the
-- Rush Quest's. `apart` is further from the quest's number, under the tile, to what it unlocks.
CardGoals.FULL = { pad = 6, tile = 42, title = 15, least = 13, reward = 13, apart = 6 }
CardGoals.RUSH = { pad = 5, tile = 30, title = 13 }

-- The width goes up in steps, so that a goal a pixel longer doesn't move the card.
local STEP = 8

-- What a Rush Quest asks for: an item, or any of a kind, such as any Gem.
local function nameOf(item: string): string
	local tag = (Strings.tags :: any)[item]
	if tag then
		return Text.fill(Strings.orders.rush.anyTag, { tag = tag })
	end
	local strings = (Strings.items :: any)[item]
	return if strings then strings.name else item
end

-- What the slim Core Quest card says. `phase` is what the card is at (see QuestCard), or what the order says of itself.
function CardGoals.order(order: Store.Order?, phase: QuestCard.Phase?): string
	local at = phase or QuestCard.phase(order)
	if order == nil then
		return ""
	elseif at == "done" then
		return Strings.orders.complete
	elseif at == "recore" then
		return Wording.recoreTitle(order)
	elseif at == "down" then
		return Text.fill(Strings.orders.layerDone, { layer = Store.deepestFloor() })
	elseif at == "claim" then
		return Strings.orders.met
	end
	return Wording.orderTitle(order)
end

local function rushAt(rush: Store.Rush, seconds: number): string
	return Wording.rush(rush.count, nameOf(rush.item), seconds)
end

function CardGoals.rush(rush: Store.Rush?): string
	if rush == nil then
		return ""
	elseif rush.won then
		return Strings.orders.rush.won
	elseif rush.missed then
		return Strings.orders.rush.missed
	end
	return rushAt(rush, rush.secondsLeft)
end

-- What the full Core Quest card says.
function CardGoals.title(order: Store.Order, phase: QuestCard.Phase?): string
	local at = phase or QuestCard.phase(order)
	-- At a claim it says what the player did, so one who was away knows what it was for.
	return if at == "claim" then Wording.orderDone(order) else CardGoals.order(order, at :: QuestCard.Phase)
end

local FULL, RUSH = CardGoals.FULL, CardGoals.RUSH
-- What is beside the words on the full card: its tile on the left, and for what the quest unlocks, a picture too.
local BESIDE = FULL.tile + FULL.pad * 3
local BESIDE_REWARD = BESIDE + FULL.apart + FULL.reward + 9

-- What a quest unlocks, or the Sparks it pays, on the full card: all of it where there is room for that beside its picture, and otherwise less
-- of it, rather than words too small to read.
function CardGoals.reward(order: Store.Order): string
	if order.recoreFor then
		return Wording.shards(order.shards or 0)
	elseif order.ready or order.recore then
		local words = Strings.layers[order.nextLayer or 0]
		return Text.fill(Strings.orders.breakThroughTo, { name = if words then words.name else "" })
	elseif order.rewardKey == nil then
		return if order.sparks then Wording.sparks(order.sparks) else ""
	end
	local room = HudLayout.COMPACT.order.width - BESIDE_REWARD
	local lines = Wording.unlockLines(order.rewardKeys or { order.rewardKey })
	for _, line in lines do
		if Measure.text(line, FULL.reward) <= room then
			return line
		end
	end
	return lines[#lines]
end

local function neededSlim(text: string): number
	local look = CardGoals.COMPACT
	local beside = look.pad + look.icon + look.pad
	return beside + Measure.steady(text, look.text) + look.pad + 2
end

local function neededOrder(order: Store.Order, slim: boolean): number
	-- While a claim is celebrated it stays as wide as it was, rather than going narrow for the shorter words.
	local beat = Store.questBeat()
	local at: QuestCard.Phase = QuestCard.phase(order, if beat == "goal" then "goal" else nil)
	if slim then
		return neededSlim(CardGoals.order(order, at))
	end
	return math.max(
		BESIDE + Measure.steady(CardGoals.title(order, at), FULL.least) + 2,
		BESIDE_REWARD + Measure.text(CardGoals.reward(order), FULL.reward) + 2
	)
end

local function neededRush(rush: Store.Rush, slim: boolean): number
	local text = if rush.won or rush.missed
		then CardGoals.rush(rush)
		else rushAt(rush, math.max(rush.seconds, rush.secondsLeft))
	return if slim then neededSlim(text) else RUSH.tile + RUSH.pad * 3 + Measure.steady(text, RUSH.title) + 2
end

-- How wide the cards have to be for what they say now, slim or full. Read inside a Vide effect or property.
function CardGoals.needed(slim: boolean): number
	local order, rush = Store.order(), Store.rush()
	local wide = math.max(if order then neededOrder(order, slim) else 0, if rush then neededRush(rush, slim) else 0)
	return math.ceil(wide / STEP) * STEP
end

-- How wide they are drawn on a phone.
function CardGoals.width(slim: boolean): number
	return HudLayout.cardWidth(true, Viewport.size().X, CardGoals.needed(slim))
end

return CardGoals
