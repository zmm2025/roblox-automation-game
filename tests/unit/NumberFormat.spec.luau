--!strict

local NumberFormat = require("../../src/shared/util/NumberFormat")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function cases(format: (number) -> string, list: { { any } })
	for _, case in list do
		expect(format(case[1])).toBe(case[2])
	end
end

describe("abbreviate", function()
	it("shows full digits below 1,000", function()
		cases(
			NumberFormat.abbreviate,
			{ { 0, "0" }, { 1, "1" }, { 42, "42" }, { 999, "999" }, { 999.99, "999" }, { 0.5, "0" } }
		)
	end)

	it("shows three significant figures above that", function()
		cases(NumberFormat.abbreviate, {
			{ 1000, "1K" },
			{ 1234, "1.23K" },
			{ 4500, "4.5K" },
			{ 10000, "10K" },
			{ 12345, "12.3K" },
			{ 100000, "100K" },
			{ 123456, "123K" },
			{ 1234567, "1.23M" },
			{ 12300000, "12.3M" },
		})
	end)

	it("rounds down", function()
		cases(NumberFormat.abbreviate, {
			{ 1239, "1.23K" },
			{ 1999, "1.99K" },
			{ 9999, "9.99K" },
			{ 99999, "99.9K" },
			{ 999999, "999K" },
			{ 999999999, "999M" },
		})
	end)

	it("doesn't lose a digit to floating point", function()
		cases(NumberFormat.abbreviate, { { 1150, "1.15K" }, { 1100, "1.1K" }, { 2010, "2.01K" }, { 16100, "16.1K" } })
		-- Every three-figure value must come back as it went in.
		for steps = 100, 999 do
			local expected = string.gsub(string.gsub(string.format("%.2f", steps / 100), "0+$", ""), "%.$", "")
			for tier, suffix in { "K", "M", "B", "T", "Qa", "Qi" } do
				expect(NumberFormat.abbreviate(steps * (1000 ^ tier / 100))).toBe(expected .. suffix)
			end
		end
	end)

	it("never shows more than there is, up to the end of the suffixes", function()
		local tiers = { K = 1, M = 2, B = 3, T = 4, Qa = 5, Qi = 6 }
		for power = 3, 20.9, 0.01 do
			local value = math.floor(10 ^ power)
			local digits, suffix = string.match(NumberFormat.abbreviate(value), "^([%d%.]+)(%a+)$")
			local shown = tonumber(digits) :: number * 1000 ^ tiers[suffix :: string]
			expect(shown <= value * (1 + 1e-15) and shown > value * 0.99).toBe(true)
		end
	end)

	it("knows every suffix", function()
		cases(NumberFormat.abbreviate, {
			{ 1e3, "1K" },
			{ 1e6, "1M" },
			{ 1e9, "1B" },
			{ 1e12, "1T" },
			{ 1e15, "1Qa" },
			{ 1e18, "1Qi" },
			{ 9.5e20, "950Qi" },
			{ 1e21, "1.00e21" },
			{ 2.5e24, "2.50e24" },
		})
	end)

	it("pads to a steady width when asked", function()
		expect(NumberFormat.abbreviate(1500, true)).toBe("1.50K")
		expect(NumberFormat.abbreviate(1000, true)).toBe("1.00K")
		expect(NumberFormat.abbreviate(12000, true)).toBe("12.0K")
		expect(NumberFormat.abbreviate(999, true)).toBe("999")
	end)

	it("rounds negatives down too, away from zero", function()
		cases(NumberFormat.abbreviate, {
			{ -0, "0" },
			{ -0.5, "-1" },
			{ -42, "-42" },
			{ -1234, "-1.24K" },
			{ -999.5, "-1K" },
			{ -999999, "-1M" },
		})
	end)

	it("survives non-finite numbers", function()
		cases(NumberFormat.abbreviate, { { 0 / 0, "0" }, { math.huge, "∞" }, { -math.huge, "-∞" } })
	end)
end)

describe("cash", function()
	it("adds the currency sign", function()
		cases(NumberFormat.cash, { { 0, "$0" }, { 999, "$999" }, { 12345678, "$12.3M" }, { -1500, "-$1.5K" } })
	end)

	it("keeps a decimal on small rates", function()
		cases(NumberFormat.cashRate, {
			{ 0, "$0" },
			{ 0.05, "$0" },
			{ 0.5, "$0.5" },
			{ 4.25, "$4.2" },
			{ 12, "$12" },
			{ 0.1 + 0.2, "$0.3" },
			{ 150.9, "$150" },
			{ 4500, "$4.5K" },
		})
	end)
end)

describe("perSecond", function()
	it("adds the unit", function()
		cases(NumberFormat.perSecond, { { 0, "0/s" }, { 4500, "4.5K/s" } })
	end)
end)

describe("commas", function()
	it("groups digits in threes", function()
		cases(NumberFormat.commas, {
			{ 0, "0" },
			{ 999, "999" },
			{ 1000, "1,000" },
			{ 123456, "123,456" },
			{ 1234567.9, "1,234,567" },
			{ -1234, "-1,234" },
			{ 0 / 0, "0" },
		})
	end)
end)

describe("time", function()
	it("shows minutes and seconds", function()
		cases(NumberFormat.time, { { 0, "0:00" }, { 5, "0:05" }, { 65.9, "1:05" }, { 3599, "59:59" } })
	end)

	it("switches to hours and minutes at an hour", function()
		cases(NumberFormat.time, { { 3600, "1:00" }, { 3661, "1:01" }, { 28800, "8:00" }, { 360000, "100:00" } })
	end)

	it("survives odd input", function()
		cases(NumberFormat.time, { { -5, "0:00" }, { 0 / 0, "0:00" }, { math.huge, "∞" } })
	end)
end)

describe("duration", function()
	it("shows the two biggest units", function()
		cases(NumberFormat.duration, {
			{ 0, "0m" },
			{ -5, "0m" },
			{ 59, "0m" },
			{ 60, "1m" },
			{ 2700, "45m" },
			{ 3600, "1h" },
			{ 12000, "3h 20m" },
			{ 86400, "1d" },
			{ 190800, "2d 5h" },
			{ 87000, "1d" },
		})
	end)
end)

describe("chance", function()
	it("tells the rarest finds apart, to two significant figures", function()
		cases(NumberFormat.chance, {
			{ 600_000, "60" },
			{ 250_000, "25" },
			{ 40_000, "4" },
			{ 9_000, "0.9" },
			{ 900, "0.09" },
			{ 100, "0.01" },
			{ 123_456, "12" },
			{ 12_345, "1.2" },
		})
	end)

	it("never says a chance is nothing", function()
		cases(NumberFormat.chance, { { 0, "0.0001" }, { 1, "0.0001" } })
	end)
end)
