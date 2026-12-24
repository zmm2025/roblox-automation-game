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
	-- The size of every word on a choice: at the least 11 points on the smallest phone, where 13 is drawn at 0.9.
	word: number,
}

PickerLayout.REGULAR = { button = 58, gap = 8, title = 22, pad = 12, most = 9, sorter = 9, word = 18 } :: Look
-- Buttons big enough for a thumb, a gap apart: 44 points on the smallest phone, counting the gap (see TouchRule).
PickerLayout.COMPACT = { button = 44, gap = 5, title = 15, pad = 5, most = 8, sorter = 7, word = 13 } :: Look
-- The room round the choices for their outlines, and how thick the scroll bar is under a Sorter's, which don't all fit.
PickerLayout.BLEED = ScrollFit.BLEED
PickerLayout.BAR = 4
-- How far the scroll bar, which is as wide as the choices with that room, is kept from the panel's sides and from its
-- bottom: together enough that its ends stay inside the panel's rounded corners.
local BESIDE_BAR = 4
local UNDER_BAR = 9
-- From the bottom of the title to the choices.
PickerLayout.TITLE_GAP = 12
-- As shares of a plain choice: an item's picture, the room at each side of what is on a choice, and that between the
-- picture and the name.
PickerLayout.PICTURE = 0.7
local SIDE = 0.12
PickerLayout.BETWEEN = 0.08
-- A tube's colour: its dot, and the dark disc under it that shows as a ring round it, both inside the button's face. The
-- dot's art fills nine tenths of its box, so the ring is 2.5 pixels thick on a phone and 3 on a bigger screen.
PickerLayout.DOT = 0.78
PickerLayout.RING = 0.82

function PickerLayout.of(compact: boolean): Look
	return if compact then PickerLayout.COMPACT else PickerLayout.REGULAR
end

-- How far in the choices are from the panel's padding, which on a phone is too thin to keep the scroll bar clear of the
-- panel's corners by itself.
function PickerLayout.edge(compact: boolean): number
	return math.max(4, PickerLayout.BLEED + BESIDE_BAR - PickerLayout.of(compact).pad)
end

-- How wide a choice with a word on it is, for a word that wide: as wide as it needs, so that every word in the row is the
-- same size, and never narrower than a plain one.
function PickerLayout.choice(look: Look, word: number, hasPicture: boolean): number
	local picture = if hasPicture then look.button * (PickerLayout.PICTURE + PickerLayout.BETWEEN) else 0
	return math.max(look.button, math.ceil(word + picture + 2 * SIDE * look.button))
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
