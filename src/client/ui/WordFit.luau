--!strict
-- How big to draw a short name in a small box, breaking it only between words. TextScaled breaks a word in two when that
-- makes the letters bigger, so "Emberstone" came out as "Emberston" with its last letter on a line of its own.
-- Pure, so the tests run it under Lune: `measure` is Measure.text.

export type Measure = (text: string, size: number) -> number

local WordFit = {}

-- How tall a line is, as a share of the text's size.
local LINE = 1.2
local LEAST = 6

-- How many lines the text takes at a size, or nil if one of its words is wider than the box.
local function lines(text: string, size: number, width: number, measure: Measure): number?
	local count, line = 0, ""
	for word in string.gmatch(text, "%S+") do
		if measure(word, size) > width then
			return nil
		end
		local longer = if line == "" then word else `{line} {word}`
		if count == 0 or measure(longer, size) > width then
			count += 1
			line = word
		else
			line = longer
		end
	end
	return count
end

-- The biggest whole size at which the text fits a box, with every word whole.
function WordFit.size(text: string, width: number, height: number, measure: Measure): number
	for size = math.floor(height / LINE), LEAST + 1, -1 do
		local count = lines(text, size, width, measure)
		if count and count * size * LINE <= height then
			return size
		end
	end
	return LEAST
end

return WordFit
