--!strict
-- How big the picker of a Sorter's or a Cargo Tube's choices is, and where it goes: over the build bar, in the middle of
-- it. The picker (hud/ConfigPicker) is drawn from this, and what comes up while it is open keeps clear of it: the card
-- of the building picked (CardSpot) and the notices (hud/Lane). Pure, so that it can be tested. In design pixels.
--   local picker = PickerLayout.rect(compact, "sorter", placed.bar)

local HudLayout = require("./HudLayout")
local ScrollFit = require("./ScrollFit")

-- Whose choices it shows: "sorter" or "tube".
export type Kind = string

-- `most`: how many plain choices wide the row is.
export type Look = { button: number, gap: number, title: number, pad: number, most: number }

local PickerLayout = {}

PickerLayout.REGULAR = { button = 58, gap = 8, title = 22, pad = 12, most = 9 } :: Look
PickerLayout.COMPACT = { button = 38, gap = 5, title = 15, pad = 7, most = 8 } :: Look

-- The room round the choices for their outlines, and how thick the scroll bar is under a Sorter's, which don't all fit.
PickerLayout.BLEED = ScrollFit.BLEED
PickerLayout.BAR = 4
-- How far the scroll bar, which is as wide as the choices with that room, is kept from the panel's sides and from its
-- bottom: together enough that its ends stay inside the panel's rounded corners.
local BESIDE_BAR = 4
local UNDER_BAR = 9
-- From the bottom of the title to the choices.
PickerLayout.TITLE_GAP = 12
-- Between the picker and the build bar.
PickerLayout.OVER_BAR = 10

function PickerLayout.of(compact: boolean): Look
	return if compact then PickerLayout.COMPACT else PickerLayout.REGULAR
end

-- How far in the choices are from the panel's padding, which on a phone is too thin to keep the scroll bar clear of the
-- panel's corners by itself.
function PickerLayout.edge(compact: boolean): number
	return math.max(4, PickerLayout.BLEED + BESIDE_BAR - PickerLayout.of(compact).pad)
end

-- How big it is: taller for a Sorter's choices, with their scroll bar under them.
function PickerLayout.size(compact: boolean, kind: Kind): (number, number)
	local look = PickerLayout.of(compact)
	local row = look.most * look.button + (look.most - 1) * look.gap
	local under = if kind == "sorter" then PickerLayout.BLEED + PickerLayout.BAR + UNDER_BAR else look.pad + 2
	-- With a little to spare, so that a full row never rounds up to more than fits.
	return row + (PickerLayout.edge(compact) + look.pad) * 2 + 2,
		look.pad + look.title + PickerLayout.TITLE_GAP + look.button + under
end

-- Where it is, over the build bar.
function PickerLayout.rect(compact: boolean, kind: Kind, bar: HudLayout.Rect): HudLayout.Rect
	local width, height = PickerLayout.size(compact, kind)
	local middle, bottom = (bar.left + bar.right) / 2, bar.top - PickerLayout.OVER_BAR
	return { left = middle - width / 2, top = bottom - height, right = middle + width / 2, bottom = bottom }
end

return PickerLayout
