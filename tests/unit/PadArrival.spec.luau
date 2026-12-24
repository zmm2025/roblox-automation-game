--!strict
-- Where a ride to a Lift pad puts a player, and how much of what they then see is the pillar beside the pad.

local PadArrival = require("../../src/shared/PadArrival")
local WorldConfig = require("../../src/shared/WorldConfig")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The follow camera, as far out as it starts: what a player who hasn't touched it sees.
local ZOOM, PITCH = 12.5, math.rad(18.4)
-- From the floor to the point it looks at, over the character's middle.
local FOCUS_UP = 4.5
-- How far the rock on a pillar's face stands out from it: rock_wall_b's 2.71 studs, 1.4 times as deep (WorldBuilder).
local ROCK = 3.8
local HALF_VIEW = math.tan(math.rad(70) / 2)
-- A computer's screen, a phone's, and the widest window the pictures are taken in.
local SHAPES = { 16 / 9, 667 / 375, 1913 / 865 }

type Spot = { x: number, z: number }

-- Every layer of one plot, and one of each other plot.
local function pads(): { { plot: number, floor: number } }
	local list = {}
	for floor = 1, WorldConfig.LAYER_COUNT do
		table.insert(list, { plot = 1, floor = floor })
	end
	for plot = 2, WorldConfig.PLOT_COUNT do
		table.insert(list, { plot = plot, floor = plot })
	end
	return list
end

-- The pillar beside a plot's pad is on the corner after the plot.
local function pillarShare(plot: number, floor: number, at: Spot, faceX: number, faceZ: number, shape: number): number
	local level, down = math.cos(PITCH), math.sin(PITCH)
	local eyeX = at.x - faceX * level * ZOOM
	local eyeY = WorldConfig.floorY(floor) + FOCUS_UP + down * ZOOM
	local eyeZ = at.z - faceZ * level * ZOOM
	-- The pillar's box, with the rock on it: out from the shaft's middle, and along its face.
	local turn = (plot - 0.5) * 2 * math.pi / WorldConfig.PLOT_COUNT
	local outX, outZ = math.sin(turn), math.cos(turn)
	local out = eyeX * outX + eyeZ * outZ - (WorldConfig.CORNER_APOTHEM + (WorldConfig.CORNER_DEPTH - ROCK) / 2)
	local along = eyeX * outZ - eyeZ * outX
	local bottom = WorldConfig.floorY(floor) - WorldConfig.SLAB_THICKNESS
	local rise = eyeY - (bottom + WorldConfig.FLOOR_HEIGHT / 2)

	local across, high = 120, 68
	local covered = 0
	for column = 1, across do
		local right = ((column - 0.5) / across * 2 - 1) * HALF_VIEW * shape
		for row = 1, high do
			local up = (1 - (row - 0.5) / high * 2) * HALF_VIEW
			-- Forward, plus right, plus up, in the world.
			local forward = level + up * down
			local wayX = faceX * forward - faceZ * right
			local wayY = -down + up * level
			local wayZ = faceZ * forward + faceX * right
			local enter, leave = 0, math.huge
			local function clip(from: number, way: number, half: number)
				local a, b = (-half - from) / way, (half - from) / way
				enter = math.max(enter, math.min(a, b))
				leave = math.min(leave, math.max(a, b))
			end
			clip(out, wayX * outX + wayZ * outZ, (WorldConfig.CORNER_DEPTH + ROCK) / 2)
			clip(along, wayX * outZ - wayZ * outX, WorldConfig.CORNER_WIDTH / 2)
			clip(rise, wayY, WorldConfig.FLOOR_HEIGHT / 2)
			if enter < leave then
				covered += 1
			end
		end
	end
	return covered / (across * high)
end

describe("arriving at a Lift pad", function()
	it("is on the pad", function()
		for _, pad in pads() do
			local x, y, z = PadArrival.spot(pad.plot, pad.floor)
			expect(y).toBeCloseTo(WorldConfig.floorY(pad.floor), 6)
			local localX, _, localZ = WorldConfig.worldToPlotXYZ(pad.plot, { X = x, Y = y, Z = z })
			local cellX, cellZ = localX // WorldConfig.CELL, localZ // WorldConfig.CELL
			expect(WorldConfig.inRect(WorldConfig.LIFT_PAD, cellX, cellZ)).toBe(true)
		end
	end)

	it("looks at the middle of the back wall", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			local x, _, z = PadArrival.spot(plot, 1)
			local faceX, faceZ = PadArrival.facing(plot)
			expect(faceX ^ 2 + faceZ ^ 2).toBeCloseTo(1, 6)
			local wallX, _, wallZ = WorldConfig.plotToWorldXYZ(plot, WorldConfig.FLOOR_SIZE / 2, 0, 0)
			local far = math.sqrt((wallX - x) ^ 2 + (wallZ - z) ^ 2)
			expect(x + faceX * far).toBeCloseTo(wallX, 6)
			expect(z + faceZ * far).toBeCloseTo(wallZ, 6)
		end
	end)

	it("keeps the pillar beside the pad to a tenth of the view, on every layer and plot", function()
		for _, pad in pads() do
			local x, _, z = PadArrival.spot(pad.plot, pad.floor)
			local faceX, faceZ = PadArrival.facing(pad.plot)
			for _, shape in SHAPES do
				local share = pillarShare(pad.plot, pad.floor, { x = x, z = z }, faceX, faceZ, shape)
				if share > 0.1 then
					error(string.format("plot %d floor %d: %.1f%% at %.2f", pad.plot, pad.floor, share * 100, shape))
				end
			end
		end
	end)

	it("needs the step in from the pad's middle, as turning there leaves the pillar in the way", function()
		local pad = WorldConfig.LIFT_PAD
		local cellX, cellZ = WorldConfig.rectCentre(pad)
		local x, _, z = WorldConfig.cellToWorldXYZ(1, 1, cellX, cellZ)
		local faceX, faceZ = PadArrival.facing(1)
		expect(pillarShare(1, 1, { x = x, z = z }, faceX, faceZ, SHAPES[1]) > 0.2).toBe(true)
		-- Straight into the mine, along its side.
		expect(pillarShare(1, 1, { x = x, z = z }, 0, 1, SHAPES[1]) > 0.2).toBe(true)
	end)
end)
