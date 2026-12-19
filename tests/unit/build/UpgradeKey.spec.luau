--!strict

local UpgradeKey = require("../../../src/client/build/UpgradeKey")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function rest(changes: { [string]: any }): UpgradeKey.Rest
	local made: any =
		{ upgraded = 2, spot = "1 16 18", pointed = 2, pointedSpot = "1 16 18", redrawing = false, awayFor = 0 }
	for key, value in changes do
		made[key] = value
	end
	return made
end

describe("UpgradeKey.rest", function()
	it("keeps the next price away while the pointer stays on the building just upgraded", function()
		expect(UpgradeKey.rest(rest({}))).toBe("keep")
	end)

	it("keeps it away while the building is drawn again and the pointer goes through to what's behind", function()
		expect(UpgradeKey.rest(rest({ pointed = 5, pointedSpot = "1 16 16", redrawing = true }))).toBe("keep")
	end)

	it("waits a moment when the pointer is on nothing, then shows it again", function()
		local function onNothing(awayFor: number): UpgradeKey.Rest
			return { upgraded = 2, spot = "1 16 18", redrawing = false, awayFor = awayFor }
		end
		expect(UpgradeKey.rest(onNothing(0.1))).toBe("wait")
		expect(UpgradeKey.rest(onNothing(1))).toBe("drop")
	end)

	it("shows it again once the pointer is on another building", function()
		expect(UpgradeKey.rest(rest({ pointed = 5, pointedSpot = "1 16 16" }))).toBe("drop")
	end)
end)
