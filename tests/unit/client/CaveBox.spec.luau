--!strict

local CaveBox = require("../../../src/client/camera/CaveBox")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local ROOM: CaveBox.Room = { size = 96, wall = 11, bottom = 0, top = 42, margin = 2.5 }

describe("holds", function()
	it("counts the walkway along the walls as the cave", function()
		expect(CaveBox.holds(ROOM, 48, 48)).toBe(true)
		-- In the gallery, off the build grid: the camera used to stop being kept in here.
		expect(CaveBox.holds(ROOM, -6, 40)).toBe(true)
		expect(CaveBox.holds(ROOM, 100, 40)).toBe(true)
		expect(CaveBox.holds(ROOM, 30, -8)).toBe(true)
	end)

	it("leaves out the shaft and the rock", function()
		expect(CaveBox.holds(ROOM, 48, 96)).toBe(false)
		expect(CaveBox.holds(ROOM, -20, 40)).toBe(false)
		expect(CaveBox.holds(ROOM, 30, -20)).toBe(false)
	end)
end)

describe("clamp", function()
	it("leaves a point inside where it is", function()
		local x, y, z = CaveBox.clamp(ROOM, 30, 10, 30)
		expect(x).toBe(30)
		expect(y).toBe(10)
		expect(z).toBe(30)
	end)

	it("keeps the camera in front of the rock walls", function()
		local x, _, z = CaveBox.clamp(ROOM, -11.4, 7, -11.4)
		expect(x).toBeCloseTo(-8.5, 1e-6)
		expect(z).toBeCloseTo(-8.5, 1e-6)
		local east = CaveBox.clamp(ROOM, 120, 7, 40)
		expect(east).toBeCloseTo(104.5, 1e-6)
	end)

	it("keeps it between the floor and the slab", function()
		local _, low = CaveBox.clamp(ROOM, 30, -4, 30)
		local _, high = CaveBox.clamp(ROOM, 30, 60, 30)
		expect(low).toBe(2.5)
		expect(high).toBe(39.5)
	end)

	it("moves smoothly as the player walks from the grid into the walkway", function()
		-- The camera behind a player walking west off the grid: it never jumps more than the player moves.
		local lastX = nil
		for step = 0, 40 do
			local wanted = 20 - step
			local x = CaveBox.clamp(ROOM, wanted, 7, 40)
			if lastX then
				expect(math.abs(x - lastX) <= 1).toBe(true)
			end
			lastX = x
		end
	end)

	it("lets it out over the shaft", function()
		local x, y, z = CaveBox.clamp(ROOM, -30, 80, 110)
		expect(x).toBe(-30)
		expect(y).toBe(80)
		expect(z).toBe(110)
	end)
end)
