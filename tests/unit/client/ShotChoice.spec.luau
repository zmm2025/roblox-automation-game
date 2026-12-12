--!strict

local ShotChoice = require("../../../src/client/camera/ShotChoice")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("ShotChoice.pick", function()
	it("takes the first place with nothing in the way", function()
		expect(ShotChoice.pick({ 2, 0, 0, 1 })).toBe(2)
		expect(ShotChoice.pick({ 0, 3 })).toBe(1)
	end)

	it("takes the fewest in the way when every place has something, the earliest of a tie", function()
		expect(ShotChoice.pick({ 3, 1, 2, 1 })).toBe(2)
	end)

	it("has nothing to pick from no places", function()
		expect(ShotChoice.pick({})).toBe(nil)
	end)
end)
