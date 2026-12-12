--!strict

local RecoreShow = require("../../../src/client/juice/RecoreShow")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("RecoreShow", function()
	it("shows only the Core growing on a Recore before the finale, with no Beacon", function()
		local plan = assert(RecoreShow.plan(true, nil, nil, 0))
		expect(plan.core).toBe(true)
		expect(plan.beacon).toBe("none")
		expect(plan.tier).toBe(0)
	end)

	it("never shows a Beacon of tier 0, even when the server says so", function()
		local plan = assert(RecoreShow.plan(true, 0, 0, 0))
		expect(plan.beacon).toBe("none")
	end)

	it("grows the Beacon on a Recore after the finale", function()
		local plan = assert(RecoreShow.plan(true, 1, 2, 1))
		expect(plan.core).toBe(true)
		expect(plan.beacon).toBe("grow")
		expect(plan.from).toBe(1)
		expect(plan.tier).toBe(2)
	end)

	it("lights a Beacon at its top tier once more", function()
		local plan = assert(RecoreShow.plan(true, 7, 7, 7))
		expect(plan.beacon).toBe("flare")
	end)

	it("falls back to the player's progress when the server said nothing of the Beacon", function()
		local plan = assert(RecoreShow.plan(true, nil, nil, 3))
		expect(plan.beacon).toBe("flare")
		expect(plan.tier).toBe(3)
	end)

	it("shows nothing when neither the Core nor the Beacon changed", function()
		expect(RecoreShow.plan(false, nil, nil, 0)).toBe(nil)
		expect(RecoreShow.plan(false, nil, nil, 2)).toBe(nil)
	end)
end)
