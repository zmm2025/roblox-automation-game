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

-- Turns a point in a piece's own axes as the piece is turned: leaned back about x and hung upside down, then turned
-- about y.
local function turned(piece: Scenery.Piece, x: number, y: number, z: number): (number, number, number)
	if piece.roll then
		x, y = -x, -y
	end
	if piece.flip then
		y, z = -y, -z
	end
	local tilt = piece.tilt or 0
	y, z = y * math.cos(tilt) - z * math.sin(tilt), y * math.sin(tilt) + z * math.cos(tilt)
	local cos, sin = math.cos(piece.yaw), math.sin(piece.yaw)
	return x * cos + z * sin, y, -x * sin + z * cos
end

-- The box around a piece where it stands, as high as it floats.
local function boxOf(piece: Scenery.Piece): Box
	local model = boundsOf(piece.model)
	local box = emptyBox()
	for _, x in { model.x0 * piece.scaleX, model.x1 * piece.scaleX } do
		for _, z in { model.z0 * piece.scaleZ, model.z1 * piece.scaleZ } do
			for _, y in { model.y0 * piece.scaleY, model.y1 * piece.scaleY } do
				local dx, dy, dz = turned(piece, x, y, z)
				for _, float in { -(piece.bob or 0), piece.bob or 0 } do
					stretch(box, piece.x + dx, piece.y + dy + float, piece.z + dz)
				end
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

	it("stand on their floor, hang from its ceiling or float in between", function()
		forEachFloor(function(plot, floor)
			for _, piece in Scenery.props(plot, floor) do
				local box = boxOf(piece)
				if piece.flip or table.find({ "hanging_vines", "storm_bolt" }, piece.model) then
					-- What hangs reaches up into the rock and stays over the heads of the players.
					expect(`{piece.model} {box.y1 >= Scenery.CEILING}`).toBe(`{piece.model} true`)
					expect(`{piece.model} {box.y0 > 6}`).toBe(`{piece.model} true`)
				elseif piece.bob or piece.model == "star_ring" or piece.model == "glowcap_shelf" then
					expect(`{piece.model} {box.y0 > 3}`).toBe(`{piece.model} true`)
				elseif piece.model == "shaft_lantern" then
					-- Under a frame's lintel, clear of anyone walking under it.
					expect(box.y0 > 4.5).toBe(true)
				elseif piece.model == "stalactites" then
					expect(piece.y > Scenery.CEILING).toBe(true)
				else
					expect(`{piece.model} {piece.y}`).toBe(`{piece.model} 0`)
				end
			end
		end)
	end)

	it("hang every lantern from a frame", function()
		forEachFloor(function(plot, floor)
			local frames, lanterns = {}, {}
			for _, piece in Scenery.props(plot, floor) do
				if piece.model == "mine_frame" then
					table.insert(frames, piece)
				elseif piece.model == "shaft_lantern" then
					table.insert(lanterns, piece)
				end
			end
			expect(#lanterns).toBe(#frames)
			for _, lantern in lanterns do
				local nearest = math.huge
				for _, frame in frames do
					nearest = math.min(nearest, math.sqrt((frame.x - lantern.x) ^ 2 + (frame.z - lantern.z) ^ 2))
				end
				expect(nearest < 1).toBe(true)
			end
		end)
	end)

	it("dress each layer its own way", function()
		-- The models only one layer has, and those every layer has.
		local seen: { [string]: { [number]: boolean } } = {}
		for floor = 1, WorldConfig.LAYER_COUNT do
			for _, piece in Scenery.props(1, floor) do
				seen[piece.model] = seen[piece.model] or {}
				seen[piece.model][floor] = true
			end
		end
		local own = {
			"mine_frame",
			"hanging_vines",
			"prism_arch",
			"basalt_columns",
			"vault_rib",
			"star_ring",
		}
		for floor, model in own do
			local layers = {}
			local on: { [number]: boolean } = seen[model] or {}
			for layer in on do
				table.insert(layers, layer)
			end
			expect(`{model} {table.concat(layers, ",")}`).toBe(`{model} {floor}`)
		end
		-- And what lies on each floor is different too.
		local kinds = {}
		for floor = 1, WorldConfig.LAYER_COUNT do
			local trim = Scenery.trim(1, floor)
			expect(#trim > 0).toBe(true)
			kinds[`{trim[1].shape} {trim[1].material}`] = true
		end
		local count = 0
		for _ in kinds do
			count += 1
		end
		expect(count).toBe(WorldConfig.LAYER_COUNT)
	end)

	it("lay the gallery's floor outside the build grid, and low", function()
		forEachFloor(function(plot, floor)
			for _, trim in Scenery.trim(plot, floor) do
				if floor == 2 then
					expect(trim.shape).toBe("moss")
				end
				-- Its corners, as turned.
				local cos, sin = math.cos(trim.yaw), math.sin(trim.yaw)
				local box = emptyBox()
				for _, x in { -trim.sizeX / 2, trim.sizeX / 2 } do
					for _, z in { -trim.sizeZ / 2, trim.sizeZ / 2 } do
						stretch(box, trim.x + x * cos + z * sin, trim.y, trim.z - x * sin + z * cos)
					end
				end
				local over = box.x0 < SIZE and box.x1 > 0 and box.z0 < SIZE and box.z1 > 0
				expect(`{floor} {trim.shape} {trim.x} {trim.z} over the grid {over}`).toBe(
					`{floor} {trim.shape} {trim.x} {trim.z} over the grid false`
				)
				expect(trim.y + trim.sizeY / 2 <= 0.35).toBe(true)
			end
		end)
	end)

	it("lay a flat pattern of its own over each layer's build grid", function()
		local seen = {}
		forEachFloor(function(plot, floor)
			local list = Scenery.ground(plot, floor)
			expect(#list > 0).toBe(true)
			for _, trim in list do
				expect(trim.y + trim.sizeY / 2 <= 0.07).toBe(true)
				local inside = trim.x >= 0 and trim.x <= SIZE and trim.z >= 0 and trim.z <= SIZE
				expect(`{floor} {trim.x} {trim.z} inside {inside}`).toBe(`{floor} {trim.x} {trim.z} inside true`)
			end
			if plot == 1 then
				seen[`{#list} {list[1].shape} {list[1].material}`] = true
			end
		end)
		local kinds = 0
		for _ in seen do
			kinds += 1
		end
		expect(kinds).toBe(WorldConfig.LAYER_COUNT)
	end)

	it("lay nothing wholly within the cells of the Core or the lift pad, and nothing twice", function()
		local cell = WorldConfig.CELL
		forEachFloor(function(plot, floor)
			local places: { [string]: boolean } = {}
			for _, trim in Scenery.ground(plot, floor) do
				local cos, sin = math.cos(trim.yaw), math.sin(trim.yaw)
				local box = emptyBox()
				for _, x in { -trim.sizeX / 2, trim.sizeX / 2 } do
					for _, z in { -trim.sizeZ / 2, trim.sizeZ / 2 } do
						stretch(box, trim.x + x * cos + z * sin, trim.y, trim.z - x * sin + z * cos)
					end
				end
				for _, rect in { WorldConfig.CORE, WorldConfig.LIFT_PAD } do
					local hidden = box.x0 >= rect.x0 * cell
						and box.x1 <= (rect.x1 + 1) * cell
						and box.z0 >= rect.z0 * cell
						and box.z1 <= (rect.z1 + 1) * cell
					expect(`{floor} {trim.x} {trim.z} hidden {hidden}`).toBe(`{floor} {trim.x} {trim.z} hidden false`)
				end
				local place = string.format(
					"%s %.2f %.2f %.2f %.2f %.2f",
					trim.shape,
					trim.x,
					trim.z,
					trim.sizeX,
					trim.sizeZ,
					trim.yaw
				)
				expect(`{floor} {place} twice {places[place] == true}`).toBe(`{floor} {place} twice false`)
				places[place] = true
			end
		end)
	end)

	it("deck layer 5 in a few great plates, riveted, with hazard stripes", function()
		local plates, rivets, stripes = 0, 0, 0
		for _, trim in Scenery.ground(1, 5) do
			if trim.material == "DiamondPlate" then
				plates += 1
				-- Far bigger than the build grid's cells or layer 1's flagstones.
				expect(trim.sizeX > 40 and trim.sizeZ > 40).toBe(true)
			elseif trim.shape == "cylinder" then
				rivets += 1
			elseif trim.yaw ~= 0 then
				stripes += 1
			end
		end
		expect(plates).toBe(4)
		expect(rivets >= 4 * plates).toBe(true)
		expect(stripes >= 20).toBe(true)
	end)

	it("hang lightning from layer 5's roof, with no clouds", function()
		forEachFloor(function(plot, floor)
			for _, piece in Scenery.props(plot, floor) do
				expect(piece.model).never.toBe("storm_cloud")
			end
		end)
		for index = 1, 4 do
			for _, piece in Scenery.corner(5, index) do
				expect(piece.model).never.toBe("storm_cloud")
			end
		end
	end)

	it("turn layer 6's two halos on different axes, so they never line up into one ring", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			local normals = {}
			for _, piece in Scenery.props(plot, 6) do
				if piece.model == "star_ring" then
					-- The ring lies flat in its own axes, so its own up is the way it faces.
					table.insert(normals, { turned(piece, 0, 1, 0) })
				end
			end
			expect(#normals).toBe(2)
			local a, b = normals[1], normals[2]
			local dot = math.abs(a[1] * b[1] + a[2] * b[2] + a[3] * b[3])
			-- More than 30 degrees apart, from any side.
			expect(dot < math.cos(math.rad(30))).toBe(true)
		end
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
				-- Layer 4 has a great lava fall as well, and layer 6 a great star and a field of shards.
				expect(own).toBe(({ 7, 6, 16 })[floor - 3])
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
