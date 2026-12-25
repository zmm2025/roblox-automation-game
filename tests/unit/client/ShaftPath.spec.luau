--!strict

local Boards = require("../../../src/shared/content/LeaderboardBoards")
local FinaleShots = require("../../../src/shared/FinaleShots")
local ShaftPath = require("../../../src/client/juice/ShaftPath")
local StarBeacon = require("../../../src/shared/content/StarBeacon")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Point = ShaftPath.Point

local STEPS = 600
local HEIGHT, SLAB, SIZE = WorldConfig.FLOOR_HEIGHT, WorldConfig.SLAB_THICKNESS, WorldConfig.FLOOR_SIZE
-- The ledges reach this far out from a cave's back wall, with the rock along their edge.
local LEDGE_Z = WorldConfig.SHAFT_APOTHEM + SIZE - WorldConfig.LEDGE_APOTHEM + 2
-- The Core Drill's widest, from floor to ceiling, in the middle of the open edge.
local CORE = { x0 = 39, x1 = 57, z0 = 86, z1 = 104 }

local function finish(point: Point): ShaftPath.End
	return {
		point = point,
		place = function(at)
			return at
		end,
	}
end

local function floorY(floor: number): number
	return WorldConfig.floorY(floor)
end

-- The first thing a way goes through, if anything.
local function hits(from: Point, to: Point, steps: number): string?
	for step = 0, steps do
		local t = step / steps
		local at = ShaftPath.at(finish(from), finish(to), t)
		for floor = 0, WorldConfig.LAYER_COUNT do
			-- Half a stud over each floor and half a stud under each slab.
			local top = floorY(floor) + 0.5
			if at.z < LEDGE_Z and at.y < top and at.y > top - SLAB - 1 then
				return `slab {floor} at {t}: {at.x}, {at.y}, {at.z}`
			end
		end
		if at.x > CORE.x0 and at.x < CORE.x1 and at.z > CORE.z0 and at.z < CORE.z1 then
			return `Core at {t}: {at.x}, {at.y}, {at.z}`
		end
	end
	return nil
end

-- The finale's shot of the Core on a floor, as Finale places it.
local function coreShot(floor: number): Point
	return { x = 38, y = floorY(floor) + 12, z = 122 }
end

-- Where a shot on the Top Level has pushed in to by its end.
local function pushedIn(shot: FinaleShots.Shot): Point
	local eye, at = shot.eye, shot.at
	local x, y, z = at.x - eye.x, at.y - eye.y, at.z - eye.z
	local by = shot.push / math.sqrt(x * x + y * y + z * z)
	return { x = eye.x + x * by, y = eye.y + y * by, z = eye.z + z * by }
end

