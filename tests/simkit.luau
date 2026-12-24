--!strict
-- Helpers for the simulation's tests.

local Grid = require("../src/shared/sim/Grid")
local Placement = require("../src/shared/sim/Placement")
local Sim = require("../src/shared/sim/Sim")
local Types = require("../src/shared/sim/Types")

local N, E, S, W = 0, 1, 2, 3

local simkit = { N = N, E = E, S = S, W = W }

export type Extra = { floor: number?, tier: number?, config: number?, filter: string?, paused: boolean? }

export type Rng = (least: number, most: number) -> number

-- Content for tests: every kind of building, nodes only where a test asks for them, and items that are easy to tell
-- apart.
function simkit.content(nodes: { Types.NodeDef }?, floors: number?): Types.Content
	local lanes: { Types.TierDef } = { { speed = 24 }, { speed = 48 }, { speed = 96 } }
	local speeds: { Types.TierDef } = { { speed = 1 }, { speed = 2 }, { speed = 4 } }
	local floorDefs: { Types.FloorDef } = {}
	for floor = 1, floors or 3 do
		floorDefs[floor] = {
			nodes = if floor == 1 then nodes or {} else {},
			blocked = { { x = 0, z = 22, width = 2, depth = 2 } },
		}
	end
	return {
		items = {
			{ id = "ore", layer = 1, kind = "ore", value = 2 },
			{ id = "coal", layer = 1, kind = "ore", value = 3 },
			{ id = "bar", layer = 1, kind = "part", value = 8 },
			{ id = "alloy", layer = 1, kind = "product", value = 40 },
			{ id = "geode", layer = 1, kind = "geode", value = 5 },
			{ id = "gem_a", layer = 1, kind = "gem", value = 10 },
			{ id = "gem_b", layer = 1, kind = "gem", value = 100 },
			{ id = "bolt", layer = 1, kind = "fuel", value = 4 },
		},
		variants = {
			{ id = "none", multiplier = 1 },
			{ id = "shiny", multiplier = 10 },
			{ id = "golden", multiplier = 50 },
		},
		buildings = {
			{ id = "belt", kind = "belt", width = 1, depth = 1, tiers = lanes, cost = 0 },
			{ id = "splitter", kind = "splitter", width = 1, depth = 1, tiers = lanes, cost = 0 },
			{ id = "sorter", kind = "sorter", width = 1, depth = 1, tiers = lanes, cost = 0 },
			{ id = "bridge", kind = "bridge", width = 1, depth = 1, tiers = lanes, cost = 0 },
			{ id = "lift", kind = "lift", width = 1, depth = 1, tiers = lanes, cost = 0 },
			{ id = "tube_in", kind = "tube_in", width = 1, depth = 1, tiers = lanes, cost = 0 },
			{ id = "tube_out", kind = "tube_out", width = 1, depth = 1, tiers = lanes, cost = 0 },
			{
				id = "drill",
				kind = "drill",
				width = 2,
				depth = 2,
				tiers = { { period = 20 }, { period = 10 }, { period = 5 } },
				cost = 0,
			},
			{
				id = "forge",
				kind = "machine",
				width = 2,
				depth = 2,
				tiers = speeds,
				cost = 0,
			},
			{
				id = "cracker",
				kind = "machine",
				width = 2,
				depth = 2,
				tiers = speeds,
				cost = 0,
			},
			{
				id = "assembler",
				kind = "machine",
				width = 3,
				depth = 3,
				tiers = speeds,
				cost = 0,
			},
			{ id = "portal", kind = "seller", width = 2, depth = 2, tiers = { {} }, cost = 0 },
			{
				id = "generator",
				kind = "generator",
				width = 2,
				depth = 2,
				tiers = { { boostPermille = 200 }, { boostPermille = 400 } },
				cost = 0,
			},
		},
		recipes = {
			{
				id = "bar",
				machine = "forge",
				inputs = { { item = "ore", count = 1 } },
				outputs = { { item = "bar", count = 1 } },
				ticks = 20,
			},
			{
				id = "alloy",
				machine = "assembler",
				inputs = { { item = "bar", count = 2 }, { item = "coal", count = 1 } },
				outputs = { { item = "alloy", count = 1 } },
				ticks = 20,
			},
			{
				id = "crack",
				machine = "cracker",
				inputs = { { item = "geode", count = 1 } },
				weighted = { { item = "gem_a", weight = 70 }, { item = "gem_b", weight = 30 } },
				ticks = 10,
			},
			-- Both start locked.
			{
				id = "bars",
				machine = "assembler",
				inputs = { { item = "ore", count = 1 }, { item = "bolt", count = 1 } },
				outputs = { { item = "bar", count = 2 } },
				ticks = 20,
				boosted = true,
			},
			{
				id = "alloys",
				machine = "assembler",
				inputs = { { item = "bar", count = 1 }, { item = "bolt", count = 1 } },
				outputs = { { item = "alloy", count = 3 } },
				ticks = 20,
				boosted = true,
			},
		},
		floors = floorDefs,
		core = { x = 10, z = 22, width = 4, depth = 2 },
		nodeSize = 2,
		powerBoostMaxPermille = 500,
		fuels = { coal = 50, bolt = 100 },
	}
