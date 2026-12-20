--!strict

local Content = require("../../../src/shared/content/Content")
local LanePath = require("../../../src/client/factory/LanePath")
local Layout = require("../../../src/client/factory/Layout")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local N, E, S, W = 0, 1, 2, 3
local DX = { 0, 1, 0, -1 }
local DZ = { -1, 0, 1, 0 }

local kinds: { [string]: string } = { core = "seller" }
for _, def in Content.buildings do
	kinds[def.id] = def.kind
end

type Entry = { any }

-- A world with a few buildings, each { typeId, x, z, rot, config?, floor? }.
local function plotWith(entries: { Entry }): (Sim.World, Layout.View)
	local world = Sim.new(Content)
	world:addPlot(1, 0)
	world:apply(1, { kind = "UnlockFloor", floor = 2 })
	for _, entry in entries do
		world:apply(1, {
			kind = "Place",
			typeId = entry[1],
			floor = entry[6] or 1,
			x = entry[2],
			z = entry[3],
			rot = entry[4],
			config = entry[5],
		})
	end
	world:step()
	for _, event in world:drainStats(1).events do
		if event.kind == "Rejected" then
			error(`could not place something: {event.reason}`)
		end
	end
	return world,
		{
			at = function(floor, x, z)
				return world:buildingAt(1, floor, x, z)
			end,
			kinds = kinds,
			crossing = function(bridge)
				return world:crossing(1, bridge.id)
			end,
		}
end

-- How the building on a cell of floor 1 is drawn.
local function lookAt(entries: { Entry }, x: number, z: number): Layout.Look
	local _, view = plotWith(entries)
	return Layout.look(view, view.at(1, x, z) :: any)
end

local function at(x: number, z: number, dir: number, steps: number?): (number, number)
	local count = steps or 1
	return x + DX[dir + 1] * count, z + DZ[dir + 1] * count
end

-- A belt beside (12, 12), on one side of it and pointing at it.
local function feeder(side: number): Entry
	local x, z = at(12, 12, side)
	return { "belt", x, z, (side + 2) % 4 }
end

describe("belts", function()
	it("are straight when fed from behind or not at all", function()
		for rot = 0, 3 do
			expect(lookAt({ { "belt", 12, 12, rot } }, 12, 12).bend).toBe("straight")
			local look = lookAt({ { "belt", 12, 12, rot }, feeder((rot + 2) % 4) }, 12, 12)
			expect(look.bend).toBe("straight")
			expect(look.turn).toBe(rot)
		end
	end)

	it("bend when fed from one side only", function()
		for rot = 0, 3 do
			local left = lookAt({ { "belt", 12, 12, rot }, feeder((rot + 3) % 4) }, 12, 12)
			expect(left.bend).toBe("left")
			-- The model goes in at its back and out of its left, so its left has to be the way the belt points.
			expect((left.turn + 3) % 4).toBe(rot)
			local right = lookAt({ { "belt", 12, 12, rot }, feeder((rot + 1) % 4) }, 12, 12)
			expect(right.bend).toBe("right")
			expect((right.turn + 1) % 4).toBe(rot)
		end
	end)

	it("are straight when fed from several sides", function()
		for rot = 0, 3 do
			local back, left, right = (rot + 2) % 4, (rot + 3) % 4, (rot + 1) % 4
			for _, sides in { { left, right }, { back, left }, { back, right }, { back, left, right } } do
				local entries: { Entry } = { { "belt", 12, 12, rot } }
				for _, side in sides do
					table.insert(entries, feeder(side))
				end
				expect(lookAt(entries, 12, 12).bend).toBe("straight")
			end
		end
	end)

	it("ignore neighbours that point elsewhere", function()
		expect(lookAt({ { "belt", 12, 12, N }, { "belt", 11, 12, N } }, 12, 12).bend).toBe("straight")
		expect(lookAt({ { "belt", 12, 12, N }, { "belt", 12, 13, E }, { "belt", 11, 12, E } }, 12, 12).bend).toBe(
			"left"
		)
	end)

	it("bend for whatever else feeds them", function()
		-- A drill on the node at (11, 17), pointing east, feeds the belt beside its front.
		expect(lookAt({ { "drill", 11, 17, E }, { "belt", 13, 17, S } }, 13, 17).bend).toBe("right")
		expect(lookAt({ { "drill", 11, 17, S }, { "belt", 13, 17, S } }, 13, 17).bend).toBe("straight")
		expect(lookAt({ { "forge", 8, 8, E }, { "belt", 10, 9, N } }, 10, 9).bend).toBe("left")
		expect(lookAt({ { "splitter", 8, 8, N }, { "belt", 9, 8, N } }, 9, 8).bend).toBe("left")
		-- A lift up to floor 1 from floor 2.
		expect(lookAt({ { "lift", 8, 8, E, 1, 2 }, { "belt", 9, 8, N } }, 9, 8).bend).toBe("left")
		expect(lookAt({ { "lift", 8, 8, E }, { "belt", 9, 8, N } }, 9, 8).bend).toBe("straight")
	end)
end)

