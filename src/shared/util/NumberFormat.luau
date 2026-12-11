--!strict
-- Formats numbers for players. Everything rounds down, so a price never looks affordable when it isn't.

local Strings = require("../content/Strings")
local Text = require("./Text")

local NumberFormat = {}

local SUFFIXES: { string } = Strings.numbers.suffixes
local CURRENCY = "$"

local function trimZeros(text: string): string
	return (string.gsub(string.gsub(text, "(%.%d-)0+$", "%1"), "%.$", ""))
end

-- Splits off anything that isn't an ordinary number. Returns the text to show, or nil.
local function special(value: number): string?
	if value ~= value then
		return "0"
	elseif value == math.huge then
		return "∞"
	elseif value == -math.huge then
		return "-∞"
	end
	return nil
end

-- 1234567 -> "1,234,567"
function NumberFormat.commas(value: number): string
	local text = special(value)
	if text then
		return text
	end
	local whole = math.floor(value)
	local digits = string.format("%.0f", math.abs(whole))
	local grouped = string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")
	grouped = string.gsub(string.reverse(grouped), "^,", "")
	return if whole < 0 then `-{grouped}` else grouped
end

-- Full digits below 1,000, then three significant figures and a suffix: 999, 1.23K, 12.3K, 123K, 4.5M.
-- `padded` keeps trailing zeros (1.50K), so a number that ticks upwards doesn't change width.
function NumberFormat.abbreviate(value: number, padded: boolean?): string
	local text = special(value)
	if text then
		return text
	end

	-- Rounding a negative down makes its magnitude bigger.
	local negative = value < 0
	local sign = if negative then "-" else ""
	local round: (number) -> number = if negative then math.ceil else math.floor
	local size = math.abs(value)

	if round(size) < 1000 then
		return if round(size) == 0 then "0" else `{sign}{round(size)}`
	end

	for tier, suffix in SUFFIXES do
		for decimals = 2, 0, -1 do
			local step = 1000 ^ tier / 10 ^ decimals
			-- Counting whole steps keeps this exact. Multiplying a fraction by 100 doesn't: 1.15 becomes 114.99999999999999.
			local steps = round(size / step)
			if steps < 1000 then
				local number = string.format(`%.{decimals}f`, steps / 10 ^ decimals)
				return `{sign}{if padded then number else trimZeros(number)}{suffix}`
			end
		end
	end

	local exponent = math.floor(math.log10(size) + 1e-9)
	local mantissa = round(size / 10 ^ (exponent - 2)) / 100
	return string.format("%s%.2fe%d", sign, mantissa, exponent)
end

-- An amount of money: "$12.3M".
function NumberFormat.cash(value: number, padded: boolean?): string
	local text = NumberFormat.abbreviate(value, padded)
	if string.sub(text, 1, 1) == "-" then
		return `-{CURRENCY}{string.sub(text, 2)}`
	end
	return CURRENCY .. text
end

-- An amount of money earned each second, without the "/s" (which is in content/Strings). Small rates keep one decimal,
-- so a new factory's first trickle doesn't read as zero.
function NumberFormat.cashRate(value: number): string
	if value > 0 and value < 100 then
		return CURRENCY .. trimZeros(string.format("%.1f", math.floor(value * 10 + 1e-9) / 10))
	end
	return NumberFormat.cash(value)
end

-- A rate with no unit of its own: "4.5K/s".
function NumberFormat.perSecond(value: number): string
	return `{NumberFormat.abbreviate(value)}/s`
end

-- A length of time: m:ss below an hour, then h:mm.
function NumberFormat.time(seconds: number): string
	if seconds ~= seconds or seconds <= 0 then
		return "0:00"
	elseif seconds == math.huge then
		return "∞"
	end
	local whole = math.floor(seconds)
	if whole < 3600 then
		return string.format("%d:%02d", whole // 60, whole % 60)
	end
	return string.format("%d:%02d", whole // 3600, whole % 3600 // 60)
end

-- A length of time in words, to its two biggest units: "2d 5h", "3h 20m", "45m".
function NumberFormat.duration(seconds: number): string
	local minutes = math.max(seconds, 0) // 60
	local hours = minutes // 60
	local days = hours // 24
	local words = Strings.numbers
	local big, small, left = words.minutes, words.minutes, 0
	local count = minutes
	if days > 0 then
		big, count = words.days, days
		small, left = words.hours, hours % 24
	elseif hours > 0 then
		big, count = words.hours, hours
		left = minutes % 60
	end
	local text = Text.fill(big, { count = count })
	return if left > 0 then `{text} {Text.fill(small, { count = left })}` else text
end

return table.freeze(NumberFormat)
