--!strict
-- A plot's state, and how buildings enter and leave it.

local Catalog = require("./Catalog")
local Grid = require("./Grid")
local Placement = require("./Placement")
local Types = require("./Types")

local VARIANT, SIDE = Catalog.VARIANT, Catalog.SIDE

local Model = {
	-- What a lane or station does on its turn. Everything up to SPLITTER is a lane.
	LANE = 1,
	SPLITTER = 2,
	DRILL = 3,
	MACHINE = 4,
	GENERATOR = 5,
	SELLER = 6,
	-- What a machine's output buffer holds.
	OUTPUT_CAPACITY = 2,
	GENERATOR_CAPACITY = 2,
}

-- Something that feeds a lane or station, and the entry it feeds it through.
export type Feeder = { port: number, node: Node }

-- One of the ways out of a splitter or station.
export type Exit = { target: Node, port: number }

-- What lanes and stations have in common. `op` says which it is.
export type Node = {
	op: number,
	building: Building,

	-- As a target. Entries are numbered: a lane's by the side of the cell (1 to 4), a station's by cell and side.
	feeders: { Feeder },
	contested: boolean,
	-- The entry served last, or 0.
	last: number,

	-- As a feeder. A lane has one target.
	target: Node?,
	port: number,
	-- A splitter (front, left, right) or a station (along its front edge) has several, and takes turns between them.
	-- `exitLast` is the one used last, counting from 0.
	exits: { [number]: Exit? },
	exitCount: number,
	exitLast: number,

	-- The place in the tick's order. Targets come before their feeders.
	turn: number,
	-- Targets that have no turn yet.
	waiting: number,
}

export type Lane = Node & Types.LaneRef & {
	speed: number,
	-- The items, from the one nearest the exit. Only the first `n` entries count.
	n: number,
	pos: { number },
	-- Item + variant * Catalog.VARIANT + the side it came in from * Catalog.SIDE.
	dat: { number },
	uid: { number },
	-- The lane it feeds, if it feeds one.
	ahead: Lane?,
}

export type Boost = { permille: number, untilTick: number }

-- The working part of a drill, machine, generator or seller. Kinds are item + variant * Catalog.VARIANT.
export type Station = Node & {
	work: number,
	-- Work for one item. Machines use their recipe's.
	goal: number,
	mult: number,
	boosts: { Boost },

	-- The items waiting to leave. One made here gets its number, kept in `outUid`, once it leaves. Until then it has 0.
	outN: number,
	out: { number },
	outUid: { number },

	-- Drills.
	item: number,
	nextVariant: number,

	-- Machines and generators: the items waiting, in the order they came, and how many there are of each.
	inN: number,
	inputs: { number },
	inCount: { [number]: number },
	-- How many different items are waiting.
	inTypes: number,
	recipe: Catalog.Recipe?,
	lastRecipe: Catalog.Recipe?,
	-- The variant of the craft under way.
	variant: number,
	crafts: number,
	-- Something that fits no recipe is waiting to get in.
	wrong: boolean,
	-- Not part of the state: the items passed through so far.
	passed: number,

	-- Generators.
	burnLeft: number,
	burnTotal: number,
}

export type Building = Types.BuildingInfo & {
	def: Catalog.Building,
	-- The key of its first cell.
	cell: number,
	lanes: { Lane },
	station: Station?,
}

export type Plot = {
	catalog: Catalog.Catalog,
	seed: number,
	tick: number,
	floors: number,
	speed: number,
	nextId: number,
	-- By floor, then cell key: the building there, or false.
	grid: { { any } },
	byId: { [number]: Building },
	queue: { Types.Command },
	-- The layout changed, so the lists below are out of date.
	dirty: boolean,

	-- Made by Links.rebuild.
	list: { Building },
	order: { Node },
	lanesByFloor: { { Lane } },
	generators: { Station },
	demand: number,

	-- Counted since the last drain.
	sold: { [number]: number },
	soldValue: number,
	produced: { [number]: number },
	passed: { [number]: number },
	events: { Types.Event },

	-- Not part of the state: the last number given to an item.
	lastUid: number,
}

