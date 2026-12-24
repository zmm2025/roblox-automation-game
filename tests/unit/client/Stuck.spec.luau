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

	it("leaves the break that the guide's line is about to it, and still says another", function()
		local near: Stuck.Break = { floor = 1, x = 5, z = 5, since = 0 }
		local other: Stuck.Break = { floor = 1, x = 20, z = 5, since = 10 }
		local told = { floor = 1, x = 7, z = 5 }
		expect(Stuck.pick({ near }, 100, NO_EDIT, false, told)).toBe(nil)
		expect(Stuck.pick({ near, other }, 100, NO_EDIT, false, told)).toBe(other)
		expect(Stuck.pick({ near }, 100, NO_EDIT, false, { floor = 2, x = 7, z = 5 })).toBe(near)
		expect(Stuck.pick({ near, other }, 100, NO_EDIT, false, nil)).toBe(near)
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

describe("Stuck.chipShown", function()
	local function chip(changes: { [string]: boolean }): Stuck.Chip
		local made: any = { stuck = true, joined = true, building = false, busy = false }
		for key, value in changes do
			made[key] = value
		end
		return made
	end

	it("shows for a stuck line once the player's first line has reached the Core", function()
		expect(Stuck.chipShown(chip({}))).toBe(true)
		expect(Stuck.chipShown(chip({ stuck = false }))).toBe(false)
	end)

	it("leaves a new player's first line to the tutorial", function()
		expect(Stuck.chipShown(chip({ joined = false }))).toBe(false)
	end)

	it("stays away in build mode and while something bigger has the screen", function()
		expect(Stuck.chipShown(chip({ building = true }))).toBe(false)
		expect(Stuck.chipShown(chip({ busy = true }))).toBe(false)
	end)
end)
