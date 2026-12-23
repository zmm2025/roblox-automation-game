--!strict
-- What the two slim quest cards say while building, and how wide that makes them on a phone: wide enough for the whole
-- goal at a size that reads, up to a share of the screen (see HudLayout.slimWidth). Both are the same width. The width
-- doesn't follow the numbers as they change: a digit counts as the widest one, and a Rush Quest's time as its longest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require("../HudLayout")
local Measure = require("../Measure")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local SlimGoals = {}

-- How a slim card is laid out on a phone: its picture on the left, and beside it the goal over its bar, in design
-- pixels. `text` is 12.6 points on the smallest phone.
SlimGoals.COMPACT = { lip = 3, icon = 34, pad = 6, text = 14, title = 3, bar = 22, barHeight = 17, barText = 13 }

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

function SlimGoals.order(order: Store.Order?): string
	if order == nil then
		return ""
	elseif order.recore then
		return Text.fill(Strings.orders.recoreTitle, { layer = order.nextLayer or 0 })
	elseif order.ready then
		return Text.fill(Strings.orders.layerDone, { layer = Store.deepestFloor() })
	elseif order.claimable then
		return Strings.orders.met
	end
	return Wording.orderTitle(order)
end

local function rushAt(rush: Store.Rush, seconds: number): string
	return Text.fill(
		Strings.orders.rush.start,
		{ count = rush.count, item = nameOf(rush.item), time = NumberFormat.time(seconds) }
	)
end

function SlimGoals.rush(rush: Store.Rush?): string
	if rush == nil then
		return ""
	elseif rush.won then
		return Strings.orders.rush.won
	elseif rush.missed then
		return Strings.orders.rush.missed
	end
	return rushAt(rush, rush.secondsLeft)
end

-- How wide a card has to be to say something whole.
local function needed(text: string): number
	local look = SlimGoals.COMPACT
	local beside = look.pad + look.icon + look.pad
	return beside + Measure.steady(text, look.text) + look.pad + 2
end

-- How wide the slim cards have to be for what they say now. Read inside a Vide effect or property.
function SlimGoals.needed(): number
	local wide = 0
	local order, rush = Store.order(), Store.rush()
	if order then
		wide = needed(SlimGoals.order(order))
	end
	if rush then
		local text = if rush.won or rush.missed
			then SlimGoals.rush(rush)
			else rushAt(rush, math.max(rush.seconds, rush.secondsLeft))
		wide = math.max(wide, needed(text))
	end
	return math.ceil(wide / STEP) * STEP
end

-- How wide they are drawn on a phone.
function SlimGoals.width(): number
	return HudLayout.slimWidth(true, Viewport.size().X, SlimGoals.needed())
end

return SlimGoals