local function eachCell(building: Building, visit: (floor: number, key: number) -> ())
	local def = building.def
	local width, depth = Grid.size(def.width, def.depth, building.rot)
	for z = building.z, building.z + depth - 1 do
		for x = building.x, building.x + width - 1 do
			local key = Grid.cell(x, z)
			visit(building.floor, key)
			if def.kind == "lift" then
				visit(Placement.liftFloor(building.floor, building.config), key)
			end
		end
	end
end

function Model.newLane(building: Building, slot: number, dir: number): Lane
	local kind = building.def.kind
	local isLift = kind == "lift"
	local isSplitter = kind == "splitter" or kind == "sorter"
	return {
		op = if isSplitter then Model.SPLITTER else Model.LANE,
		building = building,
		feeders = {},
		contested = false,
		last = 0,
		target = nil,
		port = 0,
		exits = {},
		exitCount = if isSplitter then 3 else 0,
		exitLast = 2,
		turn = 0,
		waiting = 0,

		buildingId = building.id,
		typeId = building.typeId,
		slot = slot,
		floor = building.floor,
		x = building.x,
		z = building.z,
		dir = dir,
		exitFloor = if isLift then Placement.liftFloor(building.floor, building.config) else building.floor,
		length = if isLift then Grid.LIFT_UNITS else Grid.CELL_UNITS,

		speed = building.def.tiers[building.tier].speed or 0,
		n = 0,
		pos = {},
		dat = {},
		uid = {},
		ahead = nil,
	} :: any
end

local OP_BY_KIND: { [string]: number } = {
	drill = Model.DRILL,
	machine = Model.MACHINE,
	generator = Model.GENERATOR,
	seller = Model.SELLER,
}

local function newStation(plot: Plot, building: Building, op: number): Station
	local def = building.def
	local node = plot.catalog.floors[building.floor].nodes[building.cell]
	local exitCount = #Placement.outputs(def, building.x, building.z, building.rot)
	return {
		op = op,
		building = building,
		feeders = {},
		contested = false,
		last = 0,
		target = nil,
		port = 0,
		exits = {},
		exitCount = exitCount,
		exitLast = math.max(exitCount - 1, 0),
		turn = 0,
		waiting = 0,

		work = 0,
		goal = 0,
		mult = 1,
		boosts = {},
		outN = 0,
		out = {},
		outUid = {},
		item = if op == Model.DRILL and node then node.item else 0,
		nextVariant = 1,
		inN = 0,
		inputs = {},
		inCount = {},
		inTypes = 0,
		recipe = nil,
		lastRecipe = nil,
		variant = 1,
		crafts = 0,
		wrong = false,
		passed = 0,
		burnLeft = 0,
		burnTotal = 0,
	} :: any
end

-- Sets what depends on a building's tier.
function Model.applyTier(plot: Plot, building: Building)
	local tier = building.def.tiers[building.tier]
	for _, lane in building.lanes do
		lane.speed = tier.speed or 0
	end
	local station = building.station
	if station == nil then
		return
	elseif station.op == Model.DRILL then
		local node = plot.catalog.floors[building.floor].nodes[building.cell]
		local period = tier.period or 1
		if node and node.rich then
			period = (period + 1) // 2
		end
		station.goal = period * 1000
	else
		station.mult = tier.speed or 1
	end
end

-- Gives a building empty lanes or an idle station for the cells it is on, and puts it on the grid.
function Model.settle(plot: Plot, building: Building)
	local kind = building.def.kind
	local op = OP_BY_KIND[kind]
	building.cell = Grid.cell(building.x, building.z)
	building.lanes = {}
	building.station = nil
	if op then
		building.station = newStation(plot, building, op)
	else
		building.lanes[1] = Model.newLane(building, 1, building.rot)
		if kind == "bridge" then
			building.lanes[2] = Model.newLane(building, 2, (building.rot + 1) % 4)
		end
	end
	Model.applyTier(plot, building)
	eachCell(building, function(floor, key)
		plot.grid[floor][key] = building
	end)
	plot.dirty = true
