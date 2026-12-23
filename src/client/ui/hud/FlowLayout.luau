--!strict
-- How a line of what goes in and comes out is laid out on the card that says what something is (see InspectCard): any
-- words, the inputs one under another, an arrow, and the outputs one under another, each a picture with its number.
-- Pictures that say no number, such as what a machine can make, stay side by side: they are narrow, and one under
-- another they would make the card so tall that on a phone it reached the build bar. Pure, so that it can be tested. In design pixels.
--   local fit = FlowLayout.fit({ before = 0, inputs = { 60, 60 }, outputs = { 60 }, arrow = 11 }, 280)
--   fit.height, fit.scale

local FlowLayout = {}

-- The pictures.
FlowLayout.ICON = 26
-- Between a picture and its number.
FlowLayout.NUMBER_GAP = 3
-- Between a picture and the one under it. Side by side they are GAP apart.
FlowLayout.ROW_GAP = 2
-- Between the words, the inputs, the arrow and the outputs.
FlowLayout.GAP = 8
-- The most pictures a side shows.
FlowLayout.MOST = 3
-- The least height of a line, for one picture a side: a little room over and under it.
FlowLayout.LEAST = FlowLayout.ICON + 4
-- Text is drawn at a whole number of pixels high, so small text can come out this much wider than it measures.
FlowLayout.TEXT_SLACK = 1.06

-- How wide each text on the line is: the words before it and the arrow, and every number, 0 for a picture without one.
export type Widths = { before: number, inputs: { number }, outputs: { number }, arrow: number }

export type Fit = {
	-- How wide the line is at full size, at the most.
	width: number,
	-- How much smaller it is drawn so that it fits: 1 when it fits as it is.
	scale: number,
	-- How tall it is, before that scale.
	height: number,
}

-- Whether a side's pictures go one under another: when each has a number. Takes the numbers' widths.
function FlowLayout.stacks(numbers: { number }): boolean
	for _, number in numbers do
		if number <= 0 then
			return false
		end
	end
	return true
end

-- How tall a side is.
function FlowLayout.sideHeight(numbers: { number }): number
	local shown = math.min(#numbers, FlowLayout.MOST)
	if not FlowLayout.stacks(numbers) then
		shown = math.min(shown, 1)
	end
	return shown * FlowLayout.ICON + math.max(shown - 1, 0) * FlowLayout.ROW_GAP
end

-- As tall as the taller side.
local function height(widths: Widths): number
	return math.max(FlowLayout.LEAST, FlowLayout.sideHeight(widths.inputs), FlowLayout.sideHeight(widths.outputs))
end

-- As wide as its widest picture and number, or as all of them side by side.
local function sideWidth(numbers: { number }): number
	local shown = math.min(#numbers, FlowLayout.MOST)
	local widest, total = 0, FlowLayout.GAP * math.max(shown - 1, 0)
	for slot = 1, shown do
		local number = numbers[slot]
		local one = FlowLayout.ICON + (if number > 0 then FlowLayout.NUMBER_GAP + number * FlowLayout.TEXT_SLACK else 0)
		widest = math.max(widest, one)
		total += one
	end
	return if FlowLayout.stacks(numbers) then widest else total
end

-- The line's size, and the scale that keeps it within `room`.
function FlowLayout.fit(widths: Widths, room: number): Fit
	local parts: { number } = {}
	if widths.before > 0 then
		table.insert(parts, widths.before * FlowLayout.TEXT_SLACK)
	end
	if #widths.inputs > 0 then
		table.insert(parts, sideWidth(widths.inputs))
	end
	if #widths.inputs > 0 and #widths.outputs > 0 then
		table.insert(parts, widths.arrow * FlowLayout.TEXT_SLACK)
	end
	if #widths.outputs > 0 then
		table.insert(parts, sideWidth(widths.outputs))
	end
	local width = FlowLayout.GAP * math.max(#parts - 1, 0)
	for _, part in parts do
		width += part
	end
	return {
		width = width,
		scale = math.min(1, room / math.max(width, 1)),
		height = height(widths),
	}
end

return FlowLayout
