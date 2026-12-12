--!strict

local MomentQueue = require("../../../src/client/state/MomentQueue")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local MANY = "{count} new unlocks"

local function unlock(id: number, icon: string, note: string?): MomentQueue.Moment
	return { id = id, title = "New Unlock!", name = icon, icons = { icon }, note = note, kind = "unlock" }
end

describe("MomentQueue.collapse", function()
	it("folds several waiting unlock cards into one that says how many", function()
		local queue = { unlock(1, "forge"), unlock(2, "splitter"), unlock(3, "lift") }
		local folded = MomentQueue.collapse(queue, false, MANY)
		expect(#folded).toBe(1)
		expect(folded[1].name).toBe("3 new unlocks")
		expect(folded[1].icons).toEqual({ "forge", "splitter", "lift" })
	end)

	it("leaves the card that is showing alone", function()
		local queue = { unlock(1, "forge"), unlock(2, "splitter"), unlock(3, "lift") }
		local folded = MomentQueue.collapse(queue, true, MANY)
		expect(#folded).toBe(2)
		expect(folded[1].name).toBe("forge")
		expect(folded[2].name).toBe("2 new unlocks")
	end)

	it("leaves a single waiting card, and other kinds of card, as they are", function()
		local geode: MomentQueue.Moment = { id = 9, title = "Giant Geode", name = "cracked", icons = {}, note = nil }
		local queue = { geode, unlock(2, "forge") }
		expect(MomentQueue.collapse(queue, false, MANY)).toBe(queue)
		local mixed = MomentQueue.collapse({ unlock(1, "a"), geode, unlock(3, "b") }, false, MANY)
		expect(#mixed).toBe(2)
		expect(mixed[1].name).toBe("2 new unlocks")
		expect(mixed[2]).toBe(geode)
	end)

	it("keeps a note they share, and drops a pile of different ones", function()
		local same = MomentQueue.collapse({ unlock(1, "a", "+3 Sparks"), unlock(2, "b", "+3 Sparks") }, false, MANY)
		expect(same[1].note).toBe("+3 Sparks")
		local different =
			MomentQueue.collapse({ unlock(1, "a", "+3 Sparks"), unlock(2, "b", "+5 Sparks") }, false, MANY)
		expect(different[1].note).toBe(nil)
	end)
end)
