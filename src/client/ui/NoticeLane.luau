--!strict
-- Where the notices go: a column at the bottom of the screen, in the middle, stacked upwards from just above the build
-- bar (or the bottom edge). The top right is for the quest cards only, so nothing here ever goes there. From the bottom
-- the column holds a tip, the card for a find, a reward or something new, the chip that asks to look at a rare find, the
-- chip for a stuck line, and one toast. It never reaches above `top`: when there isn't room for all of it, all of it
-- gets smaller, and when there isn't room even at its smallest it waits. While a screen is open the screen has the
-- bottom, so a toast goes along the very top instead, over the middle of the screen's title bar, where nothing is.
-- Pure, so that it can be tested. In design pixels.
--   local lane = NoticeLane.place({ top = 300, bottom = 700, gap = 8, rows = { 34, 96 } })
--   lane.tops[1], lane.scale, lane.hidden

local NoticeLane = {}

-- Never smaller than this, so it can still be read.
NoticeLane.SMALLEST = 0.6

-- What may be drawn in the top right of the screen: the Core Quest card (full or slim), the step line under it that
-- belongs to it, and the Rush Quest card. Nothing else goes there. See HudLayout.topRight, and its test.
NoticeLane.TOP_RIGHT = { "order", "guide", "rush" }

export type Input = {
	-- How high the column may reach, and where it stands.
	top: number,
	bottom: number,
	-- Kept clear between rows.
	gap: number,
	-- How tall each thing showing is, from the bottom up.
	rows: { number },
	-- How far each thing's glow reaches out past it, above and below, if it has one: kept clear of the rest too.
	pads: { number }?,
}

export type Lane = {
	-- Where each row starts (its top edge), and how big they are all drawn.
	tops: { number },
	scale: number,
	-- Whether it waits, because there's no room.
	hidden: boolean,
}

function NoticeLane.place(input: Input): Lane
	local pads = input.pads or {}
	local tall = 0
	for index, row in input.rows do
		tall += row + 2 * (pads[index] or 0) + (if index > 1 then input.gap else 0)
	end
	local room = input.bottom - input.top
	local scale = 1
	local hidden = false
	if tall > 0 then
		scale = math.clamp(room / tall, NoticeLane.SMALLEST, 1)
		hidden = room < tall * NoticeLane.SMALLEST
	end
	local tops: { number } = {}
	local y = input.bottom
	for index, row in input.rows do
		local pad = (pads[index] or 0) * scale
		tops[index] = y - pad - row * scale
		y = tops[index] - pad - input.gap * scale
	end
	return { tops = tops, scale = scale, hidden = hidden }
end

-- Where the column stands: its foot, just above the build bar while building or `lift` above the bottom edge, the
-- highest it may reach, under the banner, no higher than `reach` of the screen's height and under anything in `above`
-- that it would run into (the quest cards, on a narrow screen), and its middle, across. `columnWidth` is how wide it
-- can be.
export type Room = {
	width: number,
	height: number,
	lift: number,
	reach: number,
	gap: number,
	bar: { top: number }?,
	banner: { bottom: number },
	centreShift: number,
	columnWidth: number,
	above: { { left: number, right: number, bottom: number } }?,
}

function NoticeLane.bounds(room: Room): (number, number, number)
	local bottom = room.height - room.lift
	local bar = room.bar
	if bar then
		bottom = bar.top - room.gap
	end
	local top = math.max(room.height * room.reach, room.banner.bottom + room.gap)
	local centre = room.width / 2 + (if bar then room.centreShift else 0)
	local above = room.above
	if above then
		for _, one in above do
			if one.left < centre + room.columnWidth / 2 and one.right > centre - room.columnWidth / 2 then
				top = math.max(top, one.bottom + room.gap)
			end
		end
	end
	return top, bottom, centre
end

-- Kept clear over and under a line in the strip over an open screen, outside both outlines.
NoticeLane.CLEAR = 2

export type Strip = {
	-- Where the line's top edge would rather be, and how tall the line is, inside its outline.
	top: number,
	row: number,
	outline: number,
	-- The top of what is under it, such as the screen's window, outline and all.
	below: number,
	-- The smallest it may be drawn: SMALLEST if not given.
	smallest: number?,
}

-- Where a toast or the guide's line goes while a screen is open: along the top, in the strip over the screen's window.
-- All of it stays in the strip, its outline too, and it never touches the window: it is drawn smaller to fit, and waits
-- when it can't.
function NoticeLane.overScreen(strip: Strip): Lane
	local smallest = math.min(strip.smallest or NoticeLane.SMALLEST, 1)
	local room = strip.below - 2 * NoticeLane.CLEAR
	local fits = room / (strip.row + 2 * strip.outline)
	local scale = math.clamp(fits, smallest, 1)
	local outline = strip.outline * scale
	-- Where it would rather be, if that keeps its outline off the top of the screen and off the window.
	local lowest = strip.below - NoticeLane.CLEAR - outline - strip.row * scale
	local top = math.min(math.max(strip.top, NoticeLane.CLEAR + outline), lowest)
	return { tops = { top }, scale = scale, hidden = fits < smallest }
end

-- Whether the guide's line gives a toast its place in the strip over an open screen: only one that shows there, or is
-- about to. One that waits because it has no room there waits until the screen closes, and the line shows meanwhile.
function NoticeLane.toastFirst(isToast: boolean, hidden: boolean): boolean
	return isToast and not hidden
end

-- The middle of a line that wide along the top of the screen: the screen's middle, or as near it as keeps the line
-- between `left` and `right`.
function NoticeLane.across(middle: number, width: number, left: number, right: number): number
	if width >= right - left then
		return (left + right) / 2
	end
	return math.clamp(middle, left + width / 2, right - width / 2)
end

return NoticeLane