end

-- Takes a building off the grid.
function Model.unsettle(plot: Plot, building: Building)
	eachCell(building, function(floor, key)
		plot.grid[floor][key] = false
	end)
	plot.dirty = true
end

-- Puts a new building on the plot. The caller has checked that it fits.
function Model.add(
	plot: Plot,
	id: number,
	def: Catalog.Building,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	config: number
): Building
	local building: Building = {
		id = id,
		typeId = def.id,
		floor = floor,
		x = x,
		z = z,
		rot = rot,
		tier = tier,
		config = config,
		def = def,
		cell = 0,
		lanes = {},
		station = nil,
	}
	plot.byId[id] = building
	Model.settle(plot, building)
	return building
end

-- Opens every floor down to `floor`, each with a Core.
function Model.openFloors(plot: Plot, floor: number)
	local core = plot.catalog.content.core
	for index = plot.floors + 1, floor do
		plot.grid[index] = table.create(Grid.CELLS, false :: any)
		plot.lanesByFloor[index] = {}
		plot.floors = index
		Model.add(plot, -index, plot.catalog.core, index, core.x, core.z, 0, 1, 0)
	end
end

function Model.newPlot(catalog: Catalog.Catalog, seed: number): Plot
	local plot: Plot = {
		catalog = catalog,
		seed = seed,
		tick = 0,
		floors = 0,
		speed = 1000,
		nextId = 1,
		grid = {},
		byId = {},
		queue = {},
		dirty = true,
		list = {},
		order = {},
		lanesByFloor = {},
		generators = {},
		demand = 0,
		sold = {},
		soldValue = 0,
		produced = {},
		passed = {},
		events = {},
		lastUid = 0,
	}
	Model.openFloors(plot, 1)
	return plot
end

-- Empties every lane and buffer and stops all work. Keeps what each drill rolls next and how far each machine's rolls
-- have got, so clearing can't replay them.
function Model.clearItems(plot: Plot)
	for _, building in plot.byId do
		for _, lane in building.lanes do
			lane.n = 0
			lane.last = 0
			lane.exitLast = 2
		end
		local station = building.station
		if station then
			station.last = 0
			station.exitLast = math.max(station.exitCount - 1, 0)
			station.work = 0
			station.outN = 0
			station.inN = 0
			table.clear(station.inCount)
			station.inTypes = 0
			station.recipe = nil
			station.lastRecipe = nil
			station.burnLeft = 0
		end
	end
end

-- Adds an item to what a machine or generator has waiting.
function Model.addInput(station: Station, kind: number)
	local item = kind % VARIANT
	local had = station.inCount[item] or 0
	if had == 0 then
		station.inTypes += 1
	end
	station.inCount[item] = had + 1
	station.inN += 1
	station.inputs[station.inN] = kind
end

-- Adds an item to what a station has waiting to leave.
function Model.addOutput(station: Station, kind: number, uid: number)
	local n = station.outN + 1
	station.outN = n
	station.out[n] = kind
	station.outUid[n] = uid
end

-- Adds an item behind a lane's others. Used when restoring a snapshot.
function Model.pushItem(plot: Plot, lane: Lane, pos: number, dat: number)
	local n = lane.n + 1
	plot.lastUid += 1
	lane.n = n
	lane.pos[n] = pos
	lane.dat[n] = dat
	lane.uid[n] = plot.lastUid
end

-- The same lane pointing the other way, with its items where they were.
function Model.reversed(lane: Lane): Lane
	local flipped = Model.newLane(lane.building, lane.slot, (lane.dir + 2) % 4)
	flipped.n = lane.n
	for k = 1, lane.n do
		local from = lane.n + 1 - k
		flipped.pos[k] = lane.length - lane.pos[from]
		flipped.dat[k] = lane.dat[from] % SIDE + lane.dir * SIDE
		flipped.uid[k] = lane.uid[from]
	end
	return flipped
end

return Model
