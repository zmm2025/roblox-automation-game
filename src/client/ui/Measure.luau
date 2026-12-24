--!strict
-- How wide words come out, in design pixels, so that the layout can place a chip before it
-- is drawn. A number that keeps changing, such as a timer, is laid out with every digit in a cell of the same width
-- (see FixedDigits), so that it does not shift from side to side as it counts.

local TextService = game:GetService("TextService")

local HudLayout = require("./HudLayout")

local Measure = {}

-- A digit's cell, as a share of the text's size: as wide as the widest digit.
local DIGIT = 0.54
local SPACE = 0.26

local FONTS = {
	display = Enum.Font.FredokaOne,
	body = Enum.Font.BuilderSansBold,
	bodyHeavy = Enum.Font.BuilderSansExtraBold,
}

-- Most lines are measured over and over, so their widths are kept. The cash is a new line each time it goes up, so they
-- are all forgotten when there are this many, or they would add up for as long as the game is on.
local MOST_KEPT = 1000
local cache: { [string]: number } = {}
local kept = 0

-- In the display font, unless it's another of Theme's.
function Measure.text(text: string, size: number, font: ("display" | "body" | "bodyHeavy")?): number
	if text == "" then
		return 0
	end
	local rounded = math.floor(size * 2 + 0.5) / 2
	local key = `{font or "display"} {rounded} {text}`
	local known = cache[key]
	if known then
		return known
	end
	local wide = TextService:GetTextSize(text, 100, FONTS[font or "display"], Vector2.new(10000, 1000)).X
		* rounded
		/ 100
	if kept >= MOST_KEPT then
		table.clear(cache)
		kept = 0
	end
	cache[key] = wide
	kept += 1
	return wide
end

export type Part = { text: string, width: number }

-- The parts of a line whose digits each get a cell: a digit, a space, or a run of anything else.
function Measure.parts(text: string, size: number): { Part }
	local parts: { Part } = {}
	local at = 1
	while at <= #text do
		local char = string.sub(text, at, at)
		if string.match(char, "%d") then
			table.insert(parts, { text = char, width = math.ceil(size * DIGIT) })
			at += 1
		elseif char == " " then
			table.insert(parts, { text = "", width = math.ceil(size * SPACE) })
			at += 1
		else
			local stop = string.find(text, "[%d ]", at) or (#text + 1)
			local run = string.sub(text, at, stop - 1)
			table.insert(parts, { text = run, width = math.ceil(Measure.text(run, size)) + 1 })
			at = stop
		end
	end
	return parts
end

-- How wide a line with its digits in cells is.
function Measure.fixed(text: string, size: number): number
	local wide = 0
	for _, part in Measure.parts(text, size) do
		wide += part.width
	end
	return wide
end

-- How wide words are at the most while the numbers in them change: every digit counts as the widest one.
function Measure.steady(text: string, size: number): number
	local words, digits = string.gsub(text, "%d", "")
	return math.ceil(Measure.text(words, size) + digits * size * DIGIT)
end

-- How wide a Chip of some height is around things that wide: its padding, the gaps between them, and its outline.
function Measure.chip(height: number, widths: { number }): number
	return HudLayout.chipWidth(height, widths)
end

return Measure
