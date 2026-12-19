--!strict
-- The lane the notices share, worked out by NoticeLane from what is on the screen now: down the right edge, under the
-- Core Quest and Rush cards and beside the layer buttons. From the top it holds what was just earned, the chip that
-- asks to look at a rare find, the chip for a stuck line, and one toast. Read by each of them. Where the lane has no
-- room, such as on a phone in build mode, or while a screen is open, only the toast shows: along the top, in the middle,
-- under Roblox's bar.

local HudLayout = require("../HudLayout")
local Measure = require("../Measure")
local NoticeLane = require("../NoticeLane")
local Placed = require("./Placed")
local Store = require("../../state/Store")
local Stuck = require(script.Parent.Parent.Parent.play.Stuck)
local Viewport = require("../Viewport")

local Lane = {}

export type Look = {
	-- How wide the lane is, and the gap between its rows.
	width: number,
	gap: number,
	-- A toast: how tall one line of it is, how tall two are, and the size of its words.
	toast: number,
	toastTall: number,
	toastText: number,
	-- The chip that asks to look at a rare find: how tall it is in the lane, of the 60 it is drawn at.
	look: number,
	stuck: number,
	-- What was just earned: its title, each line under it, and its padding.
	summaryTitle: number,
	summaryLine: number,
	summaryPad: number,
}

Lane.REGULAR = {
	width = 330,
	gap = 6,
	toast = 40,
	toastTall = 58,
	toastText = 18,
	look = 44,
	stuck = 38,
	summaryTitle = 26,
	summaryLine = 28,
	summaryPad = 9,
} :: Look
Lane.COMPACT = {
	width = 220,
	gap = 4,
	toast = 28,
	toastTall = 42,
	toastText = 13,
	look = 32,
	stuck = 28,
	summaryTitle = 18,
	summaryLine = 20,
	summaryPad = 6,
} :: Look

-- How much bigger a rare find's toast is, by its variant: a little, so that a better find looks it without taking over.
Lane.VARIANT_SCALE = { shiny = 1, golden = 1.12, prismatic = 1.2, voidheart = 1.26 } :: { [string]: number }

-- The cards for something new, at the bottom in the middle: how wide and tall they are drawn, and how far up they sit.
local MOMENT = { width = 520, height = 142, compactScale = 0.62, lift = 70 }
local DISCOVERY = { width = 380, height = 120, compactScale = 0.7, lift = 24 }

export type Now = {
	-- Whether the toast is along the top in the middle, instead of in the lane.
	over: boolean,
	-- The lane's right edge, or the middle of the screen when the toast is along the top.
	right: number,
	-- Where each thing starts, if it is showing.
	summary: number?,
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

-- How far up from the bottom of the screen a card for something new sits. Neither shows while building: what they say
-- goes in a toast then.
function Lane.cardLift(kind: "moment" | "discovery"): number
	return if kind == "moment" then MOMENT.lift else DISCOVERY.lift
end

-- The card for something new, if one is up. In design pixels.
local function cardOf(size: Vector2, compact: boolean): { left: number, right: number, top: number, bottom: number }?
	local kind: ("moment" | "discovery")? = if Store.moment()
		then "moment"
		elseif Store.discovery() then "discovery"
		else nil
	if kind == nil or Store.buildActive() then
		return nil
	end
	local card = if kind == "moment" then MOMENT else DISCOVERY
	local scale = if compact then card.compactScale else 1
	local bottom = size.Y - Lane.cardLift(kind)
	return {
		left = size.X / 2 - card.width * scale / 2,
		right = size.X / 2 + card.width * scale / 2,
		top = bottom - card.height * scale,
		bottom = bottom,
	}
end

Lane.newCard = cardOf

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

function Lane.summaryHeight(look: Look, summary: Store.Summary): number
	return look.summaryPad * 2 + look.summaryTitle + #summary.parts * look.summaryLine
end

function Lane.stuckShown(): boolean
	return Stuck.chipShown({
		stuck = Store.stuck() ~= nil,
		joined = Store.lineJoined(),
		building = Store.buildActive(),
		busy = Store.look() ~= nil or Store.cinematic() ~= nil or Store.reveal() ~= nil or Store.screen() ~= nil,
	})
end

-- Read inside a Vide effect or property, so that it is worked out again when what it reads changes.
function Lane.current(): Now
	local size = Viewport.size()
	local compact = Viewport.compact()
	local look = layout()
	local hud = HudLayout.of(compact)
	local toast = Lane.toast()
	local toastTall = if toast then Lane.toastHeight(look, toast) else look.toast
	-- A rare find's reveal has the screen: the notices wait for it to be over.
	local waiting = Store.reveal() ~= nil or Store.cinematic() ~= nil

	local function along(top: number, below: number): Now
		local lane = NoticeLane.overScreen(top, toastTall, below)
		return {
			over = true,
			right = size.X / 2,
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
	local rows: { number } = {}
	local names: { string } = {}
	local function add(name: string, height: number)
		table.insert(names, name)
		table.insert(rows, height)
	end
	local summary = Store.summary()
	if summary then
		add("summary", Lane.summaryHeight(look, summary))
	end
	if Store.look() then
		add("look", look.look)
	end
	if Lane.stuckShown() then
		add("stuck", look.stuck)
	end
	if toast then
		add("toast", toastTall)
	end
	local card = cardOf(size, compact)
	if card and card.right <= placed.lane.right - look.width then
		-- Beside the lane, not under it.
		card = nil
	end
	local lane = NoticeLane.place({
		top = placed.lane.top,
		bottom = placed.lane.bottom,
		gap = look.gap,
		rows = rows,
		card = if card then { top = card.top, bottom = card.bottom } else nil,
	})
	if lane.hidden and #rows > 0 then
		-- No room at the side: the toast goes along the top, under Roblox's bar, and the rest wait.
		local now = along(math.max(Viewport.strip().height, hud.top) + 2, size.Y)
		now.hidden = now.hidden or toast == nil
		return now
	end
	local now: Now = { over = false, right = placed.lane.right, scale = lane.scale, hidden = waiting }
	for index, name in names do
		(now :: any)[name] = lane.tops[index]
	end
	return now
end

return Lane
