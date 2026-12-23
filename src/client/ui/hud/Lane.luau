--!strict
-- The column the notices share, worked out by NoticeLane from what is on the screen now: at the bottom in the middle,
-- stacked upwards from just above the build bar, or the bottom edge. From the bottom it holds a tip, the card for a
-- find, a reward or something new (one at a time), the chip that asks to look at a rare find, the chip for a stuck line,
-- and one toast, which waits while a card is up. Read by each of them. The top right is the quest cards' alone. While a
-- screen is open only the toast shows: along the top, in the middle, under Roblox's bar.

local HudLayout = require("../HudLayout")
local Measure = require("../Measure")
local NoticeLane = require("../NoticeLane")
local Placed = require("./Placed")
local Store = require("../../state/Store")
local Stuck = require(script.Parent.Parent.Parent.play.Stuck)
local Viewport = require("../Viewport")

local Lane = {}

export type Look = {
	-- How wide a toast may be, and the gap between rows.
	width: number,
	gap: number,
	-- A toast: how tall one line of it is, how tall two are, and the size of its words.
	toast: number,
	toastTall: number,
	toastText: number,
	-- The chip that asks to look at a rare find: how tall it is in the column, of the 60 it is drawn at.
	look: number,
	stuck: number,
	-- A tip.
	tip: number,
	tipText: number,
	-- The card for a find or a reward, and how big it is drawn.
	card: number,
	cardWidth: number,
	-- How far up from the bottom edge the column stands, outside build mode.
	lift: number,
	-- The highest the column may reach, as a share of the screen's height.
	reach: number,
}

Lane.REGULAR = {
	width = 520,
	gap = 8,
	toast = 40,
	toastTall = 58,
	toastText = 18,
	look = 44,
	stuck = 38,
	tip = 36,
	tipText = 18,
	card = 96,
	cardWidth = 420,
	lift = 18,
	reach = 0.42,
} :: Look
Lane.COMPACT = {
	width = 340,
	gap = 4,
	toast = 28,
	toastTall = 42,
	toastText = 13,
	look = 32,
	stuck = 28,
	tip = 26,
	tipText = 13,
	card = 68,
	cardWidth = 294,
	lift = 6,
	reach = 0.3,
} :: Look

-- How much bigger a rare find's toast is, by its variant: a little, so that a better find looks it without taking over.
Lane.VARIANT_SCALE = { shiny = 1, golden = 1.12, prismatic = 1.2, voidheart = 1.26 } :: { [string]: number }

-- How far a find's card glows out past its edge, on every side: its glow is 7 wider than the card each way, with a
-- 10 thick stroke outside that (see hud/Notices). Kept clear of the rest of the column.
Lane.CARD_GLOW = 17

-- The cards for something new, at the bottom in the middle: how wide and tall they are drawn, and how big on a phone.
local MOMENT = { width = 520, height = 142, compactScale = 0.62 }
Lane.MOMENT_HEIGHT = MOMENT.height
local DISCOVERY = { width = 380, height = 96, compactScale = 0.7 }

export type Now = {
	-- Whether the toast is along the top in the middle, instead of in the column.
	over: boolean,
	-- The middle of the column, across.
	centre: number,
	-- Where each thing's top edge is, if it is showing.
	tip: number?,
	card: number?,
	look: number?,
	stuck: number?,
	toast: number?,
	scale: number,
	-- Whether the notices wait, because there's no room for them.
	hidden: boolean,
}

local function layout(): Look
	return if Viewport.compact() then Lane.COMPACT else Lane.REGULAR
end
Lane.layout = layout

-- The card in the column's card place, if one is: a card for something new, or a find's or a reward's. Neither card
-- for something new shows while building: what they say goes in a toast then.
function Lane.cardKind(): ("moment" | "discovery" | "summary")?
	if Store.cinematic() ~= nil then
		return nil
	end
	if not Store.buildActive() then
		if Store.moment() then
			return "moment"
		elseif Store.discovery() then
			return "discovery"
		end
	end
	if Store.summary() and not Store.summaryCovered() then
		return "summary"
	end
	return nil
end

-- How big a card is drawn, before the column makes everything smaller to fit.
function Lane.cardScale(kind: "moment" | "discovery" | "summary"): number
	if not Viewport.compact() then
		return 1
	end
	return if kind == "moment" then MOMENT.compactScale elseif kind == "discovery" then DISCOVERY.compactScale else 1
end

local function cardHeight(kind: string, look: Look): number
	if kind == "moment" then
		return MOMENT.height * Lane.cardScale(kind)
	elseif kind == "discovery" then
		return DISCOVERY.height * Lane.cardScale(kind)
	end
	return look.card
end

-- The toast showing, if one is.
function Lane.toast(): Store.Toast?
	for _, toast in Store.toasts() do
		return toast
	end
	return nil
end

-- How wide a toast's words may be before they wrap.
function Lane.toastTextWidth(look: Look, toast: Store.Toast): number
	local scale = Lane.VARIANT_SCALE[toast.variant or ""] or 1
	local taken = look.toast * (if toast.icon then 1.35 else 0.6)
	if toast.count > 1 then
		taken += look.toastText * 2
	end
	return look.width / scale - taken
end

-- How tall a toast is drawn: one line or two.
function Lane.toastHeight(look: Look, toast: Store.Toast): number
	local scale = Lane.VARIANT_SCALE[toast.variant or ""] or 1
	local wraps = Measure.text(toast.text, look.toastText) > Lane.toastTextWidth(look, toast)
	return (if wraps then look.toastTall else look.toast) * scale
