--!strict
-- Where the notices go: a lane down the right edge of the screen, under the Core Quest and Rush cards and beside the
-- layer buttons, never in the middle. From the top it holds what was just earned, the chip that asks to look at a rare
-- find, the chip for a stuck line, and one toast. It never runs into the buttons in the corner below it, the build bar,
-- or a card for something new: when there isn't room for all of it, all of it gets smaller, and when there isn't room
-- even at its smallest it waits. While a screen is open the side belongs to that screen, so a toast goes along the
-- very top instead, over the middle of the screen's title bar, where nothing is. Pure, so that it can be tested. In
-- design pixels.
--   local lane = NoticeLane.place({ top = 250, bottom = 480, gap = 8, rows = { 40, 40 } })
--   lane.tops[1], lane.scale, lane.hidden

local NoticeLane = {}

-- Never smaller than this, so it can still be read.
NoticeLane.SMALLEST = 0.6

export type Input = {
	-- Where the lane starts, under the cards, and how far down it may reach.
	top: number,
	bottom: number,
	-- Kept clear between rows.
	gap: number,
	-- How tall each thing showing is, from the top.
	rows: { number },
	-- Something in the lane's way, such as the card for something new: the lane stops above it.
	card: { top: number, bottom: number }?,
}

export type Lane = {
	-- Where each row starts, and how big they are all drawn.
	tops: { number },
	scale: number,
	-- Whether it waits, because there's no room.
	hidden: boolean,
}

function NoticeLane.place(input: Input): Lane
	local tall = 0
	for index, row in input.rows do
		tall += row + (if index > 1 then input.gap else 0)
	end
	local bottom = input.bottom
	local card = input.card
	if card and card.top < bottom and card.bottom > input.top then
		bottom = card.top - input.gap
	end
	local room = bottom - input.top
	local scale = 1
	local hidden = false
	if tall > 0 then
		scale = math.clamp(room / tall, NoticeLane.SMALLEST, 1)
		hidden = room < tall * NoticeLane.SMALLEST
	end
	local tops: { number } = {}
	local y = input.top
	for index, row in input.rows do
		tops[index] = y
		y += (row + input.gap) * scale
	end
	return { tops = tops, scale = scale, hidden = hidden }
end

-- Where a toast goes when it can't go in the lane, such as while a screen is open: along the top, in the middle, from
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