end

-- One building, for a layout.
function simkit.put(typeId: string, x: number, z: number, rot: number, extra: Extra?): Types.LayoutBuilding
	local more: Extra = extra or { floor = 1 }
	return {
		typeId = typeId,
		floor = more.floor or 1,
		x = x,
		z = z,
		rot = rot,
		tier = more.tier,
		config = more.config,
		filter = more.filter,
		paused = more.paused,
	}
end

-- A straight run of belts, starting at (x, z).
function simkit.run(
	x: number,
	z: number,
	rot: number,
	length: number,
	floor: number?,
	tier: number?
): { Types.LayoutBuilding }
	local list = {}
	for i = 0, length - 1 do
		local entry = simkit.put("belt", x + Grid.DX[rot + 1] * i, z + Grid.DZ[rot + 1] * i, rot)
		entry.floor = floor or 1
		entry.tier = tier
		table.insert(list, entry)
	end
	return list
end

function simkit.join(...: { Types.LayoutBuilding }): { Types.LayoutBuilding }
	local all = {}
	for _, list in { ... } do
		for _, entry in list do
			table.insert(all, entry)
		end
	end
	return all
end

-- A world with one plot, called 1, with a layout on it. Errors if any of it doesn't fit.
function simkit.world(content: Types.Content, layout: { Types.LayoutBuilding }, seed: number?): Sim.World
	local world = Sim.new(content)
	world:addPlot(1, seed or 1)
	if #content.floors > 1 then
		world:apply(1, { kind = "UnlockFloor", floor = #content.floors })
	end
	world:apply(1, { kind = "LoadLayout", buildings = layout })
	world:step()
	for _, event in world:drainStats(1).events do
		if event.kind == "Rejected" then
			local at = event.command :: any
			error(`the layout doesn't fit: {at.typeId} at {at.x}, {at.z}: {event.reason}`, 2)
		end
	end
	return world
end

-- Every machine or generator on a plot that is refusing something it has no use for: a factory that can never work as
-- built. Each as "typeId on floor at x, z can't use item".
function simkit.refusing(world: Sim.World, plotId: any?): { string }
	local found = {}
	local plot = plotId or 1
	world:forEachBuilding(plot, function(building)
		local status, _, _, _, item = world:view(plot, building.id)
		local station = (world.plots[plot].byId[building.id] :: any).station
		if status == "WrongItem" or (station and station.refused ~= 0) then
			table.insert(found, `{building.typeId} on {building.floor} at {building.x}, {building.z} can't use {item}`)
		end
	end)
	table.sort(found)
	return found
end

-- The id of the building on a cell.
function simkit.id(world: Sim.World, x: number, z: number, floor: number?): number
	local building = world:buildingAt(1, floor or 1, x, z)
	assert(building, `nothing is at {x}, {z}`)
	return building.id
end

function simkit.steps(world: Sim.World, ticks: number)
	for _ = 1, ticks do
		world:step()
	end
end

-- All the variants of an item added up, from a Stats table.
function simkit.total(counts: Types.Counts, item: string): number
	local sum = 0
	for _, count in counts[item] or {} :: { [string]: number } do
		sum += count
	end
	return sum
end

-- Every item added up, from a Stats table.
function simkit.sum(counts: Types.Counts): number
	local sum = 0
	for item in counts do
		sum += simkit.total(counts, item)
	end
	return sum
end

-- How many of an item are riding lanes.
function simkit.riding(world: Sim.World, item: string?): number
	local count = 0
	world:forEachItem(1, nil, function(_, _, index)
		if item == nil or world:itemId(index) == item then
			count += 1
		end
	end)
	return count
end

-- How many of an item are waiting in machines, or being worked on, or waiting to leave one.
function simkit.held(world: Sim.World, item: string): { waiting: number, working: number, leaving: number }
	local held = { waiting = 0, working = 0, leaving = 0 }
	local index = world.catalog.itemIndex[item]
	for _, building in world.plots[1].byId do
		local station = building.station
		if station then
			held.waiting += station.inCount[index] or 0
			held.working += if station.recipe then station.recipe.need[index] or 0 else 0
			for i = 1, station.outN do
				if station.out[i] % 1024 == index then
					held.leaving += 1
				end
			end
		end
	end
	return held
end

-- A repeatable random number generator.
function simkit.rng(seed: number): Rng
	local state = seed
	return function(least, most)
		state = state * 16807 % 2147483647
		return least + state // 8 % (most - least + 1)
	end
end

local PARTS = {
	"belt",
	"belt",
	"belt",
	"belt",
	"belt",
	"belt",
	"splitter",
	"sorter",
	"bridge",
	"lift",
	"tube_in",
	"tube_out",
	"forge",
	"cracker",
}
local BIG_PARTS = { "assembler", "portal", "generator", "drill" }

-- A command to place something somewhere that it fits, if one is found.
function simkit.randomPlace(world: Sim.World, rng: Rng): Types.Command?
	local view = world:placement(1)
	for _ = 1, 20 do
		local typeId = if rng(1, 6) == 1 then BIG_PARTS[rng(1, #BIG_PARTS)] else PARTS[rng(1, #PARTS)]
		local floor, rot = rng(1, view.floors), rng(0, 3)
		local x, z = rng(0, 15), rng(8, 23)
		if typeId == "drill" then
			local nodes = world.catalog.content.floors[1].nodes
			local node = nodes[rng(1, #nodes)]
			floor, x, z = 1, node.x, node.z
		end
		local config = if typeId == "lift" then rng(0, 1) elseif typeId == "sorter" then rng(0, 4) else 0
		if typeId == "tube_in" or typeId == "tube_out" then
			config = rng(0, 2)
		end
		if Placement.canPlace(view, typeId, floor, x, z, rot, config) then
			return { kind = "Place", typeId = typeId, floor = floor, x = x, z = z, rot = rot, config = config }
		end
	end
	return nil
end

-- Checks what must hold after any tick. Returns a description of the first thing that doesn't.
function simkit.broken(world: Sim.World): string?
	local problem: string? = nil
	local plot = world.plots[1]
	for id, building in plot.byId do
		for _, lane in building.lanes do
			for k = 1, lane.n do
				local pos = lane.pos[k]
				if pos % 1 ~= 0 or pos < 0 or pos > lane.length then
					problem = `item {k} of lane {id} is at {pos}`
				elseif k > 1 and lane.pos[k - 1] - pos < Grid.SPACING then
					problem = `items {k - 1} and {k} of lane {id} are {lane.pos[k - 1] - pos} apart`
				end
			end
			if lane.n > lane.length // Grid.SPACING then
				problem = `lane {id} has {lane.n} items`
			end
		end
		local station = building.station
		if station then
			local kind = building.def.kind
			local room = if kind == "drill" then 1 else 2
			for _, recipe in station.recipes do
				room = math.max(room, recipe.room)
			end
			if station.outN > room then
				problem = `building {id} has {station.outN} items leaving`
			end
			if station.recipe and station.outN + station.recipe.outputCount > station.recipe.room then
				problem = `building {id} has no room for what it is making`
			end
			local total = 0
			for item, count in station.inCount do
				-- A generator holds two fuel items in all; a machine, some crafts' worth of what its recipes use.
				local cap = if kind == "generator" then 2 else station.caps[item] or 0
				total += count
				if count < 1 or count > cap then
					problem = `building {id} holds {count} of item {item}`
				end
			end
			if total ~= station.inN then
				problem = `building {id} counts {total} items but holds {station.inN}`
			end
			if station.work % 1 ~= 0 or station.work < 0 then
				problem = `building {id} has done {station.work} work`
			end
		end
	end
	return problem
end

return simkit
