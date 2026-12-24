--!strict
-- What a tap on a layer's button does, from the player's own mine and from anywhere else.

local LayerRule = require("../../../src/client/ui/LayerRule")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- What each of the six buttons does, in order.
local function taps(where: LayerRule.Where): { string }
	local list: { string } = {}
	for number = 1, 6 do
		list[number] = LayerRule.tap(number, where)
	end
	return list
end

describe("a tap on a layer's button", function()
	it("goes to any other open layer from home, and does nothing on the one they are on", function()
		expect(taps({ current = 2, deepest = 4, away = false })).toEqual({
			"go",
			"here",
			"go",
			"go",
			"locked",
			"locked",
		})
	end)

	it("goes to layer 1 from the Top Level, where they are said to be on it", function()
		expect(taps({ current = 1, deepest = 2, away = true })).toEqual({
			"go",
			"go",
			"locked",
			"locked",
			"locked",
			"locked",
		})
	end)

	it("goes to their own layer from a neighbour's plot or a ledge as deep as it", function()
		for current = 1, 6 do
			for number, does in taps({ current = current, deepest = 3, away = true }) do
				expect(does).toBe(if number <= 3 then "go" else "locked")
			end
		end
	end)

	it("breaks through to the layer that is ready, and opens the Recore for one that waits for it", function()
		for _, away in { false, true } do
			expect(LayerRule.tap(3, { current = 2, deepest = 2, away = away, ready = 3 })).toBe("breakThrough")
			expect(LayerRule.tap(5, { current = 4, deepest = 4, away = away, recore = 5 })).toBe("recore")
			expect(LayerRule.tap(6, { current = 4, deepest = 4, away = away, recore = 5 })).toBe("locked")
		end
	end)
end)
