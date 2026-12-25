--!strict

local Bottleneck = require("../../../src/client/guide/Bottleneck")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function seen(changes: { [string]: any }): Bottleneck.Seen
	local made: any =
		{ jammedTicks = Bottleneck.JAMMED_TICKS, busy = 0.95, reason = nil, mixes = false, canSplit = true, count = 1 }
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

	it("only suggests a second one to a player who has one", function()
		expect(Bottleneck.advice(seen({ count = 2 }))).toBe(nil)
		expect(Bottleneck.advice(seen({ count = 12 }))).toBe(nil)
		-- Which side to feed a machine on has nothing to do with how many there are.
		expect(Bottleneck.advice(seen({ count = 2, mixes = true, busy = 0.1, reason = "needsItem" }))).toBe(
			"bottleneck_sides"
		)
	end)

	it("suggests a side for each input to a machine short of one while its belt is full of another", function()
		expect(Bottleneck.advice(seen({ mixes = true, busy = 0.1, reason = "needsItem" }))).toBe("bottleneck_sides")
		expect(Bottleneck.advice(seen({ mixes = false, busy = 0.1, reason = "needsItem" }))).toBe(nil)
	end)
end)

describe("Bottleneck.looker", function()
	it("searches once a second while nothing changes", function()
		local look = Bottleneck.looker()
		local searches = 0
		local function find()
			searches += 1
			return "bottleneck_more", searches
		end
		for step = 0, 99 do
			look(step / 10, "same", find)
		end
		expect(searches).toBe(10)
	end)

	it("searches at once when what it looks at changes", function()
		local look = Bottleneck.looker()
		local found: string? = "bottleneck_more"
		local function find()
			return found, nil
		end
		expect((look(0, "before", find))).toBe("bottleneck_more")
		found = nil
		expect((look(0.1, "before", find))).toBe("bottleneck_more")
		expect((look(0.2, "after", find))).toBe(nil)
	end)
end)
