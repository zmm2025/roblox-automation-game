--!strict

local GridRay = require("../../../src/client/factory/GridRay")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function floors(count: number): (number) -> number
	return function()
		return count
	end
end

-- A ray from above one point to another point.
local function cast(open: number, from: { number }, to: { number }): { number? }
	return {
		GridRay.cell(
			WorldConfig :: any,
			floors(open),
			{ X = from[1], Y = from[2], Z = from[3] },
			{ X = to[1] - from[1], Y = to[2] - from[2], Z = to[3] - from[3] }
		),
	}
end

it("finds the cell a ray lands on, for every plot and floor", function()
	for plot = 1, 6 do
		for floor = 1, 6 do
			local x, y, z = WorldConfig.cellToWorldXYZ(plot, floor, 7, 15)
			local fromX, fromY, fromZ = WorldConfig.cellToWorldXYZ(plot, floor, 9, 20)
			expect(cast(6, { fromX, fromY + 20, fromZ }, { x, y, z })).toEqual({ plot, floor, 7, 15 })
		end
	end
end)

it("lands on a lower floor past the edge of an upper one", function()
	-- From the middle of the shaft down to floor 2.
	local x, y, z = WorldConfig.cellToWorldXYZ(1, 2, 12, 22)
	expect(cast(2, { 0, y + 20, 0 }, { x, y, z })).toEqual({ 1, 2, 12, 22 })
	expect(cast(1, { 0, y + 20, 0 }, { x, y, z })).toEqual({})
end)

it("misses when it points up, or at nothing", function()
	expect(cast(6, { 0, 0, 150 }, { 0, 10, 150 })).toEqual({})
	expect(cast(6, { 0, 10, 0 }, { 0, 0, 1 })).toEqual({})
end)

describe("box", function()
	local function hit(from: { number }, along: { number }): number?
		return GridRay.box(
			{ X = from[1], Y = from[2], Z = from[3] },
			{ X = along[1], Y = along[2], Z = along[3] },
			{ X = 4, Y = 2, Z = 8 }
		)
	end

	it("says how far along a ray gets into it", function()
		expect(hit({ 2, 10, 4 }, { 0, -1, 0 })).toBe(8)
		expect(hit({ -6, 1, 4 }, { 2, 0, 0 })).toBe(3)
		expect(hit({ 2, 1, 4 }, { 0, 0, 1 })).toBe(0)
	end)

	it("misses past its sides, and behind", function()
		expect(hit({ 5, 10, 4 }, { 0, -1, 0 })).toBe(nil)
		expect(hit({ 2, 10, 4 }, { 0, 1, 0 })).toBe(nil)
		expect(hit({ -6, 1, 4 }, { 1, 0, 2 })).toBe(nil)
	end)
end)

describe("span", function()
	it("is the same as a box moved to the origin, wherever the box is", function()
		math.randomseed(7)
		local function between(low: number, high: number): number
			return low + math.random() * (high - low)
		end
		for _ = 1, 500 do
			local x, y, z = between(-20, 20), between(-20, 20), between(-20, 20)
			local wide, tall, deep = between(1, 8), between(1, 8), between(1, 8)
			local fromX, fromY, fromZ = between(-40, 40), between(-40, 40), between(-40, 40)
			-- Some of the rays run along an axis.
			local alongX = if math.random() < 0.2 then 0 else between(-1, 1)
			local alongY = if math.random() < 0.2 then 0 else between(-1, 1)
			local alongZ = between(-1, 1)
			local there =
				GridRay.span(fromX, fromY, fromZ, alongX, alongY, alongZ, x, y, z, x + wide, y + tall, z + deep)
			local here = GridRay.box(
				{ X = fromX - x, Y = fromY - y, Z = fromZ - z },
				{ X = alongX, Y = alongY, Z = alongZ },
				{ X = wide, Y = tall, Z = deep }
			)
			expect(there == nil).toBe(here == nil)
			if there and here then
				expect(there).toBeCloseTo(here, 1e-6)
			end
		end
	end)
end)
