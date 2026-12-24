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
	-- The one turn that a tube channel's launchers share.
	CHANNEL = 7,
	GENERATOR_CAPACITY = 2,
	-- How many channels tubes have.
	CHANNELS = 8,
	-- How long an item is inside a tube, in ticks.
	TUBE_TICKS = 10,
	-- How many crafts' worth of each input a machine holds.
	CRAFTS_HELD = 3,
}

-- Something that feeds a lane or station, and the entry it feeds it through.
export type Feeder = { port: number, node: Node }

-- One of the ways out of a splitter or station.
export type Exit = { target: Node, port: number }

-- What lanes, stations and tube channels have in common. `op` says which it is.
export type Node = {
	op: number,
	-- A channel has none.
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

	-- Drills. On a mixed vein, `step` is the place in the cycle of the next item.
	item: number,
	cycle: { number }?,
	step: number,
	nextVariant: number,

	-- Machines and generators: the items waiting, in the order they came, and how many there are of each.
	inN: number,
	inputs: { number },
	inCount: { [number]: number },
	-- How many different items are waiting.
	inTypes: number,
	-- The recipes it may use, boosted ones first, and how many of each item it holds at most: none of an item that none
	-- of them use. Shared by every machine of its type on the plot.
	recipes: { Catalog.Recipe },
	caps: { [number]: number },
	recipe: Catalog.Recipe?,
	lastRecipe: Catalog.Recipe?,
	-- The variant of the craft under way.
	variant: number,
	-- With a recipe that rolls what it makes, the item that the craft under way was rolled when it started. 0 for none, or
	-- while that isn't known: then `openRoll` is the number of the roll, which is 0 otherwise. See Step.settle.
	roll: number,
	openRoll: number,
	crafts: number,
	-- Not part of the state: an item it has no use for that was refused at its input this tick, or 0.
	refused: number,

	-- Generators. `boost` is what one adds to the plot's speed.
	burnLeft: number,
	burnTotal: number,
	boost: number,
}

-- Every tube on one channel. Launchers and catchers both take turns, starting after the one whose key (see
-- Model.laneKey) is here, or 0.
export type Channel = Node & {
	launchers: { Lane },
	catchers: { Lane },
	lastLauncher: number,
	lastCatcher: number,
}

export type Building = Types.BuildingInfo & {
	def: Catalog.Building,
	-- The key of its first cell.
	cell: number,
	lanes: { Lane },
	station: Station?,
}

-- A roll made before its tick's luck was known.
export type Open = { tick: number, number: number, station: Station, recipe: Catalog.Recipe }

export type Plot = {
	catalog: Catalog.Catalog,
	seed: number,
	tick: number,
	floors: number,
	speed: number,
	nextId: number,
	-- How many rolls (which gem a geode holds) have been made. Each is decided by this, the seed and the tick's luck, and
	-- never by which building makes it.
	rolls: number,
	-- The boosted recipes in use, by their position in the content.
	unlocked: { [number]: boolean },
	-- The recipes each type of machine may use, and how much of each item it holds, by its position in the content. See
	-- Station.recipes.
	recipes: { [number]: { Catalog.Recipe } },
	caps: { [number]: { [number]: number } },
	channels: { Channel },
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
	-- The machines with a recipe that is rolled.
	rollers: { Station },

	-- Not part of the state: what generators added to the speed on the last tick.
	power: number,

	-- Counted since the last drain.
	sold: { [number]: number },
	soldValue: number,
	produced: { [number]: number },
	events: { Types.Event },

	-- Not part of the state: the last number given to an item.
	lastUid: number,

	-- Not part of the state. See World.step. Whether rolls wait for luck, the luck of the tick under way, the last tick
	-- with a roll, the rolls that are still open, and whether a craft was finished without its roll being known.
	isLive: boolean,
	luck: number?,
	rolledAt: number,
	open: { Open },
	hasGuessed: boolean,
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
	local speed = building.def.tiers[building.tier].speed or 0
	local length = Grid.CELL_UNITS
	if isLift then
		length = Grid.LIFT_UNITS
	elseif kind == "tube_in" then
		length += speed * Model.TUBE_TICKS
	end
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
		length = length,

		speed = speed,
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
		cycle = if op == Model.DRILL and node then node.cycle else nil,
		step = 1,
		nextVariant = 1,
		inN = 0,
		inputs = {},
		inCount = {},
		inTypes = 0,
		recipes = plot.recipes[def.index] or {},
		caps = plot.caps[def.index] or {},
		recipe = nil,
		lastRecipe = nil,
		variant = 1,
		roll = 0,
		openRoll = 0,
		crafts = 0,
		refused = 0,
		burnLeft = 0,
		burnTotal = 0,
		boost = 0,
	} :: any
end

local function newChannel(): Channel
	return {
		op = Model.CHANNEL,
		feeders = {},
		contested = false,
		last = 0,
		target = nil,
		port = 0,
		exits = {},
		exitCount = 0,
		exitLast = 0,
		turn = 0,
		waiting = 0,

		launchers = {},
		catchers = {},
		lastLauncher = 0,
		lastCatcher = 0,
	} :: any
