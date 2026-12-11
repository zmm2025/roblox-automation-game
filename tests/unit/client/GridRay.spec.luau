--!strict

local GridRay = require("../../../src/client/factory/GridRay")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")

local it, expect = harness.it, harness.expect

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