end

function Lane.stuckShown(): boolean
	return Stuck.chipShown({
		stuck = Store.stuck() ~= nil,
		joined = Store.lineJoined(),
		building = Store.buildActive(),
		busy = Store.look() ~= nil or Store.cinematic() ~= nil or Store.reveal() ~= nil or Store.screen() ~= nil,
	})
end

-- Whether a tip shows: not over an open screen or a cinematic.
function Lane.tipShown(): boolean
	return Store.tip() ~= nil and Store.screen() == nil and Store.cinematic() == nil
end

-- How much of the screen's height the bars that close in for a rare find's reveal take, at the top and at the bottom.
Lane.REVEAL_BARS = 0.11

-- Where the column stands, and how high it may reach, on a screen this size. Pure, for the tests.
function Lane.bounds(
	placed: HudLayout.Placed,
	size: Vector2,
	look: Look,
	building: boolean,
	compact: boolean
): (number, number, number)
	return NoticeLane.bounds({
		width = size.X,
		height = size.Y,
		lift = look.lift,
		reach = look.reach,
		gap = look.gap,
		bar = if building then placed.bar else nil,
		banner = placed.banner,
		centreShift = HudLayout.of(compact).centreShift,
		columnWidth = look.width,
		above = { placed.order, placed.guide, placed.rush, placed.cash, placed.bag, placed.rail, placed.tools } :: any,
	})
end

-- The part of the screen the notices' column takes now, if anything is in it: for what must keep clear of it, such as
-- the card that says what something is. As wide as the widest thing in it can be.
function Lane.newCard(size: Vector2, compact: boolean): HudLayout.Rect?
	local now = Lane.current()
	if now.over or now.hidden then
		return nil
	end
	local top: number? = nil
	for _, one in { now.tip, now.card, now.look, now.stuck, now.toast } :: { number? } do
		if one and (top == nil or one < top) then
			top = one
		end
	end
	if top == nil then
		return nil
	end
	local look = if compact then Lane.COMPACT else Lane.REGULAR
	local placed = Placed.now()
	local _, bottom, centre = Lane.bounds(placed, size, look, Store.buildActive(), compact)
	local width = math.max(look.width, MOMENT.width * Lane.cardScale("moment")) * now.scale
	return { left = centre - width / 2, right = centre + width / 2, top = top :: number, bottom = bottom }
end

-- Read inside a Vide effect or property, so that it is worked out again when what it reads changes.
function Lane.current(): Now
	local size = Viewport.size()
	local compact = Viewport.compact()
	local look = layout()
	local hud = HudLayout.of(compact)
	local toast = Lane.toast()
	local toastTall = if toast then Lane.toastHeight(look, toast) else look.toast
	-- The big reveal of a Prismatic or Voidheart has the screen: the rest of the notices wait for it to be over. The
	-- card naming the find shows with it.
	local waiting = Store.reveal() ~= nil or Store.cinematic() ~= nil

	local function along(top: number, below: number): Now
		local lane = NoticeLane.overScreen(top, toastTall, below)
		return {
			over = true,
			centre = size.X / 2,
			toast = lane.tops[1],
			scale = lane.scale,
			hidden = lane.hidden or waiting or Store.banner() ~= nil,
		}
	end
	if Store.screen() ~= nil then
		-- Over the dimmed HUD, above the screen's window.
		local panel = Viewport.panel()
		return along(hud.top, if panel then panel.top - 2 else size.Y)
	end

	local placed = Placed.now()
	local building = Store.buildActive()
	local rows: { number } = {}
	local pads: { number } = {}
	local names: { string } = {}
	local function add(name: string, height: number, pad: number?)
		table.insert(names, name)
		table.insert(rows, height)
		table.insert(pads, pad or 0)
	end
	if Lane.tipShown() and not waiting then
		add("tip", look.tip)
	end
	local kind = Lane.cardKind()
	if kind then
		add("card", cardHeight(kind, look), if kind == "summary" then Lane.CARD_GLOW else 0)
	end
	if Store.look() and not waiting then
		add("look", look.look)
	end
	if Lane.stuckShown() then
		add("stuck", look.stuck)
	end
	-- One thing at a time in the card's place: while a card is up, the toast waits, its time standing still (see
	-- Store.holdToasts).
	if toast and not waiting and kind == nil then
		add("toast", toastTall)
	end
	local top, bottom, centre = Lane.bounds(placed, size, look, building, compact)
	if Store.reveal() then
		-- Clear of the bar that closes in at the bottom of the screen for a rare find, so its card shows whole.
		bottom = math.min(bottom, size.Y * (1 - Lane.REVEAL_BARS) - look.gap)
	end
	local lane = NoticeLane.place({ top = top, bottom = bottom, gap = look.gap, rows = rows, pads = pads })
	if lane.hidden and toast and not waiting and kind == nil then
		-- No room at the bottom: the toast goes along the top, under Roblox's bar, and the rest wait.
		return along(math.max(Viewport.strip().height, hud.top) + 2, size.Y)
	end
	local now: Now = { over = false, centre = centre, scale = lane.scale, hidden = lane.hidden }
	for index, name in names do
		(now :: any)[name] = lane.tops[index]
	end
	return now
end

return Lane
