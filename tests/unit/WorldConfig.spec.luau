--!strict

local LayerPalettes = require("../../src/shared/LayerPalettes")
local WorldConfig = require("../../src/shared/WorldConfig")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function position(x: number, y: number, z: number): WorldConfig.Position
	return { X = x, Y = y, Z = z }
end

local function forEachCell(visit: (plot: number, floor: number, x: number, z: number) -> ())
	for plot = 1, WorldConfig.PLOT_COUNT do
		for floor = 1, WorldConfig.LAYER_COUNT do
			for x = 0, WorldConfig.GRID - 1 do
				for z = 0, WorldConfig.GRID - 1 do
					visit(plot, floor, x, z)
				end
			end
		end
	end
end

describe("cells", function()
	it("round-trips every cell of every floor of every plot", function()
		forEachCell(function(plot, floor, x, z)
			local at = position(WorldConfig.cellToWorldXYZ(plot, floor, x, z))
			local gotFloor, gotX, gotZ = WorldConfig.worldToCell(plot, at)
			if gotFloor ~= floor or gotX ~= x or gotZ ~= z then
				error(`plot {plot} floor {floor} cell {x},{z} came back as {gotFloor} {gotX},{gotZ}`)
			end
		end)
	end)

	it("belong to one plot each", function()
		forEachCell(function(plot, floor, x, z)
			local at = position(WorldConfig.cellToWorldXYZ(plot, floor, x, z))
			local gotPlot, gotFloor, gotX, gotZ = WorldConfig.locate(at)
			if gotPlot ~= plot or gotFloor ~= floor or gotX ~= x or gotZ ~= z then
				error(`plot {plot} floor {floor} cell {x},{z} located as {gotPlot} {gotFloor} {gotX},{gotZ}`)
			end
		end)
	end)

	it("contain points off their centre and above the floor", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			-- 1.9 studs east, 3 up and 1.9 south of the centre of cell (5, 20) on floor 2.
			local x, y, z = WorldConfig.plotToWorldXYZ(plot, 5.5 * 4 + 1.9, -48 + 3, 20.5 * 4 + 1.9)
			expect({ WorldConfig.worldToCell(plot, position(x, y, z)) }).toEqual({ 2, 5, 20 })
		end
	end)

	it("count a point just under the surface as on the floor", function()
		local x, y, z = WorldConfig.cellToWorldXYZ(4, 3, 12, 12)
		expect({ WorldConfig.worldToCell(4, position(x, y - 0.01, z)) }).toEqual({ 3, 12, 12 })
	end)

	it("are 4 studs apart, with south towards the shaft", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			local x0, _, z0 = WorldConfig.cellToWorldXYZ(plot, 1, 12, 10)
			local x1, _, z1 = WorldConfig.cellToWorldXYZ(plot, 1, 12, 11)
			expect(math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)).toBeCloseTo(4)
			expect(math.sqrt(x0 * x0 + z0 * z0) > math.sqrt(x1 * x1 + z1 * z1)).toBe(true)
		end
	end)

	it("are nil outside the plot", function()
		local x, y, z = WorldConfig.cellToWorldXYZ(1, 1, 12, 12)
		expect((WorldConfig.worldToCell(2, position(x, y, z)))).toBe(nil)
		expect((WorldConfig.worldToCell(1, position(0, 0, 0)))).toBe(nil)
		expect((WorldConfig.worldToCell(1, position(x, WorldConfig.RIM_Y + 3, z)))).toBe(nil)
		expect((WorldConfig.worldToCell(1, position(x, WorldConfig.POOL_Y, z)))).toBe(nil)
		expect((WorldConfig.locate(position(0, -100, 0)))).toBe(nil)
	end)
end)

describe("plots", function()
	it("convert to the world and back", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			local x, y, z = WorldConfig.worldToPlotXYZ(plot, position(WorldConfig.plotToWorldXYZ(plot, 13, -60, 71)))
			expect(x).toBeCloseTo(13)
			expect(y).toBeCloseTo(-60)
			expect(z).toBeCloseTo(71)
		end
	end)

	it("turn by the yaw that plotToWorldXYZ implies", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			local x0, _, z0 = WorldConfig.plotToWorldXYZ(plot, 0, 0, 0)
			local x1, _, z1 = WorldConfig.plotToWorldXYZ(plot, 0, 0, 1)
			-- CFrame.Angles(0, yaw, 0) sends +z to (sin yaw, cos yaw).
			expect(x1 - x0).toBeCloseTo(math.sin(WorldConfig.plotYaw(plot)))
			expect(z1 - z0).toBeCloseTo(math.cos(WorldConfig.plotYaw(plot)))
			-- and +x to (cos yaw, -sin yaw).
			local x2, _, z2 = WorldConfig.plotToWorldXYZ(plot, 1, 0, 0)
			expect(x2 - x0).toBeCloseTo(math.cos(WorldConfig.plotYaw(plot)))
			expect(z2 - z0).toBeCloseTo(-math.sin(WorldConfig.plotYaw(plot)))
		end
	end)

	it("have their open edge at the shaft", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			local x, y, z = WorldConfig.plotToWorldXYZ(plot, 48, 0, WorldConfig.FLOOR_SIZE)
			expect(math.sqrt(x * x + z * z)).toBeCloseTo(WorldConfig.SHAFT_APOTHEM)
			expect(y).toBe(WorldConfig.TOP_Y)
		end
	end)

	it("refuse an index that doesn't exist", function()
		expect(function()
			WorldConfig.cellToWorldXYZ(7, 1, 0, 0)
		end).toThrow("no such plot")
	end)
end)

describe("layers", function()
	it("match the floors", function()
		for floor = 1, WorldConfig.LAYER_COUNT do
			expect(WorldConfig.layerOfY(WorldConfig.floorY(floor))).toBe(floor)
			expect(WorldConfig.layerOfY(WorldConfig.floorY(floor) + 41)).toBe(floor)
		end
	end)

	it("stay in range above the Top Level and below the pool", function()
		expect(WorldConfig.layerOfY(500)).toBe(1)
		expect(WorldConfig.layerOfY(WorldConfig.POOL_Y - 100)).toBe(WorldConfig.LAYER_COUNT)
	end)

	it("each have a palette", function()
		expect(#LayerPalettes).toBe(WorldConfig.LAYER_COUNT)
		for _, palette in LayerPalettes do
			for _, colour in
				{ palette.rock, palette.wall, palette.floor, palette.glow, palette.accent, palette.accent2 }
			do
				expect(string.match(colour, "^#%x%x%x%x%x%x$")).toBe(colour)
			end
		end
	end)
end)

describe("fixed features", function()
	it("know which cells they cover", function()
		expect(WorldConfig.inRect(WorldConfig.CORE, 10, 22)).toBe(true)
		expect(WorldConfig.inRect(WorldConfig.CORE, 13, 23)).toBe(true)
		expect(WorldConfig.inRect(WorldConfig.CORE, 14, 23)).toBe(false)
		expect(WorldConfig.inRect(WorldConfig.LIFT_PAD, 1, 21)).toBe(false)
	end)

	it("find a rectangle's middle", function()
		expect({ WorldConfig.rectCentre(WorldConfig.CORE) }).toEqual({ 11.5, 22.5 })
	end)
end)
