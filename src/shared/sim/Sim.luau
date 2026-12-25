--!strict
-- The factory simulation. See README.md beside this file.

local Catalog = require("./Catalog")
local Commands = require("./Commands")
local Grid = require("./Grid")
local Links = require("./Links")
local Model = require("./Model")
local Placement = require("./Placement")
local State = require("./State")
local Step = require("./Step")
local Types = require("./Types")

type Plot = Model.Plot
type PlotId = number | string

local VARIANT, SIDE = Catalog.VARIANT, Catalog.SIDE
local DEFAULT_RATE_TICKS = 6000

local World = {}
World.__index = World

export type World = typeof(setmetatable(
	{} :: {
		catalog: Catalog.Catalog,
		plots: { [PlotId]: Plot },
		isLive: boolean,
	},
	World
))

local Sim = {}

-- A world with no plots. In one that `isLive`, a plot's seed decides no rolls by itself: each tick has luck of its own.
-- See World.step.
function Sim.new(content: Types.Content, isLive: boolean?): World
	return setmetatable({
		catalog = Catalog.of(content),
		plots = {} :: { [PlotId]: Plot },
		isLive = isLive == true,
	}, World)
end

local function plotOf(world: World, plotId: PlotId): Plot
	local plot = world.plots[plotId]
	if plot == nil then
		error(`there is no plot {plotId}`, 3)
	end
	return plot
end

local function stepPlot(plot: Plot, luck: number?)
	plot.luck = luck
	if #plot.queue > 0 then
		Commands.run(plot)
	end
	if plot.dirty then
		Links.rebuild(plot)
	end
	Step.run(plot)
end

-- Plots -----------------------------------------------------------------------------------------------------------