describe("bridges", function()
	it("have the upper lane going to the left of the lower one", function()
		for rot = 0, 3 do
			for _, cross in { (rot + 1) % 4, (rot + 3) % 4 } do
				-- A belt into the crossing lane, so that it's clear which way it goes.
				local x, z = at(12, 12, (cross + 2) % 4)
				local _, view = plotWith({ { "bridge", 12, 12, rot }, { "belt", x, z, cross } })
				local bridge: any = view.at(1, 12, 12)
				local upper, lower = Layout.upperDir(view, bridge), Layout.bridgeTurn(view, bridge)
				expect((lower + 3) % 4).toBe(upper)
				expect(upper == rot or upper == cross).toBe(true)
				expect(lower == rot or lower == cross).toBe(true)
			end
		end
	end)

	it("have slopes on the belts either side of the upper lane only", function()
		-- West to east along rot, and south to north across it: north is to the left of east, so it's the upper lane.
		local entries: { Entry } = {
			{ "bridge", 12, 12, E },
			{ "belt", 11, 12, E },
			{ "belt", 13, 12, E },
			{ "belt", 12, 13, N },
			{ "belt", 12, 11, N },
		}
		expect(lookAt(entries, 11, 12).up).toBe(false)
		expect(lookAt(entries, 13, 12).downFrom).toEqual({})
		expect(lookAt(entries, 12, 13).up).toBe(true)
		expect(lookAt(entries, 12, 11).downFrom).toEqual({ S })
	end)
end)

