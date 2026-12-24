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
local GENERATOR_CAPACITY = Model.GENERATOR_CAPACITY

-- The most that the plot's speed, power and boosts can come to together.
local MAX_SPEED = 8000

-- Sale events kept for a plot that nobody drains. The counts stay right past this.
local MAX_EVENTS = 4096

local Step = {}

-- Stations --------------------------------------------------------------------------------------------------------

-- Whether a station has room for an item now. A machine takes only what one of its recipes uses, up to a couple of
-- crafts' worth of each item (see Model.listRecipes); a generator, only fuel; a seller, anything.
-- A paused one takes nothing.
local function canUse(station: Station, kind: number): boolean
	local op = station.op
	local item = kind % VARIANT
	if op ~= SELLER and station.building.paused then
		return false
	elseif op == MACHINE then
		return (station.inCount[item] or 0) < (station.caps[item] or 0)
	elseif op == GENERATOR then
		return station.inN < GENERATOR_CAPACITY and station.building.def.fuels[item] ~= nil
	end
	return op == SELLER
end

-- Whether a machine or generator has any use for an item at all.
function Step.hasUse(station: Station, item: number): boolean
	if station.op == GENERATOR then
		return station.building.def.fuels[item] ~= nil
	end
	return station.caps[item] ~= nil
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

-- Handing items on ------------------------------------------------------------------------------------------------

local function accepts(target: Node, kind: number): boolean
	if target.op <= SPLITTER then
		local lane: Lane = target :: any
		return lane.n == 0 or lane.pos[lane.n] > SPACING
	end
	return canUse(target :: any, kind)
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

local headStuck: (lane: Lane, seen: { [Lane]: boolean }) -> (boolean, boolean)

-- Whether what an item would go into won't take it until something else is done: a machine has no use for it, or (the second)
-- it has all that it holds of that and lacks something else, or a belt is full and what is on it can't go anywhere either.
-- `seen` are the belts that are being asked about already.
local function refuses(target: Node, item: number, seen: { [Lane]: boolean }): (boolean, boolean)
	if target.op == SELLER or target.op == CHANNEL then
		return false, false
	elseif target.op <= SPLITTER then
		local lane: Lane = target :: any
		if seen[lane] then
			-- Round and round, and full all the way.
			return true, false
		elseif accepts(lane, item) then
			return false, false
		end
		local on = if lane.op == LANE then lane.target else nil
		if lane.pos[1] < lane.length then
			-- On its way there, unless it already waits for room on the next one, as all of them do in a full loop.
			if on == nil or on.op > SPLITTER or accepts(on, lane.dat[1] % VARIANT) then
				return false, false
			end
		elseif lane.op == LANE and on == nil then
			return true, false
		end
		return headStuck(lane, seen)
	end
	local station: Station = target :: any
	if not Step.hasUse(station, item) then
		return true, false
	end
	local isFull = station.op == MACHINE
		and station.recipe == nil
		and station.outN < Catalog.OUTPUT_CAPACITY
		and not station.building.paused
		and (station.inCount[item] or 0) >= (station.caps[item] or 0)
	return isFull, isFull
end

-- The same of the item at the end of a lane, and all the ways it may go.
function headStuck(lane: Lane, seen: { [Lane]: boolean }): (boolean, boolean)
	seen[lane] = true
	local kind = lane.dat[1] % SIDE
	if lane.op == LANE then
		return refuses(lane.target :: Node, kind % VARIANT, seen)
	end
	local filter = filterOf(lane :: any)
	local isFull = false
	for index = 0, lane.exitCount - 1 do
		local exit = lane.exits[index + 1]
		if exit and exitAllowed(filter, index, kind) then
			local isRefused, full = refuses(exit.target, kind % VARIANT, seen)
			if not isRefused then
				return false, false
			end
			isFull = isFull or full
		end
	end
	return true, isFull
end

-- Whether the item at the end of a lane has nowhere to go for good, and whether a machine would take it once it is brought
-- what it lacks. What a Sorter or a Splitter can still send out another way only waits its turn, unless that way is stuck
-- too.
function Step.isJammed(lane: Lane): (boolean, boolean)
	if lane.n == 0 or lane.pos[1] < lane.length or (lane.op == LANE and lane.target == nil) then
		return false, false
	end
	return headStuck(lane, {})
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
	if not canUse(station, kind) then
		-- Refused: for now when it is full of that item, and for good when it has no use for it. See markRefused.
		return false
	end
	if station.contested and shouldYield(target, port, turn) then
		return false
	end
	station.last = port
	Model.addInput(station, kind)
	return true
end

-- Marks a machine or generator that has no use for an item that has to wait for it, so that it can say so. Only once
-- the item has nowhere else to go: a splitter that sends it another way hasn't jammed anything.
local function markRefused(target: Node, kind: number)
	local op = target.op
	if op > SPLITTER and op ~= SELLER then
		local station: Station = target :: any
		local item = kind % VARIANT
		if not Step.hasUse(station, item) then
			station.refused = item
		end
	end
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
	for index = 0, count - 1 do
		local exit = node.exits[index + 1]
		if exit and exitAllowed(filter, index, kind) then
			markRefused(exit.target, kind)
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
		local kind = lane.dat[1] % SIDE
		if deliver(plot, target, lane.port, lane.turn, kind, lane.uid[1], over) then
			removeLead(lane)
			if lane.n == 0 then
				return
			end
		else
			markRefused(target, kind)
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
	if drill.building.paused then
		-- Sends on what it has dug, and digs no more.
		return
	end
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