function World.addPlot(self: World, plotId: PlotId, seed: number)
	assert(self.plots[plotId] == nil, "that plot already exists")
	self.plots[plotId] = Model.newPlot(self.catalog, seed // 1 % 2 ^ 32, self.isLive)
end

function World.removePlot(self: World, plotId: PlotId)
	self.plots[plotId] = nil
end

function World.apply(self: World, plotId: PlotId, command: Types.Command)
	table.insert(plotOf(self, plotId).queue, command)
end

-- Runs a tick on every plot. `luck` is the tick's own random number, any 32 bits, which with a plot's seed decides what
-- is rolled on it. Without it, the seed decides alone, except in a live world: there a roll stays open, and the plot goes
-- on without knowing what it came to until World.settle.
function World.step(self: World, luck: number?)
	for _, plot in self.plots do
		stepPlot(plot, luck)
	end
end

function World.stepPlot(self: World, plotId: PlotId, luck: number?)
	stepPlot(plotOf(self, plotId), luck)
end

-- Whether anything was rolled on the plot's last tick.
function World.hasRolled(self: World, plotId: PlotId): boolean
	local plot = plotOf(self, plotId)
	return plot.tick > 0 and plot.rolledAt == plot.tick
end

-- Tells a plot the luck of a tick that it ran without. `tick` is one of the plot's own.
function World.settle(self: World, plotId: PlotId, tick: number, luck: number)
	Step.settle(plotOf(self, plotId), tick, luck)
end

-- The plot's first tick with a roll that is still open, or nil.
function World.firstOpen(self: World, plotId: PlotId): number?
	return Step.firstOpen(plotOf(self, plotId))
end

-- Whether something could be made on the next tick whose roll is still open.
function World.needsLuck(self: World, plotId: PlotId): boolean
	return Step.needsLuck(plotOf(self, plotId))
end

-- Whether something will surely be rolled on the next tick that could be made on it too, so that it can't be run without
-- its own luck.
function World.needsNextLuck(self: World, plotId: PlotId): boolean
	return Step.rollsAndMakes(plotOf(self, plotId))
end

-- Whether anything was made whose roll was still open. It may be the wrong item.
function World.hasGuessed(self: World, plotId: PlotId): boolean
	return plotOf(self, plotId).hasGuessed
end

function World.tick(self: World, plotId: PlotId): number
	return plotOf(self, plotId).tick
end

function World.floors(self: World, plotId: PlotId): number
	return plotOf(self, plotId).floors
end

-- Saving ----------------------------------------------------------------------------------------------------------

-- Whether machines on a plot may use a recipe.
function World.hasRecipe(self: World, plotId: PlotId, recipeId: string): boolean
	local recipe = self.catalog.recipeById[recipeId]
	return recipe ~= nil and (not recipe.boosted or plotOf(self, plotId).unlocked[recipe.index] == true)
end

-- What generators added to a plot's speed on the last tick, and the most they could, in permille.
function World.power(self: World, plotId: PlotId): (number, number)
	return plotOf(self, plotId).power, self.catalog.content.powerBoostMaxPermille
end

-- The plot's speed for drills and machines, in permille, as SetSpeed last set it.
function World.speed(self: World, plotId: PlotId): number
	return plotOf(self, plotId).speed
end

function World.hash(self: World, plotId: PlotId): number
	return State.hash(plotOf(self, plotId))
end

function World.snapshot(self: World, plotId: PlotId): buffer
	return State.save(plotOf(self, plotId))
end

function World.restore(self: World, plotId: PlotId, snapshot: buffer)
	self.plots[plotId] = State.load(self.catalog, snapshot, self.isLive)
end

-- A plot's buildings, in the order they were placed.
function World.layout(self: World, plotId: PlotId): { Types.LayoutBuilding }
	local plot = plotOf(self, plotId)
	if plot.dirty then
		Links.rebuild(plot)
	end
	local items = self.catalog.content.items
	local layout: { Types.LayoutBuilding } = {}
	local list = table.clone(plot.list)
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	for _, building in list do
		local config = building.config
		local entry: Types.LayoutBuilding = {
			typeId = building.typeId,
			floor = building.floor,
			x = building.x,
			z = building.z,
			rot = building.rot,
			tier = building.tier,
			config = config,
		}
		if building.paused then
			entry.paused = true
		end
		if building.def.kind == "sorter" then
			if config == Catalog.ANY_VARIANT then
				entry.filter = Catalog.ANY_VARIANT_FILTER
			elseif items[config] then
				entry.filter = items[config].id
			end
		end
		table.insert(layout, entry)
	end
	return layout
end

-- Counters --------------------------------------------------------------------------------------------------------

local function byId(catalog: Catalog.Catalog, counts: { [number]: number }): Types.Counts
	local content = catalog.content
	local result: Types.Counts = {}
	for kind, count in counts do
		local item = content.items[kind % VARIANT].id
		local variants = result[item]
		if variants == nil then
			variants = {}
			result[item] = variants
		end
		variants[content.variants[kind // VARIANT].id] = count
	end
	return result
end

function World.drainStats(self: World, plotId: PlotId): Types.Stats
	local plot = plotOf(self, plotId)
	local stats: Types.Stats = {
		soldCount = byId(self.catalog, plot.sold),
		soldValue = plot.soldValue,
		produced = byId(self.catalog, plot.produced),
		events = plot.events,
	}
	table.clear(plot.sold)
	table.clear(plot.produced)
	plot.soldValue = 0
	plot.events = {}
	return stats
end

-- Views -----------------------------------------------------------------------------------------------------------

function World.itemId(self: World, item: number): string
	return self.catalog.content.items[item].id
end

function World.variantId(self: World, variant: number): string
	return self.catalog.content.variants[variant].id
end

function World.placement(self: World, plotId: PlotId): Placement.View
	return plotOf(self, plotId) :: any
end

function World.building(self: World, plotId: PlotId, id: number): Types.BuildingInfo?
	return plotOf(self, plotId).byId[id]
end

function World.buildingAt(self: World, plotId: PlotId, floor: number, x: number, z: number): Types.BuildingInfo?
	return Placement.at(plotOf(self, plotId) :: any, floor, x, z)
end

-- The item a Drill digs next, by id: on a mixed vein, the next in its cycle. Nil for anything else.
function World.digs(self: World, plotId: PlotId, id: number): string?
	local building = plotOf(self, plotId).byId[id]
	local station = building and building.station
	if station == nil or station.op ~= Model.DRILL then
		return nil
	end
	local cycle = station.cycle
	local item = if cycle then cycle[station.step] else station.item
	return World.itemId(self, item)
end

-- Whether the next item a Drill digs has been given a rare variant. False for anything else.
function World.hasVariantNext(self: World, plotId: PlotId, id: number): boolean
	local building = plotOf(self, plotId).byId[id]
	local station = building and building.station
	return station ~= nil and station.op == Model.DRILL and station.nextVariant > 1
end

-- The recipe a machine is making, or made last, by id. Nil for anything else, and for a machine that has made nothing
-- yet. Only for showing: nothing in the simulation depends on it.
function World.making(self: World, plotId: PlotId, id: number): string?
	local building = plotOf(self, plotId).byId[id]
	local station = building and building.station
	local recipe = station and (station.recipe or station.lastRecipe)
	return if recipe then recipe.id else nil
end

function World.crossing(self: World, plotId: PlotId, id: number): number?
	local plot = plotOf(self, plotId)
	if plot.dirty then
		Links.rebuild(plot)
	end
	local building = plot.byId[id]
	local lane = building and building.lanes[2]
	return if lane then lane.dir else nil
end

-- Whether a run of belts that feeds a machine, by id, is backed up: it holds as many items as it has room for, give or
-- take one. Only for showing: a machine taking items as fast as they come keeps such a queue standing for good.
function World.fedFull(self: World, plotId: PlotId, id: number): boolean
	local plot = plotOf(self, plotId)
	if plot.dirty then
		Links.rebuild(plot)
	end
	local building = plot.byId[id]
	local station = building and building.station
	if station == nil or station.op ~= Model.MACHINE then
		return false
	end
	for _, feeder in station.feeders do
		local node = feeder.node
		if node.op == Model.LANE then
			local items, room = 0, 0
			for _, lane in Model.run(node.building) do
				items += lane.n
				room += lane.length // Grid.SPACING
			end
			if room > 0 and items >= room - 1 then
				return true
			end
		end
	end
	return false
end

-- How many of an item on one run of belts are worth clearing by themselves.
local HEAP = 4

local function countOn(run: { Model.Lane }, item: number): number
	local count = 0
	for _, lane in run do
		for index = 1, lane.n do
			count += if lane.dat[index] % SIDE % VARIANT == item then 1 else 0
		end
	end
	return count
end

-- The run of belts with the most of an item on it, out of those that lead to a lane, when that isn't the lane's own: its
-- nearest building. Not past a Sorter, which may send it elsewhere.
local function heapBehind(lane: Model.Lane, item: number): number?
	local own = Model.run(lane.building)
	local most, best = math.max(countOn(own, item), HEAP - 1), nil :: number?
	local seen: { [Model.Lane]: boolean } = {}
	local queue: { { Model.Lane } } = { own }
	for _, each in own do
		seen[each] = true
	end
	local nextUp = 1
	while nextUp <= #queue do
		local run = queue[nextUp]
		nextUp += 1
		for _, each in run do
			if each.building.def.kind == "sorter" then
				continue
			end
			for _, feeder in each.feeders do
				local from: Model.Lane = feeder.node :: any
				if from.op > Model.SPLITTER or seen[from] then
					continue
				end
				local before = Model.run(from.building)
				for _, other in before do
					seen[other] = true
				end
				table.insert(queue, before)
				local count = countOn(before, item)
				if count > most then
					most, best = count, from.building.id
				end
			end
		end
	end
	return best
end

-- What has something waiting at its end that can't go anywhere, for a machine that won't take it: belts and the like, by id,
-- and the item. Either the machine has no use for it at all, or (`full`) it has all it holds of that and lacks something
-- else. In the order of the machines' ids. Only for showing.
function World.jams(self: World, plotId: PlotId): { Types.Jam }
	local plot = plotOf(self, plotId)
	if plot.dirty then
		Links.rebuild(plot)
	end
	local machines: { Model.Station } = {}
	for _, building in plot.byId do
		local station = building.station
		if station and (station.op == Model.MACHINE or station.op == Model.GENERATOR) then
			table.insert(machines, station)
		end
	end
	table.sort(machines, function(a, b)
		return a.building.id < b.building.id
	end)
	local found: { Types.Jam } = {}
	-- As a Splitter can be beside more than one of them.
	local seen: { [Model.Lane]: boolean } = {}
	for _, machine in machines do
		for _, feeder in machine.feeders do
			local lane: Model.Lane = feeder.node :: any
			if lane.op > Model.SPLITTER or seen[lane] then
				continue
			end
			seen[lane] = true
			local isJammed, isFull = Step.isJammed(lane)
			if isJammed then
				local item = lane.dat[1] % SIDE % VARIANT
				table.insert(found, {
					id = lane.building.id,
					item = self.catalog.content.items[item].id,
					full = isFull,
					behind = heapBehind(lane, item),
				})
			end
		end
	end
	return found
end

-- Whether what is at the end of a belt or the like, by id, can't go anywhere, or, with an item, whether its run still has a
-- heap of that on it: see World.jams. Only for showing.
function World.isJammed(self: World, plotId: PlotId, id: number, item: string?): boolean
	local plot = plotOf(self, plotId)
	if plot.dirty then
		Links.rebuild(plot)
	end
	local building = plot.byId[id]
	if building == nil then
		return false
	end
	if item then
		return countOn(Model.run(building), self.catalog.itemIndex[item]) >= HEAP
	end
	for _, lane in building.lanes do
		if Step.isJammed(lane) then
			return true
		end
	end
	return false
end

-- Which of some items is in a building now, by id, or being made in it: on its lanes, or on its way out of it. Nil when none
-- of them is. Only for showing.
function World.carries(self: World, plotId: PlotId, id: number, items: { [string]: boolean }): string?
	local building = plotOf(self, plotId).byId[id]
	if building == nil then
		return nil
	end
	local all = self.catalog.content.items
	for _, lane in building.lanes do
		for index = 1, lane.n do
			local item = all[lane.dat[index] % SIDE % VARIANT].id
			if items[item] then
				return item
			end
		end
	end
	local station = building.station
	if station then
		for index = 1, station.outN do
			local item = all[station.out[index] % VARIANT].id
			if items[item] then
				return item
			end
		end
		local recipe = station.recipe
		if recipe then
			for _, output in recipe.outputs do
				if items[all[output].id] then
					return all[output].id
				end
			end
			local rolls = recipe.rolls
			if rolls then
				for _, roll in rolls do
					if items[all[roll.item].id] then
						return all[roll.item].id
					end
				end
			end
		end
	end
	return nil
end

-- The lanes of the run of belts that a building is on, as ClearBelt with `whole` empties them. Empty for anything
-- without lanes.
function World.run(self: World, plotId: PlotId, id: number): { Types.LaneRef }
	local plot = plotOf(self, plotId)
	if plot.dirty then
		Links.rebuild(plot)
	end
	local building = plot.byId[id]
	return if building then Model.run(building) :: any else {}
end

function World.forEachBuilding(self: World, plotId: PlotId, visit: (building: Types.BuildingInfo) -> ())
	for id, building in plotOf(self, plotId).byId do
		if id > 0 then
			visit(building)
		end
	end
end

-- What an idle machine waits for most: an input of the recipe that it is nearest to having everything for, out of
-- those that use something it holds. With nothing at all, an input of the recipe it ran last, or of every recipe it has
-- when they all take the same one. Nil when that can't be told.
local function needOf(station: Model.Station): number?
	local recipes = station.recipes
	local inCount = station.inCount
	if station.inN == 0 then
		local recipe = station.lastRecipe
		if recipe then
			return recipe.inputs[1].item
		end
		local only: number? = nil
		for _, each in recipes do
			if #each.inputs ~= 1 or (only and only ~= each.inputs[1].item) then
				return nil
			end
			only = each.inputs[1].item
		end
		return only
	end
	local best: Catalog.Recipe? = nil
	local bestMissing, bestHave = math.huge, 0
	for _, recipe in recipes do
		local missing, have = 0, 0
		for _, input in recipe.inputs do
			local count = inCount[input.item] or 0
			if count > 0 then
				have += 1
			end
			if count < input.count then
				missing += input.count - count
			end
		end
		local better = missing < bestMissing
			or (missing == bestMissing and have > bestHave)
			or (missing == bestMissing and have == bestHave and recipe == station.lastRecipe)
		if have > 0 and missing > 0 and better then
			best, bestMissing, bestHave = recipe, missing, have
		end
	end
	if best then
		for _, input in best.inputs do
			if (inCount[input.item] or 0) < input.count then
				return input.item
			end
		end
	end
	return nil
end

function World.view(self: World, plotId: PlotId, id: number): (Types.Status, number, number, number, string?)
	local plot = plotOf(self, plotId)
	local building = plot.byId[id]
	local station = building and building.station
	if station == nil or station.op == Model.SELLER then
		return "None", 0, 0, 0, nil
	end
	local status: Types.Status = "IdleNoInput"
	local progress = 0
	local item: number? = nil
	local recipe = station.recipe
	if building.paused then
		status = "Paused"
		progress = if recipe then station.work * 1000 // recipe.goal else 0
	elseif station.op == Model.DRILL then
		status = if station.outN > 0 then "BlockedOutput" else "Working"
		progress = station.work * 1000 // station.goal
	elseif station.burnLeft > 0 then
		status = "Working"
		progress = station.burnLeft * 1000 // station.burnTotal
	elseif recipe then
		status = "Working"
		progress = station.work * 1000 // recipe.goal
	elseif station.outN >= Catalog.OUTPUT_CAPACITY then
		status = "BlockedOutput"
	elseif station.refused ~= 0 then
		status = "WrongItem"
	elseif station.op == Model.MACHINE then
		item = needOf(station)
	end
	if station.op ~= Model.DRILL and station.refused ~= 0 then
		item = station.refused
	end
	local items = self.catalog.content.items
	return status, progress, station.inN, station.outN, if item then items[item].id else nil
end

function World.inputCount(self: World, plotId: PlotId, id: number, itemId: string): number
	local building = plotOf(self, plotId).byId[id]
	local station = building and building.station
	return if station then station.inCount[self.catalog.itemIndex[itemId]] or 0 else 0
end

type ItemVisit = (lane: Types.LaneRef, pos: number, item: number, variant: number, uid: number, side: number) -> ()

local function visitLanes(lanes: { Model.Lane }, visit: ItemVisit)
	for _, lane in lanes do
		for k = 1, lane.n do
			local dat = lane.dat[k]
			local kind = dat % SIDE
			visit(lane :: any, lane.pos[k], kind % VARIANT, kind // VARIANT, lane.uid[k], dat // SIDE)
		end
	end
end

function World.forEachItem(self: World, plotId: PlotId, floor: number?, visit: ItemVisit)
	local lanesByFloor = plotOf(self, plotId).lanesByFloor
	if floor then
		visitLanes(lanesByFloor[floor] or {}, visit)
		return
	end
	for _, lanes in lanesByFloor do
		visitLanes(lanes, visit)
	end
end

-- Rates -----------------------------------------------------------------------------------------------------------

function Sim.measureRate(
	content: Types.Content,
	layout: { Types.LayoutBuilding },
	floors: number,
	ticks: number?
): Types.Rate
	local total = ticks or DEFAULT_RATE_TICKS
	local warmUp = total // 2
	local world = Sim.new(content)
	world:addPlot(1, 0)
	if floors > 1 then
		world:apply(1, { kind = "UnlockFloor", floor = floors })
	end
	world:apply(1, { kind = "LoadLayout", buildings = layout })
	for tick = 1, total do
		world:stepPlot(1)
		if tick == warmUp then
			world:drainStats(1)
		end
	end
	local stats = world:drainStats(1)
	local measured = total - warmUp
	local rate: Types.Rate = { cashPerTick = stats.soldValue / measured, soldPerTick = {} }
	for item, variants in stats.soldCount do
		local count = 0
		for _, n in variants do
			count += n
		end
		rate.soldPerTick[item] = count / measured
	end
	return rate
end

return Sim
