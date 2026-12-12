--!strict
-- Where the notices go: the toasts, and under them the chip that asks to look at a rare find. They share one lane down
-- the middle of the screen that never runs into an open screen's panel, the bars at the bottom, or the card that shows
-- something new. With a panel open the lane goes above it or below it, wherever there's more room; when there isn't
-- room for all of it, all of it gets smaller. When a panel leaves no room for it even at its smallest, it waits until the
-- panel closes. Pure, so that it can be tested. In design pixels.
--   local lane = NoticeLane.place({ height = 428, topRowBottom = 60, usualTop = 122, ... })
--   lane.top, lane.chipTop, lane.scale, lane.hidden

local NoticeLane = {}

-- Never smaller than this, so it can still be read.
NoticeLane.SMALLEST = 0.55

export type Input = {
	-- How tall the screen is, how far down the chips across the top and the guide's banner reach, and where the toasts
	-- go when nothing is in the way.
	height: number,
	topRowBottom: number,
	guideBottom: number?,
	usualTop: number,
	-- Kept clear around the lane.
	gap: number,
	-- How far down the lane may reach: the top of the card for something new, or of the bars at the bottom.
	floor: number,
	-- The open screen's panel, from its top to its bottom, if there is one.
	panel: { top: number, bottom: number }?,
	-- The toasts showing, how tall each is, and the room between them.
	rows: number,
	rowHeight: number,
	rowGap: number,
	-- How tall the chip is, if it's showing.
	chip: number?,
}

export type Lane = {
	-- Where the toasts start, where the chip starts, and how big both are drawn.
	top: number,
	chipTop: number,
	scale: number,
	-- Whether it waits for the panel to close, because there's no room beside it.
	hidden: boolean,
}

-- How tall the lane is at full size.
local function needs(input: Input): number
	local rows = input.rows
	local tall = rows * input.rowHeight + math.max(rows - 1, 0) * input.rowGap
	if input.chip then
		tall += input.chip + (if rows > 0 then input.gap else 0)
	end
	return tall
end

local function fit(room: number, tall: number): number
	if tall <= 0 then
		return 1
	end
	return math.clamp(room / tall, NoticeLane.SMALLEST, 1)
end

function NoticeLane.place(input: Input): Lane
	local tall = needs(input)
	local highest = math.max(input.topRowBottom, input.guideBottom or 0) + input.gap
	local top, scale
	local hidden = false
	local panel = input.panel
	if panel then
		local aboveTop = highest
		local aboveRoom = panel.top - input.gap - aboveTop
		local belowTop = panel.bottom + input.gap
		local belowRoom = math.min(input.floor, input.height) - input.gap - belowTop
		-- Above, if it all fits there; otherwise wherever it gets biggest.
		hidden = tall > 0 and math.max(aboveRoom, belowRoom) < tall * NoticeLane.SMALLEST
		if aboveRoom >= tall or aboveRoom >= belowRoom then
			top, scale = aboveTop, fit(aboveRoom, tall)
		else
			top, scale = belowTop, fit(belowRoom, tall)
		end
	else
		top = math.max(input.usualTop, highest)
		local room = input.floor - input.gap - top
		scale = fit(room, tall)
		if scale < 1 and input.usualTop > highest then
			-- Up as high as it may go before it shrinks.
			top = highest
			scale = fit(input.floor - input.gap - top, tall)
		end
	end
	local rows = input.rows
	local chipTop = top
	if rows > 0 then
		chipTop += (rows * input.rowHeight + (rows - 1) * input.rowGap + input.gap) * scale
	end
	return { top = top, chipTop = chipTop, scale = scale, hidden = hidden }
end

return NoticeLane
