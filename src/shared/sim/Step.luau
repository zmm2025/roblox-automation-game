--!strict
--!native
--!optimize 2
-- Advances a plot by one tick.

local Catalog = require("./Catalog")
local Grid = require("./Grid")
local Hash = require("./Hash")
local Model = require("./Model")
local Types = require("./Types")

type Lane = Model.Lane
type Station = Model.Station
type Node = Model.Node
type Plot = Model.Plot
type Channel = Model.Channel

local VARIANT, SIDE = Catalog.VARIANT, Catalog.SIDE
local ANY_VARIANT = Catalog.ANY_VARIANT
local SPACING = Grid.SPACING
local LANE, SPLITTER = Model.LANE, Model.SPLITTER
local DRILL, MACHINE, GENERATOR, SELLER = Model.DRILL, Model.MACHINE, Model.GENERATOR, Model.SELLER
local CHANNEL = Model.CHANNEL
local OUTPUT_CAPACITY = Catalog.OUTPUT_CAPACITY
local GENERATOR_CAPACITY = Model.GENERATOR_CAPACITY
local STALE_TICKS = Model.STALE_TICKS

-- The most that the plot's speed, power and boosts can come to together.
local MAX_SPEED = 8000

-- Sale events kept for a plot that nobody drains. The counts stay right past this.
local MAX_EVENTS = 4096

local Step = {}

-- Stations --------------------------------------------------------------------------------------------------------

-- How many of an item a machine can hold, going by the recipes that use it with everything already waiting. 0 when none
-- do.
local function inputCapacity(machine: Station, item: number): number
	local capacity = 0
	local inCount = machine.inCount
	for _, recipe in machine.recipes do
		local need = recipe.need[item]
		if need then
			local matched = 0
			for _, input in recipe.inputs do
				if (inCount[input.item] or 0) > 0 then
					matched += 1
				end
			end
			if matched == machine.inTypes then
				capacity = math.max(capacity, 2 * need)
			end
		end
	end
	return capacity
end

-- Whether a station has a use for an item right now.
local function canUse(station: Station, kind: number): boolean
	local op = station.op
	local item = kind % VARIANT
	if op == MACHINE then
		-- One clearing out what it holds takes nothing more until it has.
		return station.stale < STALE_TICKS and (station.inCount[item] or 0) < inputCapacity(station, item)
	elseif op == GENERATOR then
		return station.inN < GENERATOR_CAPACITY and station.building.def.fuels[item] ~= nil
	end
	return op == SELLER
end

-- Whether a station can pass an item through right now. The craft under way keeps its place in the output buffer.
local function canPass(station: Station): boolean
	if not station.building.def.passThrough then
		return false
	end
	local recipe = station.recipe
	if recipe then
		return station.outN + recipe.outputCount < recipe.room
	end
	return station.outN < OUTPUT_CAPACITY
end

-- Whether a machine has stopped with inputs that only rule out an item it could otherwise use.
local function isStuck(machine: Station, item: number): boolean
	if machine.recipe or machine.inN == 0 or inputCapacity(machine, item) > 0 then
		return false
	end
	for _, recipe in machine.recipes do
		if recipe.need[item] then
			return true
		end
	end
	return false
end

