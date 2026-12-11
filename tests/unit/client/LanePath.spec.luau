--!strict

local LanePath = require("../../../src/client/factory/LanePath")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local N, E, S, W = 0, 1, 2, 3
local DX = { 0, 1, 0, -1 }
local DZ = { -1, 0, 1, 0 }

local function route(
	kind: string,
	side: number,
	dir: number,
	down: boolean?,
	up: boolean?,
	drop: number?
): LanePath.Route
	return {
		kind = kind :: any,
		side = side,
		dir = dir,
		down = down == true,
		up = up == true,
		drop = drop or 0,
	}
end

local function expectAt(point: LanePath.Point, x: number, y: number, z: number)
	expect(point.x).toBeCloseTo(x, 1e-4)
	expect(point.y).toBeCloseTo(y, 1e-4)
	expect(point.z).toBeCloseTo(z, 1e-4)
end

local function distance(a: LanePath.Point, b: LanePath.Point): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

describe("points", function()
	it("go from the middle of one side of the cell to the middle of the other", function()
		for dir = 0, 3 do
			for side = 0, 3 do
				if side ~= dir then
					for _, kind in { "bend", "merge" } do
						if side % 2 ~= dir % 2 then
							local points = LanePath.points(route(kind, side, dir))
							expectAt(points[1], DX[side + 1] * 2, LanePath.DECK, DZ[side + 1] * 2)
							expectAt(points[#points], DX[dir + 1] * 2, LanePath.DECK, DZ[dir + 1] * 2)
						end
					end
				end
			end
			local back = (dir + 2) % 4
			local points = LanePath.points(route("straight", back, dir))
			expect(#points).toBe(2)
			expectAt(points[1], DX[back + 1] * 2, LanePath.DECK, DZ[back + 1] * 2)
			expectAt(points[2], DX[dir + 1] * 2, LanePath.DECK, DZ[dir + 1] * 2)
		end
	end)

	it("face the way items are going", function()
		local points = LanePath.points(route("bend", S, E))
		expect(points[1].faceZ).toBeCloseTo(-1, 0.01)
		expect(points[#points].faceX).toBeCloseTo(1, 0.01)
		for _, point in points do
			expect(point.faceX ^ 2 + point.faceY ^ 2 + point.faceZ ^ 2).toBeCloseTo(1, 1e-6)
		end
	end)

	it("follow a quarter circle round a bend, at a steady speed", function()
		local points = LanePath.points(route("bend", W, N))
		local step = distance(points[1], points[2])
		for i, point in points do
			-- The middle of the circle is the north-west corner of the cell.
			expect(math.sqrt((point.x + 2) ^ 2 + (point.z + 2) ^ 2)).toBeCloseTo(2, 1e-6)
			if i > 1 then
				expect(distance(points[i - 1], point)).toBeCloseTo(step, 1e-6)
			end
		end
	end)

	it("hop over the rail of the belt they merge onto", function()
		local points = LanePath.points(route("merge", W, N))
		local highest = 0
		for _, point in points do
			highest = math.max(highest, point.y)
			expect(point.faceY).toBeCloseTo(0, 1e-6)
		end
		expect(highest > LanePath.DECK + 0.3).toBe(true)
	end)

	it("stop in the middle of a splitter", function()
		local points = LanePath.points(route("splitter", S, N))
		expectAt(points[1], 0, LanePath.DECK, 2)
		expectAt(points[#points], 0, LanePath.DECK, 0)
	end)

	it("cross over a bridge", function()
		local points = LanePath.points(route("upper", E, W))
		expectAt(points[1], 2, LanePath.UPPER, 0)
		expectAt(points[2], 0, LanePath.CREST, 0)
		expectAt(points[3], -2, LanePath.UPPER, 0)
	end)

	it("slope up to a bridge and back down", function()
		local up = LanePath.points(route("straight", W, E, false, true))
		expectAt(up[1], -2, LanePath.DECK, 0)
		expectAt(up[#up], 2, LanePath.UPPER, 0)
		local down = LanePath.points(route("straight", W, E, true, false))
		expectAt(down[1], -2, LanePath.UPPER, 0)
		expectAt(down[#down], 2, LanePath.DECK, 0)
		for i = 2, #up do
			expect(up[i].y >= up[i - 1].y).toBe(true)
			expect(down[i].y <= down[i - 1].y).toBe(true)
		end
		local between = LanePath.points(route("straight", W, E, true, true))
		expectAt(between[1], -2, LanePath.UPPER, 0)
		expectAt(between[#between], 2, LanePath.UPPER, 0)
	end)

	it("go to the middle of a Tube Launcher and up into its tube, from any side", function()
		for side = 0, 3 do
			local points = LanePath.points(route("tube", side, N))
			expectAt(points[1], DX[side + 1] * 2, LanePath.DECK, DZ[side + 1] * 2)
			expectAt(points[#points], 0, LanePath.TUBE_TOP, 0)
			for i = 2, #points do
				expect(points[i].y >= points[i - 1].y).toBe(true)
				expect(points[i].faceY).toBe(0)
			end
		end
	end)

	it("drop out of a Tube Catcher's tube and leave by its front", function()
		for dir = 0, 3 do
			local points = LanePath.points(route("catch", (dir + 2) % 4, dir))
			expectAt(points[1], 0, LanePath.TUBE_TOP, 0)
			expectAt(points[#points], DX[dir + 1] * 2, LanePath.DECK, DZ[dir + 1] * 2)
			for i = 2, #points do
				expect(points[i].y <= points[i - 1].y).toBe(true)
			end
		end
	end)

	it("go up and down lifts, in and out through opposite sides", function()
		for _, drop in { 1, -1 } do
			local points = LanePath.points(route("lift", S, N, false, false, drop))
			expectAt(points[1], 0, LanePath.DECK, 2)
			expectAt(points[2], 0, LanePath.DECK, 0)
			expectAt(points[#points - 1], 0, LanePath.DECK - 48 * drop, 0)
			expectAt(points[#points], 0, LanePath.DECK - 48 * drop, -2)
		end
	end)
end)