end

-- Where a lane is, as one number. Rises by floor, then z, then x.
function Model.laneKey(lane: Lane): number
	return lane.floor * Grid.CELLS + lane.building.cell
end

-- Works out which recipes each machine may use, and how many of each item it holds: three crafts' worth, of the recipe
-- that needs most. Each input has room of its own, so a pile of one never keeps out another.
local function listRecipes(plot: Plot)
	for index, def in plot.catalog.buildings do
		local list, caps = plot.recipes[index], plot.caps[index]
		if list == nil then
			list, caps = {}, {}
			plot.recipes[index] = list
			plot.caps[index] = caps
		end
		table.clear(list)
		table.clear(caps)
		for _, boosted in { true, false } do
			for _, recipe in def.recipes do
				if recipe.boosted == boosted and (not boosted or plot.unlocked[recipe.index]) then
					table.insert(list, recipe)
					for _, input in recipe.inputs do
						caps[input.item] = math.max(caps[input.item] or 0, Model.CRAFTS_HELD * input.count)
					end
				end
			end
		end
	end
end

-- Lets machines use a boosted recipe.
function Model.unlockRecipe(plot: Plot, recipe: Catalog.Recipe)
	plot.unlocked[recipe.index] = true
	listRecipes(plot)
end

-- A Tube Launcher's lane at its building's tier, which sets its length, with the items it had.
local function retiered(building: Building, lane: Lane): Lane
	local fresh = Model.newLane(building, lane.slot, lane.dir)
	fresh.last = lane.last
	fresh.exitLast = lane.exitLast
	fresh.n = lane.n
	fresh.pos = lane.pos
	fresh.dat = lane.dat
	fresh.uid = lane.uid
	return fresh
end

-- Sets what depends on a building's tier.
function Model.applyTier(plot: Plot, building: Building)
	local tier = building.def.tiers[building.tier]
	for slot, lane in building.lanes do
		local speed = tier.speed or 0
		if building.def.kind == "tube_in" and lane.speed ~= speed then
			building.lanes[slot] = retiered(building, lane)
			plot.dirty = true
		else
			lane.speed = speed
		end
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
		station.boost = tier.boostPermille or 0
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
		paused = false,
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

function Model.newPlot(catalog: Catalog.Catalog, seed: number, isLive: boolean?): Plot
	local plot: Plot = {
		catalog = catalog,
		seed = seed,
		tick = 0,
		floors = 0,
		speed = 1000,
		nextId = 1,
		rolls = 0,
		unlocked = {},
		recipes = {},
		caps = {},
		channels = {},
		grid = {},
		byId = {},
		queue = {},
		dirty = true,
		list = {},
		order = {},
		lanesByFloor = {},
		generators = {},
		rollers = {},
		power = 0,
		sold = {},
		soldValue = 0,
		produced = {},
		events = {},
		lastUid = 0,
		isLive = isLive == true,
		luck = nil,
		rolledAt = 0,
		open = {},
		hasGuessed = false,
	}
	for index = 1, Model.CHANNELS do
		plot.channels[index] = newChannel()
	end
	listRecipes(plot)
	Model.openFloors(plot, 1)
	return plot
end

-- Empties every lane and buffer and stops all work. Keeps what each drill rolls next, where it is in a mixed vein's
-- cycle and how many rolls the plot has made, so clearing can't replay them.
function Model.clearItems(plot: Plot)
	for _, channel in plot.channels do
		channel.lastLauncher = 0
		channel.lastCatcher = 0
	end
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
			station.roll = 0
			station.openRoll = 0
			station.burnLeft = 0
		end
	end
end

-- The run of belts that a building's lanes belong to: every lane joined to them, ahead or behind, through bends, bridges
-- and lifts. A run stops at anything that isn't a plain lane: machines, sellers, splitters, sorters and tubes. A
-- splitter or sorter is a run of its own. The plot's links must be up to date. In the order found, which only depends
-- on the layout.
local function isPlain(node: Node): boolean
	local kind = node.op == Model.LANE and node.building.def.kind
	return kind ~= false and kind ~= "tube_in" and kind ~= "tube_out"
end

function Model.run(building: Building): { Lane }
	local found: { Lane } = {}
	local seen: { [Lane]: boolean } = {}
	local function add(lane: Lane)
		if not seen[lane] then
			seen[lane] = true
			table.insert(found, lane)
		end
	end
	for _, lane in building.lanes do
		add(lane)
	end
	if #found == 0 or not isPlain(found[1]) then
		return found
	end
	local at = 1
	while at <= #found do
		local lane = found[at]
		at += 1
		local ahead = lane.target
		if ahead and isPlain(ahead) then
			add(ahead :: any)
		end
		for _, feeder in lane.feeders do
			if isPlain(feeder.node) then
				add(feeder.node :: any)
			end
		end
	end
	return found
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
