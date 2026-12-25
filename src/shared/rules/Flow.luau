--!strict
--!native
--!optimize 2
-- What a plot's factory earns once it runs steadily, worked out rather than played, so that a rebuild can tell whether a
-- step helps. It is an estimate: goods move as smooth flows, and what backs up slows whatever feeds it.

local Catalog = require("../sim/Catalog")
local Grid = require("../sim/Grid")
local Links = require("../sim/Links")
local Model = require("../sim/Model")
local Placement = require("../sim/Placement")

-- How many times the flows of a line are worked out, each from the last: enough for what backs up at the end of it to
-- slow the drills at its start. One that has only changed takes fewer, as it carries on from how it was. The last ones
-- are averaged.
local FIRST_ROUNDS, ROUNDS, COUNTED = 80, 25, 5
-- They stop sooner once what is earned changes by no more than this share.
local STEADY = 0.002
-- Less than this share getting through is none at all.
local LEAST = 0.05
-- The plot's speed is rounded to this many thousandths.
local SPEED_STEP = 25

-- Items a tick, by item.
type Rates = { [number]: number }

-- A way from one node to the next, along any number of belts.
type Edge = {
	-- Nil for a way that goes nowhere.
	to: Node?,
	-- The most items a tick its belts carry, and what the last round found that it takes at all.
	cap: number,
	room: number,
	flow: Rates,
	total: number,
	-- The share of its flow that gets through.
	passes: number,
	belts: { Model.Building },
}

-- Anything but a plain belt: where goods are made, used, sold, split or joined.
type Node = {
	what: Model.Node,
	turn: number,
	into: { Edge },
	-- By the number of the way out, counting the front as 1.
	out: { [number]: Edge },
	outs: number,
	supply: Rates,
	-- The share it takes of each item that it is offered.
	takes: Rates,
	-- Of what it makes or passes on.
	made: Rates,
	-- Of that, what gets through.
	gone: Rates,
	passes: number,
	-- Another node of its line, or itself. See Flow.lineOf.
	with: Node,
	isKnown: boolean,
}

-- Nodes that goods go between, and so what one of them does can matter to the others. The Core Drill and the Cash Portals
-- take all they are given, so they join nothing.
export type Line = {
	nodes: { Node },
	-- What is on it, in order, as one number each. See `describe`.
	parts: { number },
	-- The places of its buildings. See Flow.spot.
	spots: { number },
	hasDrill: boolean,
	hasPower: boolean,
	earned: number,
	speed: number,
	-- The places of the drills and machines that are stuck.
	stuck: { [number]: boolean },
}

local Flow = {}
Flow.__index = Flow

export type Flow = typeof(setmetatable(
	{} :: {
		-- A copy of the plot, for Placement and to try things on.
		plot: Model.Plot,
		nextId: number,
		now: Mark,
		-- Every line worked out so far, by its parts and the plot's speed.
		memory: { [string]: Line },
		-- How much work that was: one for each node in each round.
		effort: number,
		pause: () -> (),
	},
	Flow
))

-- How things stood when the flows were last worked out.
export type Mark = {
	lines: { Line },
	-- What each building there is on: its node, or its belt's way.
	nodes: { [number]: Node },
	edges: { [number]: Edge },
	speed: number,
	earned: number,
}

-- Lines before and after a change that have a building in common, and what the change did to them.
export type Change = { was: number, now: number, gotStuck: boolean }

type Building = {
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number?,
	config: number?,
	paused: boolean?,
}

