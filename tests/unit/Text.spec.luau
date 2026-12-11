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
