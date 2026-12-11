--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Content = require("../../src/shared/content/Content")
local Scenery = require("../../src/shared/Scenery")
local WorldConfig = require("../../src/shared/WorldConfig")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Box = { x0: number, x1: number, y0: number, y1: number, z0: number, z1: number }

local SIZE = WorldConfig.FLOOR_SIZE

local function emptyBox(): Box
	return {
		x0 = math.huge,
		x1 = -math.huge,
		y0 = math.huge,
		y1 = -math.huge,
		z0 = math.huge,
		z1 = -math.huge,
	}
end

local function stretch(box: Box, x: number, y: number, z: number)
	box.x0, box.x1 = math.min(box.x0, x), math.max(box.x1, x)
	box.y0, box.y1 = math.min(box.y0, y), math.max(box.y1, y)
	box.z0, box.z1 = math.min(box.z0, z), math.max(box.z1, z)
end

local bounds: { [string]: Box } = {}

-- The box around a model, from its origin.
local function boundsOf(name: string): Box
	local known = bounds[name]
	if known then
		return known
	end
	local model: any = serde.decode("json", fs.readFile(`assets/models/{name}.model.json`))
	local box = emptyBox()
	for _, part in model.children do
		local at, size = part.properties.CFrame, part.properties.Size
		for _, side in { -0.5, 0.5 } do
			stretch(box, at[1] + size[1] * side, at[2] + size[2] * side, at[3] + size[3] * side)
		end
	end
	bounds[name] = box
	return box
end

-- The box around a piece where it stands.
local function boxOf(piece: Scenery.Piece): Box
	local model = boundsOf(piece.model)
	local box = emptyBox()
	local cos, sin = math.cos(piece.yaw), math.sin(piece.yaw)
	for _, x in { model.x0 * piece.scaleX, model.x1 * piece.scaleX } do
		for _, z in { model.z0 * piece.scaleZ, model.z1 * piece.scaleZ } do
			for _, y in { model.y0 * piece.scaleY, model.y1 * piece.scaleY } do
				stretch(box, piece.x + x * cos + z * sin, piece.y + y, piece.z - x * sin + z * cos)
			end
		end
	end
	return box
end

local function forEachFloor(visit: (plot: number, floor: number) -> ())
	for plot = 1, WorldConfig.PLOT_COUNT do
		for floor = 1, WorldConfig.LAYER_COUNT do
			visit(plot, floor)
		end
	end
end

local function check(what: string, plot: number, floor: number, pieces: { Scenery.Piece }, lastZ: number)
	for _, piece in pieces do
		local box = boxOf(piece)
		local function fail(problem: string)
			error(string.format("plot %d floor %d: %s %s %s", plot, floor, what, piece.model, problem))
		end
		if box.x0 < SIZE and box.x1 > 0 and box.z0 < SIZE and box.z1 > 0 then
			fail(
				string.format("is over the build grid: x %.1f to %.1f, z %.1f to %.1f", box.x0, box.x1, box.z0, box.z1)
			)
		end
		if box.z1 > lastZ then
			fail(string.format("sticks out to z %.1f", box.z1))
		end
		if box.y1 > WorldConfig.FLOOR_HEIGHT or box.y0 < -WorldConfig.SLAB_THICKNESS then
			fail("isn't between its floor and the one above")
		end
	end
end

describe("the caves", function()
	it("keep the build grid and the public ledges clear", function()
		forEachFloor(function(plot, floor)
			check("the wall", plot, floor, Scenery.walls(plot, floor), SIZE)
			check("the prop", plot, floor, Scenery.props(plot, floor), SIZE)
		end)
	end)

	it("have sealed floors that stop short of the public ledges", function()
		forEachFloor(function(plot, floor)
			for _, piece in Scenery.seal(plot, floor) do
				expect(boxOf(piece).z1 < SIZE).toBe(true)
			end
		end)
	end)

	it("stand on their floor or hang from its ceiling", function()
		forEachFloor(function(plot, floor)
			for _, piece in Scenery.props(plot, floor) do
				if piece.model == "stalactites" then
					expect(piece.y > Scenery.CEILING).toBe(true)
				elseif piece.model ~= "shaft_lantern" and piece.model ~= "glowcap_shelf" then
					expect(piece.y).toBe(0)
				end
			end
		end)
	end)

	it("wall off the whole height between floors", function()
		for _, piece in Scenery.walls(1, 1) do
			local box = boxOf(piece)
			expect(box.y0).toBeCloseTo(0)
			expect(box.y1).toBeCloseTo(Scenery.CEILING)
		end
	end)

	it("dress layers 4 to 6 with their own props, clear of the nodes and the lift pad", function()
		local cell = WorldConfig.CELL
		local heroes = { "magma_falls", "storm_rod", "star_shards" }
		for floor = 4, 6 do
			local keepOut = {}
			for _, node in Content.floors[floor].nodes do
				table.insert(keepOut, { x = node.x, z = node.z, width = Content.nodeSize, depth = Content.nodeSize })
			end
			local pad = WorldConfig.LIFT_PAD
			table.insert(keepOut, { x = pad.x0, z = pad.z0, width = pad.x1 - pad.x0 + 1, depth = pad.z1 - pad.z0 + 1 })
			for plot = 1, WorldConfig.PLOT_COUNT do
				local own = 0
				for _, piece in Scenery.props(plot, floor) do
					if string.find(piece.model, heroes[floor - 3], 1, true) == 1 then
						own += 1
					end
					local box = boxOf(piece)
					for _, rect in keepOut do
						local clear = box.x1 <= rect.x * cell
							or box.x0 >= (rect.x + rect.width) * cell
							or box.z1 <= rect.z * cell
							or box.z0 >= (rect.z + rect.depth) * cell
						expect(`{piece.model} {clear}`).toBe(`{piece.model} true`)
					end
				end
				expect(own).toBe(7)
			end
		end
	end)

	it("come out the same every time", function()
		forEachFloor(function(plot, floor)
			expect(Scenery.props(plot, floor)).toEqual(Scenery.props(plot, floor))
			expect(Scenery.walls(plot, floor)).toEqual(Scenery.walls(plot, floor))
		end)
	end)

	it("differ from plot to plot", function()
		expect(Scenery.props(1, 1)[5].x ~= Scenery.props(3, 1)[5].x).toBe(true)
	end)
end)

describe("the shaft's corners", function()
	it("have nothing in reach of anyone on the ledges", function()
		for layer = 1, WorldConfig.LAYER_COUNT do
			for index = 1, WorldConfig.PLOT_COUNT do
				for _, piece in Scenery.corner(layer, index) do
					expect(boxOf(piece).y0 > 9).toBe(true)
				end
			end
		end
	end)
end)
