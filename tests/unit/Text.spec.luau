--!strict

local Text = require("../../src/shared/util/Text")
local harness = require("../harness")

local it, expect = harness.it, harness.expect

it("fills placeholders", function()
	expect(Text.fill("Sell {count}x {item}", { count = 5, item = "Geode" })).toBe("Sell 5x Geode")
end)

it("inserts values as they are", function()
	expect(Text.fill("{a}", { a = "100% {b}", b = "no" })).toBe("100% {b}")
end)

it("leaves unknown placeholders alone", function()
	expect(Text.fill("{a} {b}", { a = 1 })).toBe("1 {b}")
end)

it("picks the word for one thing or for more, by the same count", function()
	local hits = "{count} {count:hit|hits}"
	expect(Text.fill(hits, { count = 1 })).toBe("1 hit")
	expect(Text.fill(hits, { count = 0 })).toBe("0 hits")
	expect(Text.fill(hits, { count = 12 })).toBe("12 hits")
	-- A count that already has its commas in is text.
	expect(Text.fill(hits, { count = "1" })).toBe("1 hit")
	expect(Text.fill(hits, { count = "1,001" })).toBe("1,001 hits")
	expect(Text.fill(hits, {})).toBe(hits)
end)