-- Where the shots of the lowest and the tallest Beacon start, and then those of the crown too, and where they all end:
-- on the two plots by the leaderboards, whose cameras stand elsewhere, and on any other.
local BEACONS: { Point }, STARTS: { Point }, ENDS: { Point } = {}, {}, {}
for plot = 1, 3 do
	for _, tier in { 1, #StarBeacon } do
		local shot = FinaleShots.beacon(plot, tier)
		table.insert(BEACONS, shot.eye)
		table.insert(STARTS, shot.eye)
		table.insert(ENDS, pushedIn(shot))
	end
	local crown = FinaleShots.crown(plot)
	table.insert(STARTS, crown.eye)
	table.insert(ENDS, pushedIn(crown))
end
local BEACON, HELD = BEACONS[3], ENDS[4]

describe("ShaftPath", function()
	it("starts and ends on the two shots", function()
		local home: Point = { x = 30, y = floorY(3) + 9, z = 50 }
		for _, pair in { { home, BEACON }, { HELD, home }, { coreShot(6), BEACON }, { home, STARTS[3] } } do
			for t = 0, 1 do
				local at = ShaftPath.at(finish(pair[1]), finish(pair[2]), t)
				local shot = pair[t + 1]
				expect(at.x).toBeCloseTo(shot.x, 1e-6)
				expect(at.y).toBeCloseTo(shot.y, 1e-6)
				expect(at.z).toBeCloseTo(shot.z, 1e-6)
			end
		end
	end)

	it("climbs from the Core on any floor to the Beacon without going through anything", function()
		for floor = 1, WorldConfig.LAYER_COUNT do
			for _, beacon in BEACONS do
				expect(hits(coreShot(floor), beacon, STEPS)).toBe(nil)
			end
		end
	end)

	it("comes back to a player anywhere on any floor without going through a slab or the Core", function()
		for floor = 1, WorldConfig.LAYER_COUNT do
			for x = -8, SIZE + 8, 14 do
				for z = -8, 76, 14 do
					for _, up in { 3, 12 } do
						local home: Point = { x = x, y = floorY(floor) + up, z = z }
						for index, start in STARTS do
							expect(hits(home, start, 200)).toBe(nil)
							expect(hits(ENDS[index], home, 200)).toBe(nil)
						end
					end
				end
			end
		end
	end)

	it("goes round the Lifts on any plot, wherever they and the player are", function()
		math.randomseed(108)
		local CELL, CELLS = WorldConfig.CELL, SIZE / WorldConfig.CELL
		-- Half a tube, and room for the lens.
		local touching = 1.5 + 0.5
		for try = 1, 600 do
			local plot = try % WorldConfig.PLOT_COUNT + 1
			local floor = math.random(1, WorldConfig.LAYER_COUNT)
			local home: Point =
				{ x = math.random() * SIZE, y = floorY(floor) + 3 + 9 * math.random(), z = math.random() * 80 }
			local tubes: { ShaftPath.Tube } = {}
			for _ = 1, math.random(1, 6) do
				local x = (math.random(0, CELLS - 1) + 0.5) * CELL
				local z = (math.random(0, CELLS - 1) + 0.5) * CELL
				-- Not one that the camera starts in.
				if math.max(math.abs(x - home.x), math.abs(z - home.z)) > touching + 0.5 then
					table.insert(tubes, { x = x, z = z })
				end
			end
			local function on(point: Point, withTubes: boolean): ShaftPath.End
				return {
					point = point,
					tubes = if withTubes then tubes else nil,
					place = function(at)
						local x, y, z = WorldConfig.plotToWorldXYZ(plot, at.x, at.y, at.z)
						return { x = x, y = y, z = z }
					end,
				}
			end
			local shot = try % #STARTS + 1
			for _, ends in { { on(ENDS[shot], false), on(home, true) }, { on(home, true), on(STARTS[shot], false) } } do
				local way = ShaftPath.way(ends[1], ends[2])
				local nearest, throughCore = math.huge, false
				for step = 0, 120 do
					local at = way(step / 120)
					local x, y, z = WorldConfig.worldToPlotXYZ(plot, { X = at.x, Y = at.y, Z = at.z })
					if y > floorY(floor) and y < floorY(floor) + HEIGHT - SLAB then
						for _, tube in tubes do
							nearest = math.min(nearest, math.max(math.abs(x - tube.x), math.abs(z - tube.z)))
						end
						throughCore = throughCore or (x > CORE.x0 and x < CORE.x1 and z > CORE.z0 and z < CORE.z1)
					end
				end
				expect(nearest > touching).toBe(true)
				expect(throughCore).toBe(false)
			end
		end
	end)

	it("goes over a cave's machines once it is away from the player", function()
		local home: Point = { x = 40, y = floorY(4) + 6, z = 40 }
		for step = 0, STEPS do
			local at = ShaftPath.at(finish(HELD), finish(home), step / STEPS)
			if at.z < SIZE and at.y < floorY(3) and at.z > home.z + 22 then
				expect(at.y > floorY(4) + 14).toBe(true)
			end
		end
	end)

	it("passes well away from the ledges between the two layers", function()
		for floor = 3, WorldConfig.LAYER_COUNT do
			local below, above = floorY(floor) + HEIGHT, WorldConfig.RIM_Y - HEIGHT
			for step = 0, STEPS do
				local at = ShaftPath.at(finish(coreShot(floor)), finish(BEACON), step / STEPS)
				if at.y > below and at.y < above then
					expect(at.z > LEDGE_Z + 20).toBe(true)
				end
			end
		end
	end)

	it("goes well over the leaderboard stands on its way to and from the Beacon", function()
		-- Half a stand's width, and how high its badge reaches.
		local reach, top = 5.5, 18
		local home: Point = { x = 40, y = floorY(4) + 6, z = 40 }
		local plots: { [number]: { { Point } } } = { {}, {}, {} }
		for plot, pairsOf in plots do
			for tier = 1, 2 do
				local beacon = BEACONS[(plot - 1) * 2 + tier]
				table.insert(pairsOf, { coreShot(6), beacon })
				table.insert(pairsOf, { coreShot(1), beacon })
			end
			for index = (plot - 1) * 3 + 1, plot * 3 do
				table.insert(pairsOf, { home, STARTS[index] })
				table.insert(pairsOf, { ENDS[index], home })
			end
		end
		for plot, pairsOf in plots do
			for _, pair in pairsOf do
				for step = 0, STEPS do
					local at = ShaftPath.at(finish(pair[1]), finish(pair[2]), step / STEPS)
					for _, stand in Boards.stands do
						local worldX, worldZ = Boards.position(stand.angle)
						local x, _, z = WorldConfig.worldToPlotXYZ(plot, { X = worldX, Y = 0, Z = worldZ })
						local apart = math.sqrt((at.x - x) ^ 2 + (at.z - z) ^ 2)
						if at.y > WorldConfig.RIM_Y and apart < reach then
							expect(at.y > WorldConfig.RIM_Y + top + 5).toBe(true)
						end
					end
				end
			end
		end
	end)

	it("never jumps", function()
		local home: Point = { x = 20, y = floorY(6) + 9, z = 30 }
		local last = ShaftPath.at(finish(HELD), finish(home), 0)
		for step = 1, STEPS do
			local at = ShaftPath.at(finish(HELD), finish(home), step / STEPS)
			local moved = math.sqrt((at.x - last.x) ^ 2 + (at.y - last.y) ^ 2 + (at.z - last.z) ^ 2)
			expect(moved < 3).toBe(true)
			last = at
		end
	end)

	it("sees nothing from below on its way up the shaft, even at its widest view", function()
		local from: ShaftPath.Look = { yaw = 0.3, pitch = -0.25 }
		local to: ShaftPath.Look = { yaw = -0.4, pitch = 0.35 }
		for step = 0, STEPS do
			local t = step / STEPS
			local look = ShaftPath.look(from, to, t)
			local at = ShaftPath.at(finish(coreShot(6)), finish(BEACON), t)
			if t > 0.12 and at.y < WorldConfig.RIM_Y - HEIGHT / 2 then
				expect(look.pitch + math.rad(46) <= 1e-6).toBe(true)
			end
		end
		expect(ShaftPath.look(from, to, 0).pitch).toBeCloseTo(from.pitch, 1e-9)
		expect(ShaftPath.look(from, to, 1).pitch).toBeCloseTo(to.pitch, 1e-9)
	end)

	it("turns the short way round", function()
		local look = ShaftPath.look({ yaw = 3, pitch = 0 }, { yaw = -3, pitch = 0 }, 0.5)
		expect(math.abs(look.yaw) > 3).toBe(true)
	end)
end)
