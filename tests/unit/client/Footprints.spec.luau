--!strict
-- The boxes under the pointer are kept from one frame to the next, and worked out again only when the plot changes.

local Footprints = require("../../../src/client/factory/Footprints")
local harness = require("../../harness")

local it, expect = harness.it, harness.expect

-- A plot whose buildings are one cell each, and how many boxes have been worked out for it.
local function plot(): any
	local self = { version = 0, buildings = {} :: { [number]: any }, worked = 0, footprints = Footprints.new() }
	local function boxOf(building: any): Footprints.Box
		self.worked += 1
		return { x0 = building.x, z0 = 0, x1 = building.x + 1, z1 = 1, height = 1, building = building }
	end
	function self.put(key: number, floor: number, x: number)
		self.buildings[key] = { name = `{key}`, floor = floor, x = x }
		self.version += 1
	end
	function self.take(key: number)
		self.buildings[key] = nil
		self.version += 1
	end
	function self.on(floor: number): { string }
		local names = {}
		for _, box in Footprints.on(self.footprints, floor, self.version, self.buildings, boxOf) do
			table.insert(names, box.building.name)
		end
		table.sort(names)
		return names
	end
	return self
end

it("has a new plot's buildings, floor by floor", function()
	local here = plot()
	here.put(1, 1, 0)
	here.put(2, 1, 1)
	here.put(3, 2, 0)
	expect(here.on(1)).toEqual({ "1", "2" })
	expect(here.on(2)).toEqual({ "3" })
	expect(here.on(3)).toEqual({})
end)

it("works nothing out again while the plot stays the same", function()
	local here = plot()
	here.put(1, 1, 0)
	here.put(2, 2, 0)
	for _ = 1, 100 do
		here.on(1)
		here.on(2)
		here.on(3)
	end
	expect(here.worked).toBe(2)
end)

it("sees a build, a removal and an upgrade at once", function()
	local here = plot()
	here.put(1, 1, 0)
	expect(here.on(1)).toEqual({ "1" })
	here.put(2, 1, 1)
	expect(here.on(1)).toEqual({ "1", "2" })
	here.take(1)
	expect(here.on(1)).toEqual({ "2" })
	-- An upgrade draws the building anew under the same key.
	local before = here.buildings[2]
	here.put(2, 1, 1)
	here.on(1)
	local _, box = next(here.footprints.floors[1])
	expect((box :: any).building == before).toBe(false)
	expect((box :: any).building).toBe(here.buildings[2])
end)

it("sees a floor that opens", function()
	local here = plot()
	expect(here.on(5)).toEqual({})
	here.put(1, 5, 0)
	expect(here.on(5)).toEqual({ "1" })
end)

it("holds none from before a plot is emptied", function()
	local here = plot()
	here.put(1, 1, 0)
	here.on(1)
	here.take(1)
	expect(here.on(1)).toEqual({})
end)
