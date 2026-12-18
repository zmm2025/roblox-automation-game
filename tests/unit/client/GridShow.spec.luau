--!strict

local GridShow = require("../../../src/client/world/GridShow")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("GridShow", function()
	it("shows the grid only in build mode", function()
		expect(GridShow.wanted(true, false)).toBe(true)
		expect(GridShow.wanted(false, false)).toBe(false)
		-- Not over a cinematic, even in build mode.
		expect(GridShow.wanted(true, true)).toBe(false)
	end)

	it("fades in and out quickly", function()
		local level = 0
		local frames = 0
		while level < 1 do
			level = GridShow.step(level, true, 1 / 60)
			frames += 1
		end
		expect(frames <= 13).toBe(true)
		expect(frames >= 10).toBe(true)
		level = GridShow.step(level, false, 0.1)
		expect(level).toBeCloseTo(0.5, 1e-6)
		level = GridShow.step(level, false, 1)
		expect(level).toBe(0)
	end)

	it("stays put once there", function()
		expect(GridShow.step(1, true, 1 / 60)).toBe(1)
		expect(GridShow.step(0, false, 1 / 60)).toBe(0)
	end)

	it("doesn't fade for players who asked for less motion", function()
		expect(GridShow.step(0, true, 1 / 60, true)).toBe(1)
		expect(GridShow.step(1, false, 1 / 60, true)).toBe(0)
	end)
end)
