--!strict
-- How big to draw a short name in a small box, and where to break it: only between words. Left to itself, text that is
-- scaled or wrapped breaks a word in two, so "Emberstone" came out as "Emberston" with its last letter on a line of its
-- own. Draw what this returns with TextWrapped off, so that rounding on a small screen can't break a word either.
-- Pure, so the tests run it under Lune: `measure` is Measure.text.

export type Measure = (text: string, size: number) -> number

local WordFit = {}

-- How tall a line is, as a share of the text's size.
local LINE = 1.2
local LEAST = 6
-- How much of the box's width the words may take: on a small screen text is drawn up to this much wider than measured.
local ROOM = 0.95

-- The text's lines at a size, or nil if one of its words is wider than the box.
local function lines(text: string, size: number, width: number, measure: Measure): { string }?
	local list: { string } = {}
	for word in string.gmatch(text, "%S+") do
		if measure(word, size) > width then
			return nil
		end
		local last = list[#list]
		local longer = if last then `{last} {word}` else word
		if last and measure(longer, size) <= width then
			list[#list] = longer
		else
			table.insert(list, word)
		end
	end
	return list
end

-- The biggest whole size at which the text fits a box, and the text with its line breaks. One too long for the box at
-- any size goes a word to a line.
function WordFit.fit(text: string, width: number, height: number, measure: Measure): (number, string)
	for size = math.floor(height / LINE), LEAST, -1 do
		local list = lines(text, size, width * ROOM, measure)
		if list and #list * size * LINE <= height then
			return size, table.concat(list, "\n")
		end
	end
	return LEAST, (string.gsub(text, "%s+", "\n"))
end

return WordFit
