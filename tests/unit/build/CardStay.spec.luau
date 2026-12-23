--!strict
-- When the inspect card lets go of its building: the mouse too long on the way to it, the building gone, or the player on
-- another floor. How that plays out frame by frame is in Inspect.spec.

local CardStay = require("../../../src/client/build/CardStay")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("CardStay.waits", function()
	it("waits half a second for a mouse on its way over", function()
		expect(CardStay.waits(0, true)).toBe(true)
		expect(CardStay.waits(0.45, true)).toBe(true)
		expect(CardStay.waits(0.5, true)).toBe(false)
	end)

	it("doesn't wait for one that went another way", function()
		expect(CardStay.waits(0, false)).toBe(false)
	end)
end)

describe("CardStay.isLeft", function()
	local drill = { typeId = "drill", floor = 5, x = 11, z = 14 }
	local function at(changes: { [string]: any }): any
		local other: any = table.clone(drill)
		for key, value in changes do
			other[key] = value
		end
		return other
	end

	it("keeps a building on the player's floor, upgraded or not", function()
		expect(CardStay.isLeft(drill, 2, at({ tier = 3 }), 2, 5)).toBe(false)
	end)

	it("lets go when the player is on another floor, or off the plot", function()
		expect(CardStay.isLeft(drill, 2, drill, 2, 6)).toBe(true)
		expect(CardStay.isLeft(drill, 2, drill, nil, nil)).toBe(true)
		expect(CardStay.isLeft(drill, 2, drill, 3, 5)).toBe(true)
	end)

	it("lets go when the building is gone, or its id is something else's", function()
		expect(CardStay.isLeft(drill, 2, nil, 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ typeId = "forge" }), 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ x = 3 }), 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ floor = 4 }), 2, 5)).toBe(true)
	end)
end)
