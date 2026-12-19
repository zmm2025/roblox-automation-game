--!strict

local Bottleneck = require("../../../src/client/guide/Bottleneck")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function seen(changes: { [string]: any }): Bottleneck.Seen
	local made: any =
		{ jammedTicks = Bottleneck.JAMMED_TICKS, busy = 0.95, reason = nil, mixes = false, canSplit = true }
	for key, value in changes do
		made[key] = value
	end
	return made
end

describe("Bottleneck.advice", function()
	it("suggests another machine, or a faster one, for one that is always working", function()
		expect(Bottleneck.advice(seen({}))).toBe("bottleneck_more")
	end)

	it("waits until the Drill has been jammed for a while", function()
		expect(Bottleneck.advice(seen({ jammedTicks = Bottleneck.JAMMED_TICKS - 1 }))).toBe(nil)
	end)

	it("leaves a machine that isn't working most of the time, or has stopped for another reason", function()
		expect(Bottleneck.advice(seen({ busy = Bottleneck.BUSY - 0.1 }))).toBe(nil)
		expect(Bottleneck.advice(seen({ reason = "outputBlocked" }))).toBe(nil)
		expect(Bottleneck.advice(seen({ reason = "wrongItem" }))).toBe(nil)
	end)

	it("needs a Splitter to suggest one", function()
		expect(Bottleneck.advice(seen({ canSplit = false }))).toBe(nil)
	end)

	it("suggests a side for each input to a machine short of one while its belt is full of another", function()
		expect(Bottleneck.advice(seen({ mixes = true, busy = 0.1, reason = "needsItem" }))).toBe("bottleneck_sides")
		expect(Bottleneck.advice(seen({ mixes = false, busy = 0.1, reason = "needsItem" }))).toBe(nil)
	end)
end)
