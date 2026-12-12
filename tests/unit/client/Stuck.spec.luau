--!strict

local Stuck = require("../../../src/client/play/Stuck")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local NO_EDIT: Stuck.Edit = { at = -math.huge, cells = {} }

describe("Stuck.pick", function()
	it("waits a few seconds before calling a line stuck", function()
		local breaks = { { floor = 1, x = 5, z = 5, since = 100 } }
		expect(Stuck.pick(breaks, 100 + Stuck.SECONDS - 0.1, NO_EDIT, false)).toBe(nil)
		expect(Stuck.pick(breaks, 100 + Stuck.SECONDS, NO_EDIT, false)).toBe(breaks[1])
	end)

	it("doesn't nag while the player is building that very line", function()
		local breaks = { { floor = 1, x = 5, z = 5, since = 0 } }
		local edit: Stuck.Edit = { at = 20, cells = { { floor = 1, x = 7, z = 5 } } }
		expect(Stuck.pick(breaks, 25, edit, true)).toBe(nil)
		-- Outside build mode, or once they've stopped for a while, it says so.
		expect(Stuck.pick(breaks, 25, edit, false)).toBe(breaks[1])
		expect(Stuck.pick(breaks, 20 + Stuck.QUIET_SECONDS, edit, true)).toBe(breaks[1])
	end)

	it("still says so about a line far from what is being built, or on another floor", function()
		local breaks = { { floor = 1, x = 5, z = 5, since = 0 } }
		local far: Stuck.Edit = { at = 20, cells = { { floor = 1, x = 20, z = 20 } } }
		local below: Stuck.Edit = { at = 20, cells = { { floor = 2, x = 5, z = 5 } } }
		expect(Stuck.pick(breaks, 25, far, true)).toBe(breaks[1])
		expect(Stuck.pick(breaks, 25, below, true)).toBe(breaks[1])
	end)

	it("picks the break that has lasted longest", function()
		local breaks = { { floor = 1, x = 5, z = 5, since = 50 }, { floor = 1, x = 9, z = 2, since = 10 } }
		expect(Stuck.pick(breaks, 100, NO_EDIT, false)).toBe(breaks[2])
	end)
end)

describe("Stuck.track", function()
	it("remembers when each break was first seen, and forgets one that's mended", function()
		local seen = {}
		local first = Stuck.track(seen, { { floor = 1, x = 2, z = 3 } }, 10)
		expect(first[1].since).toBe(10)
		local second = Stuck.track(seen, { { floor = 1, x = 2, z = 3 }, { floor = 1, x = 2, z = 3 } }, 15)
		expect(#second).toBe(1)
		expect(second[1].since).toBe(10)
		Stuck.track(seen, {}, 16)
		expect(Stuck.track(seen, { { floor = 1, x = 2, z = 3 } }, 20)[1].since).toBe(20)
	end)
end)