-- Takes out the `count` items of a kind that have waited longest. Returns their highest variant.
local function takeInputs(station: Station, item: number, count: number): number
	local inputs = station.inputs
	local left = count
	local highest = 1
	local kept = 0
	for i = 1, station.inN do
		local kind = inputs[i]
		if left > 0 and kind % VARIANT == item then
			left -= 1
			highest = math.max(highest, kind // VARIANT)
		else
			kept += 1
			inputs[kept] = kind
		end
	end
	station.inN = kept
	local had = station.inCount[item] - count
	station.inCount[item] = if had > 0 then had else nil :: any
	if had <= 0 then
		station.inTypes -= 1
	end
	return highest
end

local function countSale(plot: Plot, seller: Station, kind: number)
	local value = plot.catalog.values[kind]
	plot.sold[kind] = (plot.sold[kind] or 0) + 1
	plot.soldValue += value
	if #plot.events < MAX_EVENTS then
		local content = plot.catalog.content
		local event: Types.Event = {
			kind = "Sold",
			seller = seller.building.id,
			item = content.items[kind % VARIANT].id,
			variant = content.variants[kind // VARIANT].id,
			value = value,
		}
		table.insert(plot.events, event)
	end
end

local function countProduced(plot: Plot, kind: number)
	plot.produced[kind] = (plot.produced[kind] or 0) + 1
end

local function countPassed(plot: Plot, station: Station, kind: number)
	plot.passed[kind] = (plot.passed[kind] or 0) + 1
	station.passed += 1
end

-- Handing items on ------------------------------------------------------------------------------------------------

local function accepts(target: Node, kind: number): boolean
	if target.op <= SPLITTER then
		local lane: Lane = target :: any
		return lane.n == 0 or lane.pos[lane.n] > SPACING
	end
	local station: Station = target :: any
	return canUse(station, kind) or canPass(station)
end

-- What something with several exits sorts by, or 0.
local function filterOf(node: Node): number
	return if node.building.def.kind == "sorter" then node.building.config else 0
end

-- Whether an item may go out of an exit: 0 is the front one.
local function exitAllowed(filter: number, exit: number, kind: number): boolean
	if filter == 0 then
		return true
	elseif filter == ANY_VARIANT then
		return (kind // VARIANT > 1) == (exit == 0)
	end
	return (kind % VARIANT == filter) == (exit == 0)
end

-- Whether something whose turn is still to come will hand an item to `target` if nothing else does first.
local function wants(node: Node, target: Node): boolean
	local op = node.op
	local kind: number
	if op <= SPLITTER then
		local lane: Lane = node :: any
		if lane.n == 0 or lane.pos[1] + lane.speed <= lane.length then
			return false
		end
		kind = lane.dat[1] % SIDE
		if op == LANE then
			return accepts(target, kind)
		end
	else
		local station: Station = node :: any
		if station.outN == 0 then
			return false
		end
		kind = station.out[1]
	end
	local filter = filterOf(node)
	for step = 1, node.exitCount do
		local index = (node.exitLast + step) % node.exitCount
		local exit = node.exits[index + 1]
		if exit and exitAllowed(filter, index, kind) and accepts(exit.target, kind) then
			return exit.target == target
		end
	end
	return false
end

-- Whether the feeder at `port` should let another go first. Feeders are served in turn, starting after the last one
-- served.
local function shouldYield(target: Node, port: number, turn: number): boolean
	local feeders = target.feeders
	local count = #feeders
	local first = 0
	for i = 1, count do
		if feeders[i].port > target.last then
			first = i - 1
			break
		end
	end
	for step = 0, count - 1 do
		local feeder = feeders[(first + step) % count + 1]
		if feeder.port == port then
			return false
		elseif feeder.node.turn > turn and wants(feeder.node, target) then
			return true
		end
	end
	return false
end

-- Tries to give an item to a target. `over` is how far past the end of its lane the item is, or 0 when it comes out of
-- a station.
local function deliver(
	plot: Plot,
	target: Node,
	port: number,
	turn: number,
	kind: number,
	uid: number,
	over: number
): boolean
	local op = target.op
	if op <= SPLITTER then
		local lane: Lane = target :: any
		local n = lane.n
		local at = if over > 0 then over else lane.speed
		if n > 0 then
			local room = lane.pos[n] - SPACING
			if room < at then
				at = room
				if at < 1 then
					return false
				end
			end
		end
		if lane.contested and shouldYield(target, port, turn) then
			return false
		end
		if uid == 0 then
			uid = plot.lastUid + 1
			plot.lastUid = uid
		end
		n += 1
		lane.n = n
		lane.pos[n] = at
		lane.dat[n] = kind + (port - 1) * SIDE
		lane.uid[n] = uid
		lane.last = port
		return true
	end

	local station: Station = target :: any
	if op == SELLER then
		countSale(plot, station, kind)
		return true
	end
	local use = canUse(station, kind)
	if not use and not canPass(station) then
		if op == GENERATOR then
			station.wrong = station.wrong or station.building.def.fuels[kind % VARIANT] == nil
		else
			station.wrong = station.wrong or inputCapacity(station, kind % VARIANT) == 0
		end
		return false
	end
	if station.contested and shouldYield(target, port, turn) then
		return false
	end
	station.last = port
	if use then
		Model.addInput(station, kind)
		station.stale = 0
	else
		if op == MACHINE and station.stale == 0 and isStuck(station, kind % VARIANT) then
			station.stale = 1
		end
		Model.addOutput(station, kind, uid)
		countPassed(plot, station, kind)
	end
	return true
end

-- Tries to give an item to the first of several exits that will take it, starting after the one used last.
local function deliverToExit(plot: Plot, node: Node, kind: number, uid: number, over: number): boolean
	local count = node.exitCount
	local filter = filterOf(node)
	for step = 1, count do
		local index = (node.exitLast + step) % count
		local exit = node.exits[index + 1]
		if exit and exitAllowed(filter, index, kind) then
			if deliver(plot, exit.target, exit.port, node.turn, kind, uid, over) then
				-- A sorter's items for the front don't count towards the turns its sides take.
				if index > 0 or filter == 0 then
					node.exitLast = index
				end
				return true
			end
		end
	end
	return false
end

-- Turns -----------------------------------------------------------------------------------------------------------

local function removeLead(lane: Lane)
	local n = lane.n
	local pos, dat, uid = lane.pos, lane.dat, lane.uid
	for k = 2, n do
		pos[k - 1] = pos[k]
		dat[k - 1] = dat[k]
		uid[k - 1] = uid[k]
	end
	lane.n = n - 1
end

-- Moves a lane's items along, none past `limit`. A lead item already past it stays where it is.
local function advance(lane: Lane, limit: number)
	local pos, speed = lane.pos, lane.speed
	local lead = pos[1]
	local at = lead + speed
	if at > limit then
		at = if lead > limit then lead else limit
	end
	pos[1] = at
	for k = 2, lane.n do
		limit = at - SPACING
		at = pos[k] + speed
		if at > limit then
			at = limit
		end
		pos[k] = at
	end
end

local function stepLane(plot: Plot, lane: Lane)
	local length = lane.length
	local over = lane.pos[1] + lane.speed - length
	local target = lane.target
	if over > 0 and target then
		if deliver(plot, target, lane.port, lane.turn, lane.dat[1] % SIDE, lane.uid[1], over) then
			removeLead(lane)
			if lane.n == 0 then
				return
			end
		end
	end
	local limit = length
	local ahead = lane.ahead
	if ahead then
		local n = ahead.n
		if n > 0 then
			local behind = length + ahead.pos[n] - SPACING
			if behind < limit then
				limit = behind
			end
		end
	end
	advance(lane, limit)
end

local function stepSplitter(plot: Plot, lane: Lane)
	local over = lane.pos[1] + lane.speed - lane.length
	if over > 0 and deliverToExit(plot, lane, lane.dat[1] % SIDE, lane.uid[1], over) then
		removeLead(lane)
		if lane.n == 0 then
			return
		end
	end
	advance(lane, lane.length)
end

-- Tries to send on the item at the front of a station's output buffer.
local function pushOut(plot: Plot, station: Station): boolean
	local out, outUid = station.out, station.outUid
	if not deliverToExit(plot, station, out[1], outUid[1], 0) then
		return false
	end
	for i = 2, station.outN do
		out[i - 1] = out[i]
		outUid[i - 1] = outUid[i]
	end
	station.outN -= 1
	return true
end

-- Work done this tick: the plot's speed and any boosts, up to a limit, times the tier.
local function workDone(station: Station, speed: number, tick: number): number
	for _, boost in station.boosts do
		if boost.untilTick > tick then
			speed = math.min(speed * boost.permille // 1000, MAX_SPEED)
		end
	end
	return math.min(speed, MAX_SPEED) * station.mult
end

local function stepDrill(plot: Plot, drill: Station, speed: number)
	local pushed = drill.outN > 0 and pushOut(plot, drill)
	local goal = drill.goal
	local work = drill.work + workDone(drill, speed, plot.tick)
	if work >= goal and drill.outN == 0 then
		work -= goal
		local item = drill.item
		local cycle = drill.cycle
		if cycle then
			item = cycle[drill.step]
			drill.step = drill.step % #cycle + 1
		end
		local kind = item + drill.nextVariant * VARIANT
		drill.nextVariant = 1
		Model.addOutput(drill, kind, 0)
		countProduced(plot, kind)
		if not pushed then
			pushOut(plot, drill)
		end
	end
	-- Work carries on behind a full buffer, but only as far as one more item.
	drill.work = if work > goal then goal else work
end

local function canStart(machine: Station, recipe: Catalog.Recipe): boolean
	if machine.outN + recipe.outputCount > recipe.room then
		return false
	end
	for _, input in recipe.inputs do
		if (machine.inCount[input.item] or 0) < input.count then
			return false
		end
	end
	return true
end

-- Takes the inputs for an idle machine's next craft, if they are all there. Returns its recipe.
local function start(machine: Station): Catalog.Recipe?
	if machine.inN == 0 then
		return nil
	end
	-- The first that it can, though the one it ran last goes before others that are boosted or not like it.
	local chosen: Catalog.Recipe? = nil
	local last = machine.lastRecipe
	for _, recipe in machine.recipes do
		if chosen and (recipe ~= last or chosen.boosted ~= recipe.boosted) then
			continue
		elseif canStart(machine, recipe) then
			chosen = recipe
		end
	end
	if chosen then
		machine.stale = 0
		local variant = 1
		for _, input in chosen.inputs do
			variant = math.max(variant, takeInputs(machine, input.item, input.count))
		end
		machine.variant = variant
		machine.lastRecipe = chosen
	end
	machine.recipe = chosen
	return chosen
end

local function makeItem(plot: Plot, machine: Station, item: number)
	local kind = item + machine.variant * VARIANT
	Model.addOutput(machine, kind, 0)
	countProduced(plot, kind)
end

local function finish(plot: Plot, machine: Station, recipe: Catalog.Recipe)
	machine.crafts += 1
	local rolls = recipe.rolls
	if rolls then
		local roll = Hash.list({ plot.seed, machine.building.id, machine.crafts }) % recipe.rollTotal
		for _, entry in rolls do
			if roll < entry.below then
				makeItem(plot, machine, entry.item)
				return
			end
		end
	end
	for _, item in recipe.outputs do
		makeItem(plot, machine, item)
	end
end

-- Sends an item that a machine can't use after all out with what it makes.
local function giveBack(plot: Plot, machine: Station)
	local kind = machine.inputs[1]
	takeInputs(machine, kind % VARIANT, 1)
	Model.addOutput(machine, kind, 0)
	countPassed(plot, machine, kind)
end

-- Runs while a machine can't start a craft.
local function idle(plot: Plot, machine: Station)
	if machine.stale == 0 then
		return
	elseif machine.inN == 0 then
		machine.stale = 0
	elseif machine.stale < STALE_TICKS then
		machine.stale += 1
	elseif machine.outN < OUTPUT_CAPACITY then
		giveBack(plot, machine)
		if machine.inN == 0 then
			machine.stale = 0
		end
	end
end

local function stepMachine(plot: Plot, machine: Station, speed: number)
	machine.wrong = false
	local pushed = machine.outN > 0 and pushOut(plot, machine)
	local recipe = machine.recipe or start(machine)
	if recipe == nil then
		idle(plot, machine)
		return
	end
	local work = machine.work + workDone(machine, speed, plot.tick)
	if work >= recipe.goal then
		finish(plot, machine, recipe)
		machine.recipe = nil
		work -= recipe.goal
		-- Work left over only counts if there is something to carry on with.
		local nextRecipe = start(machine)
		work = if nextRecipe then math.min(work, nextRecipe.goal) else 0
		if not pushed then
			pushOut(plot, machine)
		end
	end
	machine.work = work
end

-- Burns a tick of fuel. Returns the plot's speed for this tick.
local function stepPower(plot: Plot): number
	local power = 0
	for _, generator in plot.generators do
		generator.wrong = false
		if generator.burnLeft == 0 and generator.inN > 0 then
			local item = generator.inputs[1] % VARIANT
			takeInputs(generator, item, 1)
			generator.burnTotal = generator.building.def.fuels[item]
			generator.burnLeft = generator.burnTotal
		end
		if generator.burnLeft > 0 then
			generator.burnLeft -= 1
			power += generator.boost
		end
	end
	power = math.min(power, plot.catalog.content.powerBoostMaxPermille)
	plot.power = power
	return plot.speed * (1000 + power) // 1000
end

-- The place in a channel's tubes of the one whose turn it is.
local function nextTube(lanes: { Lane }, last: number): number
	for i, lane in lanes do
		if Model.laneKey(lane) > last then
			return i
		end
	end
	return 1
end

-- Moves the items that have reached the end of their tubes to the channel's catchers. Both take turns.
local function stepChannel(plot: Plot, channel: Channel)
	local launchers, catchers = channel.launchers, channel.catchers
	local from = nextTube(launchers, channel.lastLauncher)
	local to = nextTube(catchers, channel.lastCatcher)
	local left = #catchers
	for i = 0, #launchers - 1 do
		local launcher = launchers[(from + i - 1) % #launchers + 1]
		local over = if launcher.n > 0 then launcher.pos[1] + launcher.speed - launcher.length else 0
		while over > 0 and left > 0 do
			local catcher = catchers[(to - 1) % #catchers + 1]
			to += 1
			left -= 1
			-- As if from a belt behind it.
			local port = (catcher.dir + 2) % 4 + 1
			if deliver(plot, catcher, port, 0, launcher.dat[1] % SIDE, launcher.uid[1], over) then
				removeLead(launcher)
				channel.lastLauncher = Model.laneKey(launcher)
				channel.lastCatcher = Model.laneKey(catcher)
				over = 0
			end
		end
	end
end

-- Runs one tick. The plot's commands must be applied and its links up to date.
function Step.run(plot: Plot)
	local speed = stepPower(plot)
	local order = plot.order
	for i = 1, #order do
		local node = order[i]
		local op = node.op
		if op == LANE then
			local lane: Lane = node :: any
			if lane.n > 0 then
				stepLane(plot, lane)
			end
		elseif op == SPLITTER then
			local lane: Lane = node :: any
			if lane.n > 0 then
				stepSplitter(plot, lane)
			end
		elseif op == CHANNEL then
			stepChannel(plot, node :: any)
		elseif op == DRILL then
			stepDrill(plot, node :: any, speed)
		elseif op == MACHINE then
			stepMachine(plot, node :: any, speed)
		elseif op == GENERATOR then
			local generator: Station = node :: any
			if generator.outN > 0 then
				pushOut(plot, generator)
			end
		end
	end
	plot.tick += 1
end

return Step
