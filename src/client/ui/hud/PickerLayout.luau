--!strict
-- How big the choices over the build bar are, for a Sorter or a Cargo Tube (see ConfigPicker), in design pixels. Pure, so
-- that it can be tested with HudLayout, which says how far aside they go.

local ScrollFit = require("../ScrollFit")

local PickerLayout = {}

export type Look = {
	button: number,
	gap: number,
	title: number,
	pad: number,
	-- How many plain choices wide the row is, for a tube and for a Sorter, whose row scrolls.
	most: number,
	sorter: number,
	-- How wide an item's choice is, with its name, as a share of a plain one.
	named: number,
}

PickerLayout.REGULAR = { button = 58, gap = 8, title = 22, pad = 12, most = 9, sorter = 9, named = 2 } :: Look
-- Buttons big enough for a thumb, a gap apart: 44 points on the smallest phone, counting the gap (see TouchRule).
PickerLayout.COMPACT = { button = 44, gap = 5, title = 15, pad = 5, most = 8, sorter = 7, named = 2.5 } :: Look
-- The room round the choices for their outlines, and how thick the scroll bar is under a Sorter's, which don't all fit.
PickerLayout.BLEED = ScrollFit.BLEED
PickerLayout.BAR = 4
-- How far the scroll bar, which is as wide as the choices with that room, is kept from the panel's sides and from its
-- bottom: together enough that its ends stay inside the panel's rounded corners.
local BESIDE_BAR = 4
local UNDER_BAR = 9
-- From the bottom of the title to the choices.
PickerLayout.TITLE_GAP = 12

function PickerLayout.of(compact: boolean): Look
	return if compact then PickerLayout.COMPACT else PickerLayout.REGULAR
end

-- How far in the choices are from the panel's padding, which on a phone is too thin to keep the scroll bar clear of the
-- panel's corners by itself.
function PickerLayout.edge(compact: boolean): number
	return math.max(4, PickerLayout.BLEED + BESIDE_BAR - PickerLayout.of(compact).pad)
end

-- How wide and how tall the whole of it is: taller for a Sorter's choices, with their scroll bar under them.
function PickerLayout.size(compact: boolean, isSorter: boolean): (number, number)
	local look = PickerLayout.of(compact)
	local most = if isSorter then look.sorter else look.most
	local row = most * look.button + (most - 1) * look.gap
	local under = if isSorter then PickerLayout.BLEED + PickerLayout.BAR + UNDER_BAR else look.pad + 2
	-- With a little to spare, so that a full row never rounds up to more than fits.
	return row + (PickerLayout.edge(compact) + look.pad) * 2 + 2,
		look.pad + look.title + PickerLayout.TITLE_GAP + look.button + under
end

return PickerLayout
