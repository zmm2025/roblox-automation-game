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

-- Where a toast goes when it can't go in the column, such as while a screen is open: along the top, in the middle, from
-- `top` down. It stops above `below`, the top of whatever is under it, such as the screen's window: it is drawn
-- smaller to fit, and waits when it can't.
function NoticeLane.overScreen(top: number, row: number, below: number): Lane
	local room = below - top
	return {
		tops = { top },
		scale = math.clamp(room / row, NoticeLane.SMALLEST, 1),
		hidden = room < row * NoticeLane.SMALLEST,
	}
end

return NoticeLane