describe("route", function()
	-- Collects the routes of every item on a plot after a while.
	local function routes(entries: { Entry }, ticks: number): { [string]: LanePath.Route }
		local world, view = plotWith(entries)
		for _ = 1, ticks do
			world:step()
		end
		local found = {}
		world:forEachItem(1, nil, function(lane, _, _, _, _, side)
			found[`{lane.x} {lane.z}`] = Layout.route(view, lane, side)
		end)
		return found
	end

	it("joins up from cell to cell", function()
		local entries: { Entry } = {
			{ "drill", 11, 17, W },
			{ "belt", 10, 17, N },
			{ "belt", 10, 16, N },
			{ "belt", 10, 15, E },
			{ "bridge", 11, 15, E },
			{ "belt", 12, 15, E },
			{ "belt", 13, 15, S },
			{ "belt", 13, 16, S },
		}
		local found = routes(entries, 300)
		local cells = { { 10, 17 }, { 10, 16 }, { 10, 15 }, { 11, 15 }, { 12, 15 }, { 13, 15 }, { 13, 16 } }
		local lastX, lastY, lastZ
		for _, cell in cells do
			local route = found[`{cell[1]} {cell[2]}`]
			local points = LanePath.points(route)
			local first, last = points[1], points[#points]
			if lastX then
				expect(cell[1] * 4 + first.x).toBeCloseTo(lastX, 1e-4)
				expect(first.y).toBeCloseTo(lastY, 1e-4)
				expect(cell[2] * 4 + first.z).toBeCloseTo(lastZ, 1e-4)
			end
			lastX, lastY, lastZ = cell[1] * 4 + last.x, last.y, cell[2] * 4 + last.z
		end
		expect(found["10 15"].kind).toBe("bend")
		expect(found["13 16"].kind).toBe("straight")
	end)

	it("tells merges from bends", function()
		local found = routes({
			{ "drill", 11, 17, S },
			{ "belt", 11, 19, E },
			{ "belt", 12, 19, E },
			{ "belt", 13, 19, E },
		}, 200)
		expect(found["12 19"].kind).toBe("straight")
		local merge = routes({
			{ "drill", 11, 17, S },
			{ "belt", 11, 19, S },
			{ "belt", 11, 20, E },
			{ "belt", 10, 20, E },
		}, 60)
		expect(merge["11 20"].kind).toBe("merge")
	end)

	it("follows lifts to the floor they go to", function()
		local world, view = plotWith({ { "lift", 8, 8, E }, { "lift", 10, 8, E, 1, 2 } })
		for _, case in { { x = 8, floor = 1, drop = 1 }, { x = 10, floor = 2, drop = -1 } } do
			local lane: Layout.Lane = (world:buildingAt(1, case.floor, case.x, 8) :: any).lanes[1]
			local route = Layout.route(view, lane, W)
			expect(route.kind).toBe("lift")
			expect(route.drop).toBe(case.drop)
		end
	end)

	it("knows what is inside a machine", function()
		local world, view = plotWith({
			{ "drill", 11, 17, S },
			{ "belt", 11, 19, S },
			{ "forge", 11, 20, E },
			{ "belt", 13, 20, E },
			{ "belt", 14, 20, W },
		})
		local function lane(x: number, z: number): Layout.Lane
			return (world:buildingAt(1, 1, x, z) :: any).lanes[1]
		end
		expect(Layout.startsInside(view, lane(11, 19), N)).toBe(true)
		expect(Layout.endsInside(view, lane(11, 19))).toBe(true)
		expect(Layout.startsInside(view, lane(13, 20), W)).toBe(true)
		expect(Layout.endsInside(view, lane(13, 20))).toBe(false)
		expect(Layout.startsInside(view, lane(14, 20), E)).toBe(false)
	end)
end)

describe("roller mouths", function()
	it("takes fuel on the front too and never draws a Generator as a feeder", function()
		for rot = 0, 3 do
			local world, view = plotWith({ { "generator", 12, 12, rot }, { "belt", 12, 11, S } })
			local lane = (world:buildingAt(1, 1, 12, 11) :: any).lanes[1]
			expect(Layout.endsInside(view, lane)).toBe(true)
			expect(Layout.startsInside(view, lane, S)).toBe(false)
			expect(Layout.sends(view, view.at(1, 12, 12), 1, rot)).toBe(false)
		end
	end)

	it("lights the hopper facing a Tube Catcher", function()
		local _, view = plotWith({ { "tube_out", 12, 11, S }, { "forge", 12, 12, S } })
		view.openings = function()
			return { { x = 0, z = 0, dir = N, way = "in" } }
		end
		local fed = Layout.fed(view, view.at(1, 12, 12) :: Layout.Building)
		expect(fed and fed["0,0,0"]).toBe(true)
	end)
end)

describe("spare ways out", function()
	-- A forge facing north has two ways out along its north edge.
	local OUTS: { Layout.Opening } = {
		{ x = 0, z = 0, dir = N, way = "out" },
		{ x = 1, z = 0, dir = N, way = "out" },
	}

	it("counts a way out as used only where something takes from it", function()
		local _, view = plotWith({ { "forge", 12, 12, N }, { "belt", 12, 11, N } })
		view.openings = function()
			return OUTS
		end
		local sent, key = Layout.sent(view, view.at(1, 12, 12) :: Layout.Building)
		expect(sent and sent["0,0,0"]).toBe(true)
		expect(sent and sent["1,0,0"]).toBe(nil)
		expect(key).toBe("s0,0,0")
	end)

	it("does not count a belt that points back into it", function()
		local _, view = plotWith({ { "forge", 12, 12, N }, { "belt", 13, 11, S } })
		view.openings = function()
			return OUTS
		end
		local sent = Layout.sent(view, view.at(1, 12, 12) :: Layout.Building)
		expect(sent and sent["1,0,0"]).toBe(nil)
	end)

	it("counts a belt that runs past it across its front", function()
		local _, view = plotWith({ { "forge", 12, 12, N }, { "belt", 13, 11, E } })
		view.openings = function()
			return OUTS
		end
		local sent = Layout.sent(view, view.at(1, 12, 12) :: Layout.Building)
		expect(sent and sent["1,0,0"]).toBe(true)
	end)

	it("knows nothing without the openings, so every way out counts as used", function()
		local _, view = plotWith({ { "forge", 12, 12, N } })
		local sent = Layout.sent(view, view.at(1, 12, 12) :: Layout.Building)
		expect(sent).toBe(nil)
	end)

	it("puts what is used in the look's key, so the model is drawn again when it changes", function()
		local _, alone = plotWith({ { "forge", 12, 12, N } })
		local _, joined = plotWith({ { "forge", 12, 12, N }, { "belt", 12, 11, N } })
		alone.openings = function()
			return OUTS
		end
		joined.openings = alone.openings
		local a = Layout.look(alone, alone.at(1, 12, 12) :: any)
		local b = Layout.look(joined, joined.at(1, 12, 12) :: any)
		expect(a.key == b.key).toBe(false)
	end)
end)

describe("around", function()
	it("visits a footprint and the cells next to it, but not the corners", function()
		local seen: { string } = {}
		Layout.around(5, 6, 2, 1, function(x, z)
			table.insert(seen, `{x} {z}`)
		end)
		table.sort(seen)
		expect(seen).toEqual({ "4 6", "5 5", "5 6", "5 7", "6 5", "6 6", "6 7", "7 6" })
	end)
end)

-- Uses every type, so that a new one with a kind this doesn't know about shows up here.
it("can look at every building", function()
	for _, def: Types.BuildingDef in Content.buildings do
		local entry: Entry = if def.kind == "drill" then { def.id, 11, 17, S } else { def.id, 4, 4, S }
		local look = lookAt({ entry }, entry[2], entry[3])
		expect(look.turn >= 0 and look.turn <= 3).toBe(true)
	end
end)

describe("belt joins", function()
	it("open the rail on the side something feeds in from", function()
		for rot = 0, 3 do
			local back, left, right = (rot + 2) % 4, (rot + 3) % 4, (rot + 1) % 4
			local run: { Entry } = { { "belt", 12, 12, rot }, feeder(back) }
			expect(lookAt(run, 12, 12).open).toBe(nil)
			local fromLeft = table.clone(run)
			table.insert(fromLeft, feeder(left))
			expect(lookAt(fromLeft, 12, 12).open).toBe("left")
			local fromRight = table.clone(run)
			table.insert(fromRight, feeder(right))
			expect(lookAt(fromRight, 12, 12).open).toBe("right")
			local fromBoth = table.clone(fromLeft)
			table.insert(fromBoth, feeder(right))
			expect(lookAt(fromBoth, 12, 12).open).toBe("both")
		end
	end)

	it("are drawn apart from closed belts", function()
		local closed = lookAt({ { "belt", 12, 12, N }, feeder(S) }, 12, 12)
		local open = lookAt({ { "belt", 12, 12, N }, feeder(S), feeder(W) }, 12, 12)
		expect(closed.key == open.key).toBe(false)
	end)

	it("leave a belt fed only from one side bent, not open", function()
		local look = lookAt({ { "belt", 12, 12, N }, feeder(W) }, 12, 12)
		expect(look.bend).toBe("left")
		expect(look.open).toBe(nil)
	end)

	it("stop the arrows at the side of a belt they feed into", function()
		-- A run going north, with a belt from the west pointing into its side.
		local _, view = plotWith({ { "belt", 12, 12, N }, { "belt", 12, 13, N }, { "belt", 11, 12, E } })
		local side: any = view.at(1, 11, 12)
		local main: any = view.at(1, 12, 13)
		local joined: any = view.at(1, 12, 12)
		expect(Layout.flowsOn(view, side)).toBe(false)
		expect(Layout.flowsOn(view, main)).toBe(true)
		expect(Layout.flowsIn(view, joined)).toBe(true)
		expect(Layout.flowsIn(view, main)).toBe(false)
	end)

	it("let the arrows run on round a bend", function()
		local _, view = plotWith({ { "belt", 12, 13, N }, { "belt", 12, 12, E } })
		local before: any = view.at(1, 12, 13)
		local bend: any = view.at(1, 12, 12)
		expect(Layout.flowsOn(view, before)).toBe(true)
		expect(Layout.flowsIn(view, bend)).toBe(true)
		expect(Layout.flowsOn(view, bend)).toBe(false)
	end)
end)