local function hasInputs(machine: Station, recipe: Catalog.Recipe): boolean
	for _, input in recipe.inputs do
		if (machine.inCount[input.item] or 0) < input.count then
			return false
		end
	end
	return true
end

local function canStart(machine: Station, recipe: Catalog.Recipe): boolean
	return machine.outN + recipe.outputCount <= recipe.room and hasInputs(machine, recipe)
end

-- The item that a roll comes to.
local function rolled(plot: Plot, recipe: Catalog.Recipe, number: number, luck: number?): number
	local list = if luck then { luck, plot.seed, number } else { plot.seed, number }
	local roll = Hash.list(list) % recipe.rollTotal
	local rolls = recipe.rolls :: { { item: number, below: number } }
	for _, entry in rolls do
		if roll < entry.below then
			return entry.item
		end
	end
	return rolls[#rolls].item
end

-- Rolls what a craft that starts now will make. By then its inputs are used up, so knowing it is no help.
local function rollCraft(plot: Plot, machine: Station, recipe: Catalog.Recipe)
	plot.rolls += 1
	plot.rolledAt = plot.tick + 1
	if plot.isLive and plot.luck == nil then
		machine.roll = 0
		machine.openRoll = plot.rolls
		table.insert(plot.open, { tick = plot.tick + 1, number = plot.rolls, station = machine, recipe = recipe })
	else
		machine.roll = rolled(plot, recipe, plot.rolls, plot.luck)
		machine.openRoll = 0
	end
end

-- Takes the inputs for an idle machine's next craft, if they are all there. Returns its recipe. A boosted recipe goes
-- first; otherwise the one that uses whatever has waited longest, so that no input sits there while others come and go.
local function start(plot: Plot, machine: Station): Catalog.Recipe?
	if machine.inN == 0 then
		return nil
	end
	local chosen: Catalog.Recipe? = nil
	local startable = 0
	for _, recipe in machine.recipes do
		if canStart(machine, recipe) then
			startable += 1
			if chosen == nil then
				chosen = recipe
			end
		end
	end
	if startable > 1 and not (chosen :: Catalog.Recipe).boosted then
		chosen = nil
		local inputs = machine.inputs
		for i = 1, machine.inN do
			local item = inputs[i] % VARIANT
			for _, recipe in machine.recipes do
				if recipe.need[item] and canStart(machine, recipe) then
					chosen = recipe
					break
				end
			end
			if chosen then
				break
			end
		end
	end
	if chosen then
		local variant = 1
		for _, input in chosen.inputs do
			variant = math.max(variant, takeInputs(machine, input.item, input.count))
		end
		machine.variant = variant
		machine.lastRecipe = chosen
		if chosen.rolls then
			rollCraft(plot, machine, chosen)
		end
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
		-- One that isn't known yet is most likely the first.
		plot.hasGuessed = plot.hasGuessed or machine.roll == 0
		makeItem(plot, machine, if machine.roll == 0 then rolls[1].item else machine.roll)
		machine.roll = 0
		machine.openRoll = 0
		return
	end
	for _, item in recipe.outputs do
		makeItem(plot, machine, item)
	end
end

local function stepMachine(plot: Plot, machine: Station, speed: number)
	machine.refused = 0
	local pushed = machine.outN > 0 and pushOut(plot, machine)
	-- A paused one finishes what it started and sends it on, but starts nothing new.
	local paused = machine.building.paused
	local recipe = machine.recipe or (if paused then nil else start(plot, machine))
	if recipe == nil then
		return
	end
	local work = machine.work + workDone(machine, speed, plot.tick)
	if work >= recipe.goal then
		finish(plot, machine, recipe)
		machine.recipe = nil
		work -= recipe.goal
		-- Work left over only counts if there is something to carry on with.
		local nextRecipe = if paused then nil else start(plot, machine)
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
		generator.refused = 0
		if generator.burnLeft == 0 and generator.inN > 0 and not generator.building.paused then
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
		end
	end
	plot.tick += 1
end

-- Rolls whose luck came late -----------------------------------------------------------------------------------------

-- Whether the craft of an open roll is still under way.
local function isUnderWay(plot: Plot, open: Model.Open): boolean
	local station = open.station
	local building = plot.byId[station.building.id]
	return station.openRoll == open.number and building ~= nil and building.station == station
end

-- The tick of the first roll that is still open, or nil. Forgets the ones whose craft is over or gone.
function Step.firstOpen(plot: Plot): number?
	local open = plot.open
	if #open == 0 then
		return nil
	end
	local kept: { Model.Open } = {}
	for _, entry in open do
		if isUnderWay(plot, entry) then
			table.insert(kept, entry)
		end
	end
	plot.open = kept
	return if kept[1] then kept[1].tick else nil
end

-- The most speed the plot could have on the next tick. How much power it will have isn't known before its turn.
local function mostSpeed(plot: Plot): number
	return plot.speed * (1000 + plot.catalog.content.powerBoostMaxPermille) // 1000
end

-- Whether a craft could be finished on the next tick without its roll being known.
function Step.needsLuck(plot: Plot): boolean
	if Step.firstOpen(plot) == nil then
		return false
	end
	local speed = mostSpeed(plot)
	for _, open in plot.open do
		if open.station.work + workDone(open.station, speed, plot.tick) >= open.recipe.goal then
			return true
		end
	end
	return false
end

-- How many belts in front of a machine to look along.
local LOOK_AHEAD = 64

local surelyTakes: (from: Node, target: Node, kind: number, depth: number) -> boolean

local function anyExitSurelyTakes(node: Node, kind: number, depth: number): boolean
	local filter = filterOf(node)
	for index = 0, node.exitCount - 1 do
		local exit = node.exits[index + 1]
		if exit and exitAllowed(filter, index, kind) and surelyTakes(node, exit.target, kind, depth) then
			return true
		end
	end
	return false
end

-- How far the last item on a lane will at least be after the lane's next turn, or nil if the lane will surely be empty.
-- Follows stepLane and stepSplitter, and wherever it can't tell, takes the item in front to stay.
local function lastAfter(lane: Lane, depth: number): number?
	local n, pos, speed, length = lane.n, lane.pos, lane.speed, lane.length
	if n == 0 then
		return nil
	end
	local lead = pos[1]
	-- How far the first item may go, and the first that is still on the lane then.
	local limit, first = length, 1
	if lane.op == SPLITTER then
		if lead + speed > length and anyExitSurelyTakes(lane, lane.dat[1] % SIDE, depth + 1) then
			first = 2
		end
	elseif lead + speed > length - SPACING then
		local ahead = lane.ahead
		local target = lane.target
		local aheadLast: number? = nil
		if ahead then
			-- If others feed it too, one of them may have put an item at its start before this lane's turn. In a loop, its own
			-- turn may be still to come.
			local isKnown = depth < LOOK_AHEAD and not ahead.contested and ahead.turn < lane.turn
			aheadLast = if isKnown then lastAfter(ahead, depth + 1) else 1
		end
		local over = lead + speed - length
		if over > 0 and target then
			if ahead == nil then
				first = if surelyTakes(lane, target, lane.dat[1] % SIDE, depth + 1) then 2 else 1
			elseif aheadLast == nil then
				first, aheadLast = 2, over
			elseif aheadLast > SPACING then
				first, aheadLast = 2, math.min(over, aheadLast - SPACING)
			end
		end
		if aheadLast then
			limit = math.min(limit, length + aheadLast - SPACING)
		end
	end
	if first > n then
		return nil
	end
	local at = math.max(pos[first], math.min(pos[first] + speed, limit))
	for k = first + 1, n do
		at = math.min(pos[k] + speed, at - SPACING)
	end
	return at
end

-- Whether a target is sure to take an item from something on the next tick, with nothing else to compete with it.
function surelyTakes(from: Node, target: Node, kind: number, depth: number): boolean
	if target.op == SELLER then
		return true
	elseif target.contested or target.turn > from.turn or depth >= LOOK_AHEAD then
		return false
	elseif target.op > SPLITTER then
		-- It only uses items up in its turn, so what it has room for now it has room for then.
		return canUse(target :: any, kind)
	end
	local last = lastAfter(target :: any, depth)
	return last == nil or last > SPACING
end

-- Whether an idle machine will surely start a craft on the next tick that is rolled, and is so quick that it could be done
-- on it too. One that needs room first counts only if the belts in front of it are sure to make some.
function Step.rollsAndMakes(plot: Plot): boolean
	local speed = mostSpeed(plot)
	for _, machine in plot.rollers do
		if machine.inN > 0 and machine.recipe == nil and not machine.building.paused then
			local work = machine.work + workDone(machine, speed, plot.tick)
			local isQuick, hasRoom, hasOthers = false, false, false
			for _, recipe in machine.recipes do
				if hasInputs(machine, recipe) then
					if recipe.rolls == nil then
						hasOthers = true
					elseif work >= recipe.goal then
						isQuick = true
						hasRoom = hasRoom or canStart(machine, recipe)
					end
				end
			end
			if isQuick and not hasOthers and (hasRoom or anyExitSurelyTakes(machine, machine.out[1], 0)) then
				return true
			end
		end
	end
	return false
end

-- Gives the rolls made on a tick its luck. The plot is then just as it would be if it had been known at the time.
function Step.settle(plot: Plot, tick: number, luck: number)
	for _, open in plot.open do
		if open.tick == tick and isUnderWay(plot, open) then
			open.station.roll = rolled(plot, open.recipe, open.number, luck)
			open.station.openRoll = 0
		end
	end
end

return Step
