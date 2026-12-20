--!strict

local FloorSurface = require("../../src/shared/FloorSurface")
local WorldConfig = require("../../src/shared/WorldConfig")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SIZE = WorldConfig.FLOOR_SIZE
-- Tops closer than this would flicker against each other.
local APART = 0.004

type Slab = FloorSurface.Slab

local function topOf(slab: Slab): number
	-- A crooked one's high edge.
	return slab.y + slab.sizeY / 2 + math.abs(math.sin(slab.tilt or 0)) * slab.sizeZ / 2
end

-- The box round a slab's footprint, as x0, z0, x1, z1.
local function footprint(slab: Slab): (number, number, number, number)
	local c, s = math.abs(math.cos(slab.yaw)), math.abs(math.sin(slab.yaw))
	local halfX = (slab.sizeX * c + slab.sizeZ * s) / 2
	local halfZ = (slab.sizeX * s + slab.sizeZ * c) / 2
	return slab.x - halfX, slab.z - halfZ, slab.x + halfX, slab.z + halfZ
end

local function isOverGrid(slab: Slab): boolean
	return slab.x > 0 and slab.x < SIZE and slab.z > 0 and slab.z < SIZE
end

local function lookOf(slab: Slab): string
	return `{slab.color} {slab.shade} {slab.mix} {slab.mixBy} {slab.material} {slab.transparency}`
end

local function forEachFloor(visit: (plot: number, floor: number, list: { Slab }) -> ())
	for plot = 1, 2 do
		for floor = 1, WorldConfig.LAYER_COUNT do
			visit(plot, floor, FloorSurface.build(plot, floor))
		end
	end
end