-- A copy of what is on a plot. `recipes` has the boosted recipes unlocked, by id. A building's id is what it is on the
-- plot. `pause` is called every few milliseconds of working something out, and may yield.
function Flow.new(view: Placement.View, recipes: { [string]: boolean }?, pause: (() -> ())?): Flow
	local plot = Model.newPlot(view.catalog, 0)
	Model.openFloors(plot, view.floors)
	for id in recipes or {} :: { [string]: boolean } do
		local recipe = view.catalog.recipeById[id]
		if recipe and recipe.boosted then
			Model.unlockRecipe(plot, recipe)
		end
	end
	local self = setmetatable({
		plot = plot,
		-- Past any number the plot itself has given out.
		nextId = 1_000_000,
		now = { lines = {}, nodes = {}, edges = {}, speed = 0, earned = 0 },
		memory = {},
		effort = 0,
		pause = pause or function() end,
	}, Flow)
	for floor = 1, view.floors do
		local cells = view.grid[floor]
		for key = 1, Grid.CELLS do
			local there = cells[key]
			local isNew = there and there.typeId ~= view.catalog.core.id and plot.byId[there.id] == nil
			if isNew then
				self:add(there, there.id)
			end
		end
	end
	return self
end

-- Puts a building on the copy. The caller has checked that it fits. Returns its id.
function Flow.add(self: Flow, building: Building, id: number?): number
	local plot = self.plot
	local number = id or self.nextId
	if id == nil then
		self.nextId += 1
	end
	local def = plot.catalog.byId[building.typeId]
	local config = building.config or 0
	if (def.kind == "tube_in" or def.kind == "tube_out") and config == 0 then
		config = 1
	end
	local tier = math.min(building.tier or 1, #def.tiers)
	local placed = Model.add(plot, number, def, building.floor, building.x, building.z, building.rot, tier, config)
	placed.paused = building.paused == true
	return number
end

function Flow.remove(self: Flow, id: number)
	local plot = self.plot
	Model.unsettle(plot, plot.byId[id])
	plot.byId[id] = nil
end

function Flow.setTier(self: Flow, id: number, tier: number)
	local building = self.plot.byId[id]
	building.tier = tier
	Model.applyTier(self.plot, building)
end

function Flow.configure(self: Flow, id: number, config: number)
	local building = self.plot.byId[id]
	Model.unsettle(self.plot, building)
	building.config = config
	Model.settle(self.plot, building)
end

-- Links ------------------------------------------------------------------------------------------------------------

-- The place of a building, as one number.
function Flow.spot(floor: number, x: number, z: number): number
	return floor * Grid.CELLS + Grid.cell(x, z)
end

local function spotOf(building: Model.Building): number
	return building.floor * Grid.CELLS + building.cell
end

-- A node's own number: a belt has one for each of its lanes, and a tube channel has no place.
local function keyOf(what: Model.Node): number
	if what.op == Model.CHANNEL then
		local lane = (what :: any).launchers[1] or (what :: any).catchers[1]
		return -lane.building.config
	end
	return spotOf(what.building) + if what.op == Model.LANE then 1e6 * (what :: any).slot else 0
end

-- All that matters about a building, as one number.
local function describe(building: Model.Building): number
	local number = spotOf(building) * 4 + building.rot
	number = (number * 8 + building.tier) * 256 + building.config
	return (number * 64 + building.def.index) * 2 + if building.paused then 1 else 0
end

-- The node that stands for the whole line of one.
local function lineOf(node: Node): Node
	while node.with ~= node do
		node.with = node.with.with
		node = node.with
	end
	return node
end

local function join(a: Node, b: Node)
	lineOf(a).with = lineOf(b)
end

-- Joins the nodes up, over the belts between them. Each starts from how it was before.
local function connect(self: Flow): { Line }
	local plot = self.plot
	if plot.dirty then
		Links.rebuild(plot)
	end
	local nodes: { Node } = {}
	local before = self.now.nodes
	local byWhat: { [Model.Node]: Node } = {}

	local function nodeOf(what: Model.Node, outs: number): Node
		local node = byWhat[what]
		if node == nil then
			local old: Node? = before[keyOf(what)]
			if old and old.what.op ~= what.op then
				old = nil
			end
			node = {
				what = what,
				turn = what.turn,
				into = {},
				out = {},
				outs = outs,
				supply = {},
				takes = if old then table.clone(old.takes) else {},
				made = {},
				gone = {},
				passes = if old then old.passes else 1,
				with = nil :: any,
				isKnown = old ~= nil,
			}
			node.with = node
			byWhat[what] = node
			table.insert(nodes, node)
		end
		return node
	end

	-- Follows a way out along plain belts, up to what it ends in.
	local function follow(from: Node, index: number, first: Model.Node?, cap: number, onto: Model.Building?)
		local old = if from.isKnown then before[keyOf(from.what)].out[index] else nil
		local belts: { Model.Building } = {}
		local edge: Edge = {
			to = nil,
			cap = cap,
			room = if old then old.room else math.huge,
			flow = {},
			total = 0,
			passes = 1,
			belts = belts,
		}
		if onto then
			table.insert(belts, onto)
		end
		local at: Model.Node? = first
		while at do
			if at.op ~= Model.LANE or at.contested then
				edge.to = nodeOf(at, at.exitCount)
				break
			end
			local lane: Model.Lane = at :: any
			table.insert(belts, lane.building)
			edge.cap = math.min(edge.cap, lane.speed / Grid.SPACING)
			if lane.typeId == "tube_in" then
				local channel = plot.channels[lane.building.config] :: any
				edge.to = nodeOf(channel, #channel.catchers)
				break
			end
			at = lane.target
		end
		from.out[index] = edge
		local to = edge.to
		if to then
			table.insert(to.into, edge)
			if to.what.op ~= Model.SELLER then
				join(from, to)
			end
		end
	end

	local power: Node? = nil
	for _, building in plot.list do
		local station = building.station
		if station and station.op ~= Model.SELLER then
			local node = nodeOf(station :: any, station.exitCount)
			if station.op == Model.GENERATOR then
				-- Generators add up, so they count as one line.
				join(node, power or node)
				power = node
			end
		end
	end
	-- The list grows as ways lead to more of them.
	local index = 1
	while index <= #nodes do
		local node = nodes[index]
		index += 1
		local what = node.what
		if what.op == Model.LANE then
			-- Belts that join.
			local lane: Model.Lane = what :: any
			node.outs = 1
			follow(node, 1, lane.target, lane.speed / Grid.SPACING, lane.building)
		elseif what.op == Model.CHANNEL then
			for number, catcher in (what :: any).catchers do
				follow(node, number, catcher, math.huge)
			end
		else
			for number = 1, what.exitCount do
				local exit = what.exits[number]
				follow(node, number, if exit then exit.target else nil, math.huge)
			end
		end
	end

	local lines: { Line } = {}
	local byNode: { [Node]: Line } = {}
	for _, node in nodes do
		local op = node.what.op
		if op == Model.SELLER then
			continue
		end
		local root = lineOf(node)
		local line = byNode[root]
		if line == nil then
			line = {
				nodes = {},
				parts = {},
				spots = {},
				hasDrill = false,
				hasPower = false,
				earned = 0,
				speed = 0,
				stuck = {},
			}
			byNode[root] = line
			table.insert(lines, line)
		end
		table.insert(line.nodes, node)
		line.hasDrill = line.hasDrill or op == Model.DRILL
		line.hasPower = line.hasPower or op == Model.GENERATOR
		if op ~= Model.CHANNEL then
			table.insert(line.parts, describe(node.what.building))
			table.insert(line.spots, spotOf(node.what.building))
		end
		for _, edge in node.out do
			for _, belt in edge.belts do
				table.insert(line.parts, describe(belt))
				table.insert(line.spots, spotOf(belt))
			end
			if edge.to and edge.to.what.op == Model.SELLER then
				table.insert(line.parts, -spotOf(edge.to.what.building))
			end
		end
	end
	return lines
end

-- Flows ------------------------------------------------------------------------------------------------------------

-- Whether an item may go out of a way of something. See Step.exitAllowed. Only plain items are counted, so one that sorts
-- out variants sends everything to its sides.
local function mayLeave(node: Node, number: number, item: number): boolean
	local what = node.what
	if what.op ~= Model.SPLITTER or what.building.def.kind ~= "sorter" or what.building.config == 0 then
		return true
	end
	return (item == what.building.config) == (number == 1)
end

-- The two lowest shares taken of the items in a flow: an item that waits holds up the ones behind it.
local function lowest(flow: Rates, takes: Rates): (number, number, number)
	local least, second, which = 1, 1, 0
	for item in flow do
		local share = takes[item] or 1
		if which == 0 or share < least then
			least, second, which = share, if which == 0 then 1 else least, item
		elseif share < second then
			second = share
		end
	end
	return least, second, which
end

-- Shares what a node makes or passes on between its ways out: evenly, but no more to each than it has been taking.
local function share(node: Node)
	for _, edge in node.out do
		table.clear(edge.flow)
		edge.total = 0
	end
	if node.outs == 1 then
		local edge = node.out[1]
		if edge then
			for item, amount in node.made do
				edge.flow[item] = amount
				edge.total += amount
			end
		end
		return
	end
	for item, amount in node.made do
		local open: { Edge } = {}
		for number = 1, node.outs do
			local edge = node.out[number]
			if edge and mayLeave(node, number, item) then
				table.insert(open, edge)
			end
		end
		local left = amount
		local all = open
		while #open > 0 and left > 0 do
			local even = left / #open
			local more: { Edge } = {}
			local given = 0
			for _, edge in open do
				local room = math.max(edge.room - edge.total, 0)
				local part = math.min(even, room)
				edge.flow[item] = (edge.flow[item] or 0) + part
				edge.total += part
				given += part
				if part == even then
					table.insert(more, edge)
				end
			end
			left -= given
			if #more == #open then
				break
			end
			open = more
		end
		if left > 1e-9 then
			-- All of them are full. What is over still counts as offered, to see that it is refused.
			for _, edge in all do
				edge.flow[item] = (edge.flow[item] or 0) + left / #all
				edge.total += left / #all
			end
		end
	end
end

-- What a machine makes of what it is offered, and the share of each thing that it uses up.
local function work(node: Node, speed: number)
	local machine: Model.Station = node.what :: any
	local left = table.clone(node.supply)
	local used: Rates = {}
	local time = if machine.building.paused then 0 else 1
	table.clear(node.made)
	for _, recipe in machine.recipes do
		local crafts = time * speed * machine.mult / recipe.goal
		for _, input in recipe.inputs do
			crafts = math.min(crafts, (left[input.item] or 0) / input.count)
		end
		if crafts <= 0 then
			continue
		end
		time -= crafts * recipe.goal / (speed * machine.mult)
		for _, input in recipe.inputs do
			left[input.item] -= crafts * input.count
			used[input.item] = (used[input.item] or 0) + crafts * input.count
		end
		for _, item in recipe.outputs do
			node.made[item] = (node.made[item] or 0) + crafts
		end
		local below = 0
		for _, roll in recipe.rolls or {} :: { { item: number, below: number } } do
			node.made[roll.item] = (node.made[roll.item] or 0) + crafts * (roll.below - below) / recipe.rollTotal
			below = roll.below
		end
	end
	for item, amount in node.supply do
		local takes = if amount > 0 then math.min(1, (used[item] or 0) * node.passes / amount) else 1
		node.takes[item] = ((node.takes[item] or 1) + takes) / 2
	end
end

-- One round of a line: the goods from the drills down, and then what backs up from the Core up. Returns what is earned a
-- tick, and the plot's speed with the power there is.
local function round(plot: Model.Plot, line: Line, speed: number): (number, number)
	local catalog = plot.catalog
	local earned, power = 0, 0
	for _, node in line.nodes do
		local what = node.what
		local op = what.op
		local supply = node.supply
		table.clear(supply)
		for _, edge in node.into do
			local least, second, which = 1, 1, 0
			if op ~= Model.LANE and op ~= Model.CHANNEL then
				least, second, which = lowest(edge.flow, node.takes)
			end
			for item, amount in edge.flow do
				supply[item] = (supply[item] or 0) + amount * (if item == which then second else least)
			end
		end

		if op == Model.DRILL then
			local drill: Model.Station = what :: any
			table.clear(node.made)
			if not drill.building.paused and drill.goal > 0 then
				local cycle: { number } = drill.cycle or { drill.item }
				for _, item in cycle do
					node.made[item] = (node.made[item] or 0) + speed / drill.goal / #cycle
				end
			end
			share(node)
		elseif op == Model.MACHINE then
			work(node, speed)
			share(node)
		elseif op == Model.GENERATOR then
			local generator: Model.Station = what :: any
			local fuels = generator.building.def.fuels
			local wanted = if generator.building.paused then 0 else 1
			for item, amount in supply do
				local burns = fuels[item]
				local used = if burns and wanted > 0 then math.min(amount, wanted / burns) else 0
				wanted -= used * (burns or 0)
				power += used * (burns or 0) * generator.boost
				node.takes[item] = if amount > 0 then used / amount else 1
			end
		else
			table.clear(node.made)
			for item, amount in supply do
				node.made[item] = amount
			end
			share(node)
		end
	end

	for index = #line.nodes, 1, -1 do
		local node = line.nodes[index]
		local gone = node.gone
		table.clear(gone)
		for _, edge in node.out do
			local passes = 0
			local to = edge.to
			if to then
				local isSold = to.what.op == Model.SELLER
				passes = if isSold then 1 else lowest(edge.flow, to.takes)
				if edge.total > edge.cap then
					passes = math.min(passes, edge.cap / edge.total)
				end
				if isSold then
					for item, amount in edge.flow do
						earned += amount * (catalog.values[item + Catalog.VARIANT] or 0)
					end
				end
			end
			edge.passes = passes
			if passes < 0.98 and edge.total > 0 then
				edge.room = passes * edge.total
			else
				edge.room = math.max(edge.room, edge.total) * 1.2
			end
			for item, amount in edge.flow do
				gone[item] = (gone[item] or 0) + amount * passes
			end
		end
		local op = node.what.op
		local least = 1
		for item, amount in node.made do
			local passes = if amount > 0 then math.min(1, (gone[item] or 0) / amount) else 1
			least = math.min(least, passes)
			if op == Model.SPLITTER then
				node.takes[item] = ((node.takes[item] or 1) + passes) / 2
			end
		end
		node.passes = (node.passes + least) / 2
		if op == Model.LANE or op == Model.CHANNEL then
			for item in node.made do
				node.takes[item] = node.passes
			end
		end
	end
	local boost = math.min(power, catalog.content.powerBoostMaxPermille)
	return earned, 1000 + boost
end

-- Whether what a drill or machine digs, or is offered, gets nowhere. One that is offered nothing isn't stuck.
local function isStuck(node: Node): boolean
	local op = node.what.op
	if op == Model.DRILL then
		return node.passes < LEAST
	elseif op == Model.MACHINE then
		for item, amount in node.supply do
			if amount > 1e-6 and node.takes[item] < LEAST then
				return true
			end
		end
	end
	return false
end

-- Works out a line, unless it has been before. `speed` is what it runs at, or starts from if it makes the power.
local function run(self: Flow, line: Line, speed: number): Line
	line.speed = speed
	if not line.hasDrill then
		return line
	end
	local key = `{speed} {table.concat(line.parts, " ")}`
	local old = self.memory[key]
	if old then
		return old
	end
	self.memory[key] = line
	local known = 0
	for _, node in line.nodes do
		known += if node.isKnown then 1 else 0
	end
	-- What feeds comes before what it feeds.
	table.sort(line.nodes, function(a, b)
		return a.turn > b.turn
	end)
	local rounds = if known * 2 > #line.nodes then ROUNDS else FIRST_ROUNDS
	local total, before = 0, -1
	for number = 1, rounds do
		local earned, now = round(self.plot, line, speed)
		if line.hasPower then
			speed = now
		end
		total += earned
		if number % COUNTED == 0 then
			line.earned = total / COUNTED
			total = 0
			self.effort += COUNTED * #line.nodes
			self.pause()
			if math.abs(line.earned - before) <= line.earned * STEADY then
				break
			end
			before = line.earned
		end
	end
	-- So that a line isn't worked out again for next to nothing.
	line.speed = math.round(speed / SPEED_STEP) * SPEED_STEP
	for _, node in line.nodes do
		if isStuck(node) then
			line.stuck[spotOf(node.what.building)] = true
		end
	end
	return line
end

-- Works out the flows of what is on the copy now. Returns the cash it earns a tick.
function Flow.solve(self: Flow): number
	self.pause()
	local lines = connect(self)
	self.pause()
	local speed = 1000
	for index, line in lines do
		if line.hasPower then
			lines[index] = run(self, line, speed)
			speed = lines[index].speed
			break
		end
	end
	local now: Mark = { lines = lines, nodes = {}, edges = {}, speed = speed, earned = 0 }
	for index, line in lines do
		if not line.hasPower then
			line = run(self, line, speed)
			lines[index] = line
		end
		now.earned += line.earned
		for _, node in line.nodes do
			now.nodes[keyOf(node.what)] = node
			for _, edge in node.out do
				for _, belt in edge.belts do
					now.edges[spotOf(belt)] = edge
				end
			end
		end
	end
	self.now = now
	return now.earned
end

-- How the flows stand, so that what is worked out after a change that is taken back doesn't count.
function Flow.mark(self: Flow): Mark
	return self.now
end

function Flow.back(self: Flow, mark: Mark)
	self.now = mark
end

-- What has changed since a mark, by the places of the buildings that it matters to. Lines that a change joins or parts
-- count together, and so do all that changed when the plot's speed did.
function Flow.changes(self: Flow, mark: Mark): { [number]: Change }
	local changes: { [number]: Change } = {}
	local isBefore: { [Line]: boolean }, isNow: { [Line]: boolean } = {}, {}
	for _, line in mark.lines do
		isBefore[line] = true
	end
	for _, line in self.now.lines do
		isNow[line] = true
	end
	local all: Change? = if mark.speed ~= self.now.speed then { was = 0, now = 0, gotStuck = false } else nil
	local wasStuck: { [number]: boolean } = {}
	-- Which change each one turned out to be part of.
	local into: { [Change]: Change } = {}
	local function count(line: Line, isNew: boolean)
		local change: Change = all or { was = 0, now = 0, gotStuck = false }
		for _, spot in line.spots do
			local other: Change? = changes[spot]
			while other and into[other] do
				other = into[other]
			end
			if other and other ~= change then
				change.was += other.was
				change.now += other.now
				change.gotStuck = change.gotStuck or other.gotStuck
				into[other] = change
			end
			changes[spot] = change
		end
		if isNew then
			change.now += line.earned
			for spot in line.stuck do
				change.gotStuck = change.gotStuck or not wasStuck[spot]
			end
		else
			change.was += line.earned
			for spot in line.stuck do
				wasStuck[spot] = true
			end
		end
	end
	for _, line in mark.lines do
		if not isNow[line] then
			count(line, false)
		end
	end
	for _, line in self.now.lines do
		if not isBefore[line] then
			count(line, true)
		end
	end
	for spot, change in changes do
		while into[change] do
			change = into[change]
		end
		changes[spot] = change
	end
	return changes
end

-- Whether any of some belts backs up, or goes nowhere.
function Flow.backsUp(self: Flow, belts: { number }): boolean
	for _, id in belts do
		local edge = self.now.edges[spotOf(self.plot.byId[id])]
		if edge and edge.total > 0 and edge.passes < LEAST then
			return true
		end
	end
	return false
end

-- Whether anything goes along some belts.
function Flow.carries(self: Flow, belts: { number }): boolean
	for _, id in belts do
		local edge = self.now.edges[spotOf(self.plot.byId[id])]
		if edge and edge.total > 1e-6 then
			return true
		end
	end
	return false
end

return Flow
