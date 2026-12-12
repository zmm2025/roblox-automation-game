--!strict

local UpgradeKey = require("../../../src/client/build/UpgradeKey")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function facts(changes: { [string]: any }): UpgradeKey.Facts
	local made: any = { tool = "place", target = nil, pointed = 7, shown = nil, shownFor = 0 }
	for key, value in changes do
		made[key] = value
	end
	return made
end

describe("UpgradeKey.decide", function()
	it("only shows the price on the first press at a building, for nothing", function()
		local decision, id = UpgradeKey.decide(facts({}))
		expect(decision).toBe("show")
		expect(id).toBe(7)
		-- With a part in hand too: it puts it down rather than trying to place it.
		expect((UpgradeKey.decide(facts({ tool = "place", shown = 7, shownFor = 5 })))).toBe("show")
	end)

	it("buys once the price for that building has been on the screen", function()
		local decision, id = UpgradeKey.decide(facts({ tool = "upgrade", shown = 7, shownFor = 1 }))
		expect(decision).toBe("buy")
		expect(id).toBe(7)
	end)

	it("doesn't buy what has only just come up, or another building's price", function()
		expect((UpgradeKey.decide(facts({ tool = "upgrade", shown = 7, shownFor = 0.05 })))).toBe("show")
		expect((UpgradeKey.decide(facts({ tool = "upgrade", shown = 8, shownFor = 1 })))).toBe("show")
		-- Just after an upgrade the price is put away, so two quick presses buy one Mk, not two.
		expect((UpgradeKey.decide(facts({ tool = "upgrade", shownFor = 0 })))).toBe("show")
	end)

	it("buys the picked building, whose card shows the price", function()
		local decision, id = UpgradeKey.decide(facts({ target = 3 }))
		expect(decision).toBe("buy")
		expect(id).toBe(3)
	end)

	it("turns the tool on or off with nothing pointed at", function()
		local nothing: UpgradeKey.Facts = { tool = "upgrade", target = nil, pointed = nil, shown = nil, shownFor = 0 }
		expect((UpgradeKey.decide(nothing))).toBe("toggle")
	end)
end)

describe("UpgradeKey.canSweep", function()
	it("goes on to the next building only once its price is showing", function()
		expect(UpgradeKey.canSweep(facts({ tool = "upgrade", pointed = 4, shown = 4, shownFor = 0.2 }))).toBe(true)
		expect(UpgradeKey.canSweep(facts({ tool = "upgrade", pointed = 4, shown = 4, shownFor = 0 }))).toBe(false)
		expect(UpgradeKey.canSweep(facts({ tool = "upgrade", pointed = 4, shown = 3, shownFor = 1 }))).toBe(false)
		expect(UpgradeKey.canSweep(facts({ tool = "place", pointed = 4, shown = 4, shownFor = 1 }))).toBe(false)
	end)
end)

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
