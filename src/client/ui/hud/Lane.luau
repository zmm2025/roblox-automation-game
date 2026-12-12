--!strict
-- The lane the notices share, worked out by NoticeLane from what is on the screen now. Read by the toasts and the chip
-- that asks to look at a rare find. It goes below the guide's banner as well as the chips across the top.

local NoticeLane = require("../NoticeLane")
local Store = require("../../state/Store")
local Viewport = require("../Viewport")

local Lane = {}

-- How the notices are drawn on each size of screen. `centreShift` is the HUD's.
Lane.REGULAR = { rowHeight = 50, top = 148, centreShift = 0, chip = 60, chipScale = 1 }
Lane.COMPACT = { rowHeight = 32, top = 122, centreShift = -34, chip = 60, chipScale = 0.7 }

local ROW_GAP = 8
local GAP = 8
local MOST_ROWS = 2
-- The open screens' panels, as tall as Modal draws them.
local PANELS = {
	normal = { compact = 272, regular = 520 },
	wide = { compact = 290, regular = 590 },
}
local WIDE: { [string]: boolean } = { codex = true }
-- How far up from the bottom the card for something new reaches, by what's showing, and how tall it is.
local CARD_LIFT = { playing = 24, building = { compact = 150, regular = 250 } }
local MOMENT_LIFT = 70
local DISCOVERY_HEIGHT = 96
local MOMENT_HEIGHT = 118
-- Room for the stamp and ribbon that stick out of the cards.
local CARD_EXTRA = 24

local function layout()
	return if Viewport.compact() then Lane.COMPACT else Lane.REGULAR
end
Lane.layout = layout

local function count(list: { [number]: any }): number
	local total = 0
	for _ in list do
		total += 1
	end
	return total
end

-- The top of whatever is lowest in the middle of the screen: the card for something new, or else the bottom.
local function floorOf(height: number, compact: boolean): number
	local building = Store.buildActive()
	local size = if compact then "compact" else "regular"
	local lift = if building then CARD_LIFT.building[size] else CARD_LIFT.playing
	if Store.moment() then
		local scale = if compact then 0.62 else 1
		local momentLift = if building then lift else MOMENT_LIFT
		return height - momentLift - (MOMENT_HEIGHT + CARD_EXTRA) * scale
	elseif Store.discovery() then
		local scale = if compact then 0.7 else 1
		return height - lift - (DISCOVERY_HEIGHT + CARD_EXTRA) * scale
	end
	return height - lift
end

-- Read inside a Vide effect or property, so that it is worked out again when what it reads changes.
function Lane.current(): NoticeLane.Lane
	local height = Viewport.size().Y
	local compact = Viewport.compact()
	local look = layout()
	local screen = Store.screen()
	local panel = nil
	if screen then
		local sizes = if WIDE[screen] then PANELS.wide else PANELS.normal
		local tall = if compact then sizes.compact else sizes.regular
		-- Modal sits a little low on a phone.
		local middle = height / 2 + (if compact then 4 else 0)
		panel = { top = middle - tall / 2, bottom = middle + tall / 2 }
	end
	local lane = NoticeLane.place({
		height = height,
		topRowBottom = Viewport.topRowBottom(),
		guideBottom = Viewport.guideBottom(),
		usualTop = look.top,
		gap = GAP,
		floor = floorOf(height, compact),
		panel = panel,
		rows = math.min(count(Store.toasts()), MOST_ROWS),
		rowHeight = look.rowHeight,
		rowGap = ROW_GAP,
		-- A rare find's Look chip.
		chip = if Store.look() then look.chip * look.chipScale else nil,
	})
	if Store.reveal() then
		-- A rare find's reveal has the screen: the notices wait for it to be over.
		lane.hidden = true
	end
	return lane
end

return Lane
