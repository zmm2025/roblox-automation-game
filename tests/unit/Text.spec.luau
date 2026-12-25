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

it("says an before a name that starts with a vowel", function()
	local place = "Place a Drill on a {item} rock"
	expect(Text.fill(place, { item = "Prism Ore" })).toBe("Place a Drill on a Prism Ore rock")
	expect(Text.fill(place, { item = "Emberstone" })).toBe("Place a Drill on an Emberstone rock")
	expect(Text.fill("A {part} here", { part = "Item Lift" })).toBe("An Item Lift here")
	-- Only the word by itself, and only right before the name.
	expect(Text.fill("Extra {item}", { item = "Opal" })).toBe("Extra Opal")
	expect(Text.fill("a {variant} {item}", { variant = "Shiny", item = "Opal" })).toBe("a Shiny Opal")
	expect(Text.fill(place, {})).toBe(place)
end)
