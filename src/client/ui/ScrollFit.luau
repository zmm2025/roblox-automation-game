--!strict
-- Where a scrolling list is clipped, and how far in from that its rows start: always far enough that nothing a row
-- draws outside itself, such as its outline, is cut off at a side, or at either end when it is scrolled there. Rows stay
-- where they were asked to be and the clip goes out to make the room, except where going out would show: past the
-- rounded corners of a box with a fill of its own, or past the list's end. There the rows go in instead. Pure, so that
-- it can be tested. In design pixels. ScrollBox uses it.
--   local fit = ScrollFit.place({ radius = 18, pad = { right = 4 } })
--   fit.clip.left, fit.pad.left

local SelectionOutline = require("./SelectionOutline")

export type Sides = { left: number, top: number, right: number, bottom: number }
-- Some of the sides.
export type SomeSides = { left: number?, top: number?, right: number?, bottom: number? }

export type Input = {
	-- The box's corner radius, 0 for a square one.
	radius: number,
	-- How far in from the box's inset the rows are to start, on each side.
	pad: SomeSides?,
	-- How far outside itself a row may draw, on each side: BLEED when left out.
	bleed: SomeSides?,
	-- Whether the box draws a fill of its own.
	filled: boolean?,
	-- Whether it scrolls sideways, with its scroll bar along the bottom, rather than down with it on the right.
	sideways: boolean?,
}

export type Fit = {
	-- How far in from the box's edges what scrolls is clipped. Below 0 is outside the box.
	clip: Sides,
	-- The padding between the clip and the rows.
	pad: Sides,
}

local ScrollFit = {}

-- The furthest a row draws outside itself: the outline round a button a gamepad has selected. A button's own outline, the thickest there is, comes to no more even while the button swells under the
-- pointer, up to about 130 wide. A list with wider buttons at its sides gives a `bleed` of its own.
ScrollFit.BLEED = SelectionOutline.REACH

-- How far in from the box's edges its contents go, so that the corners of the clip lie inside a rounded corner of
-- `radius`: a corner at (inset, inset) from the edges is inside the rounding when 2 * (radius - inset)^2 <= radius^2,
-- which holds from 0.3 * radius. Never less than `least`. A square box needs none.
function ScrollFit.inset(radius: number, least: number?): number
	return if radius <= 0 then 0 else math.max(math.ceil(radius * 0.3), least or 4)
end

function ScrollFit.place(input: Input): Fit
	local inset = ScrollFit.inset(input.radius)
	local asked: SomeSides = input.pad or {}
	local bleed: SomeSides = input.bleed or {}
	-- One side: how far in the clip is, and the rows from it. `most` is how far out the clip may go.
	local function side(wanted: number?, reach: number?, most: number): (number, number)
		local pad = wanted or 0
		local room = math.max(pad, reach or ScrollFit.BLEED)
		local out = math.min(room - pad, most)
		return inset - out, room
	end
	local free = if input.filled then 0 else math.huge
	-- In a box with a fill, the side without a bar can go as far as the box's edge: only what a row draws outside itself
	-- is there, clear of the corners.
	local beside = if input.filled then inset else math.huge
	local sideways = input.sideways == true
	local left, padLeft = side(asked.left, bleed.left, if sideways then free else beside)
	local top, padTop = side(asked.top, bleed.top, if sideways then beside else free)
	-- The end of the list keeps its clip: its room is past the last row.
	local right, padRight = side(asked.right, bleed.right, if sideways then 0 else free)
	local bottom, padBottom = side(asked.bottom, bleed.bottom, if sideways then free else 0)
	return {
		clip = { left = left, top = top, right = right, bottom = bottom },
		pad = { left = padLeft, top = padTop, right = padRight, bottom = padBottom },
	}
end

return ScrollFit