describe("a floor's surface", function()
	it("keeps modelled relief sunk into grout and large discs off every floor", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			for floor = 1, WorldConfig.LAYER_COUNT do
				local seen = {}
				for _, slab in FloorSurface.build(plot, floor) do
					expect(slab.shape == "cylinder" and slab.sizeX > 1).toBe(false)
					if slab.model then
						seen[slab.model] = true
						expect(topOf(slab) <= 0.0001).toBe(true)
						expect(slab.y - slab.sizeY / 2 <= FloorSurface.GROUT).toBe(true)
						if slab.fade then
							local x0, z0, x1, z1 = footprint(slab)
							for _, rect in FloorSurface.keepOut(floor, 0) do
								expect(x0 >= rect.x1 or x1 <= rect.x0 or z0 >= rect.z1 or z1 <= rect.z0).toBe(true)
							end
						end
					end
				end
				if floor == 2 then
					expect(seen.moss_bank).toBe(true)
					expect(seen.moss_glowcaps).toBe(nil)
				elseif floor == 4 then
					expect(seen.basalt_crust).toBe(true)
				end
			end
		end
	end)

	it("gives each mushroom pair its own build cell away from deposits, the lift and the Core", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			for floor = 1, WorldConfig.LAYER_COUNT do
				local pairs = FloorSurface.mushrooms(plot, floor)
				expect(#pairs > 0).toBe(floor == 2)
				expect(FloorSurface.mushrooms(plot, floor)).toEqual(pairs)
				local cells = {}
				for _, pair in pairs do
					local x, z = pair.x, pair.z
					expect(x % 1 == 0 and x >= 0 and x < WorldConfig.GRID).toBe(true)
					expect(z % 1 == 0 and z >= 0 and z < WorldConfig.GRID).toBe(true)
					local key = x + z * WorldConfig.GRID
					expect(cells[key]).toBe(nil)
					cells[key] = true
					local cell = WorldConfig.CELL
					for _, rect in FloorSurface.keepOut(floor, cell) do
						expect(
							x * cell >= rect.x1
								or (x + 1) * cell <= rect.x0
								or z * cell >= rect.z1
								or (z + 1) * cell <= rect.z0
						).toBe(true)
					end
				end
			end
		end
	end)

	it("never rises over the floor where things are built, but for the layer's flat marks", function()
		forEachFloor(function(plot, floor, list)
			for _, slab in list do
				if isOverGrid(slab) then
					local limit = if slab.fade then FloorSurface.MARK_TOP else 0
					local top = topOf(slab)
					expect(
						`{plot} {floor} {slab.shape} at {slab.x} {slab.z} top {top} <= {limit}: {top <= limit + 1e-9}`
					).toBe(`{plot} {floor} {slab.shape} at {slab.x} {slab.z} top {top} <= {limit}: true`)
				end
			end
		end)
	end)

	it("stays inside the floor and never hangs out over the shaft", function()
		forEachFloor(function(_, floor, list)
			for _, slab in list do
				local x0, z0, x1, z1 = footprint(slab)
				local inside = x0 >= -FloorSurface.OVERHANG - 0.01
					and x1 <= SIZE + FloorSurface.OVERHANG + 0.01
					and z0 >= -FloorSurface.OVERHANG - 0.01
					and z1 <= SIZE + 0.01
				expect(`{floor} {slab.shape} {slab.x} {slab.z} inside {inside}`).toBe(
					`{floor} {slab.shape} {slab.x} {slab.z} inside true`
				)
			end
		end)
	end)

	it("keeps its glowing marks off the ore nodes, the Core and the lift pad", function()
		forEachFloor(function(plot, floor, list)
			for _, slab in list do
				if slab.material == "Neon" then
					for _, rect in FloorSurface.keepOut(floor, 0) do
						local x0, z0, x1, z1 = footprint(slab)
						-- A little give at the corners of turned pieces, whose box is bigger than they are.
						local under = x1 > rect.x0 + 0.6
							and x0 < rect.x1 - 0.6
							and z1 > rect.z0 + 0.6
							and z0 < rect.z1 - 0.6
						expect(`{plot} {floor} glow at {slab.x} {slab.z} under a node: {under}`).toBe(
							`{plot} {floor} glow at {slab.x} {slab.z} under a node: false`
						)
					end
				end
			end
		end)
	end)

	it("never lays two different looks at the same height in the same place", function()
		forEachFloor(function(plot, floor, list)
			local flat = {}
			for _, slab in list do
				if slab.shape ~= "wedge" and slab.tilt == nil and (slab.yaw == 0 or slab.shape == "cylinder") then
					table.insert(flat, slab)
				end
			end
			for i = 1, #flat do
				local a = flat[i]
				local ax0, az0, ax1, az1 = footprint(a)
				for j = i + 1, #flat do
					local b = flat[j]
					if math.abs(topOf(a) - topOf(b)) < APART and lookOf(a) ~= lookOf(b) then
						local bx0, bz0, bx1, bz1 = footprint(b)
						local overlap = ax1 > bx0 + 0.01 and ax0 < bx1 - 0.01 and az1 > bz0 + 0.01 and az0 < bz1 - 0.01
						if overlap and a.shape == "cylinder" and b.shape == "cylinder" then
							-- Discs overlap only if their middles are closer than their radii.
							local apart = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
							overlap = apart < (a.sizeX + b.sizeX) / 2 - 0.01
						end
						expect(`{plot} {floor} {a.shape} {a.x},{a.z} and {b.shape} {b.x},{b.z} flicker: {overlap}`).toBe(
							`{plot} {floor} {a.shape} {a.x},{a.z} and {b.shape} {b.x},{b.z} flicker: false`
						)
					end
				end
			end
		end)
	end)

	it("covers the build grid, so no hole shows the void", function()
		forEachFloor(function(_, floor, list)
			local covered = false
			for _, slab in list do
				local x0, z0, x1, z1 = footprint(slab)
				covered = covered or (x0 <= 0 and z0 <= 0 and x1 >= SIZE and z1 >= SIZE)
			end
			expect(`{floor} {covered}`).toBe(`{floor} true`)
		end)
	end)

	it("looks different on every layer, and the same for everyone", function()
		local seen = {}
		for floor = 1, WorldConfig.LAYER_COUNT do
			local counts = {}
			for _, slab in FloorSurface.build(1, floor) do
				counts[slab.shape] = (counts[slab.shape] or 0) + 1
			end
			seen[`{counts.block} {counts.cylinder} {counts.wedge}`] = true
			expect(FloorSurface.build(3, floor)).toEqual(FloorSurface.build(3, floor))
		end
		local kinds = 0
		for _ in seen do
			kinds += 1
		end
		expect(kinds).toBe(WorldConfig.LAYER_COUNT)
	end)

	it("stays within a few hundred parts a floor", function()
		forEachFloor(function(_, floor, list)
			expect(`{floor} {#list <= 500}`).toBe(`{floor} true`)
		end)
	end)
end)
