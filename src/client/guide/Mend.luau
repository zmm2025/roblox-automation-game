--!strict
-- The one thing that gets a quest's item selling again, wherever on the plot it stops. Steps knows layer 1's first lines,
-- which it teaches one part at a time; this is for every quest after them, whose lines are as the player built them. It
-- goes back from what is wanted: what makes it, whether that gets to the Core Drill, and if nothing makes it, what is
-- missing for that. Whatever it finds is tried out on a copy of the plot first, so it never asks for something that
-- doesn't help. No Roblox APIs, so the tests run it under Lune.
--   local fix, runs, earns = Mend.find(preview, { "glowglass" }, options)
--   runs     whether it sells as things stand, and so there is nothing to say
--   fix      what to do and where. Stalled puts it into words
--   earns    whether anything at all gets sold as things stand

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Orient = require(script.Parent.Parent.build.Orient)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Sources = require(ReplicatedStorage.Shared.rules.Sources)
local Spot = require(script.Parent.Parent.build.Spot)
local Supply = require(script.Parent.Supply)
local Trace = require(script.Parent.Trace)

type Building = Preview.Building
type Node = Supply.Node

export type Cell = { x: number, z: number }

export type Fix = {
	-- What to say: an entry in Strings.tutorial, but for what Stalled tells apart further.
	id: string,
	floor: number,
	-- The part to put down, or the building it is about.
	pick: string?,
	part: string?,
	-- What the words are filled in with.
	item: string?,
	-- Where: the way for a belt, a place, a building, or whichever of some rocks is nearest.
	path: { Cell }?,
	spot: { x: number, z: number, width: number, depth: number }?,
	-- Whether that is on top of a belt.
	onBelt: boolean?,
	building: Building?,
	rocks: { Cell }?,
	-- What to set a Sorter to, by item, or a Cargo Tube, by channel.
	config: number?,
	-- For a belt to clear, whether what waits on it goes on coming, so that it only helps for a while.
	again: boolean?,
	-- And what lies on it, when that is stuck further on and not at this belt.
	heap: string?,
}

export type Options = {
	-- Whether a boosted recipe, or a building, is unlocked.
	knows: (recipeId: string) -> boolean,
	has: (typeId: string) -> boolean,
	-- How many floors are open, and the one the player is on.
	floors: number,
	standing: number?,
	-- What waits at the end of a belt for good, though it may no longer come that way: see World.jams.
	jams: { { id: number, item: string, full: boolean, behind: number? } }?,
	-- Which of what is wanted is in a building now, by its id: what can still get sold then counts as selling. See
	-- World.carries.
	carries: ((id: number) -> string?)?,
	-- Whether a fix has been tried often enough where it is, and is no use: see Stalled. Then it is the next best.
	isSpent: ((fix: Fix) -> boolean)?,
	rest: (() -> ())?,
}

type Look = {
	preview: Preview.Preview,
	-- What has been done to the plot already, in a copy of it.
	ran: { any },
	options: Options,
	wanted: { string },
	base: Supply.Supply,
	-- What is in each building, by its id.
	at: { [number]: { Node } },
	-- How many things wait at a machine that can't use them.
	refused: number,
	-- How many machines are brought two things that they need together on one belt.
	mixed: number,
	-- What earns something as things stand: no fix may stop any of it.
	earners: { Node },
	-- What stops for good, and the machine it stops at, for when there is no fix for that.
	noted: { item: string, at: Building }?,
	-- How many more things may be tried out, in this and all copies of it.
	tries: { left: number },
	rest: () -> (),
	-- What it is looking for already, so that it doesn't go round in circles.
	seeking: { [string]: boolean },
}

type Check = (supply: Supply.Supply, trial: Preview.Preview) -> boolean

local FORGE = "forge"
local CRACKER = "cracker"
local SOUTH = 2
-- The most changes that are tried out for one fix, and the most buildings that are tried the other ways round.
local MOST_TRIES = 90
local MOST_TURNED = 6
-- The most belts that are tried without, to keep something from where it stops.
local MOST_TAKEN = 8
-- A way with no more belts than this is quicker to lay than something is to turn.
local SHORT_WAY = 1
-- The most ends that are tried for one way.
local MOST_ENDS = 4

local Mend = {}

local function supplyOf(look: Look, preview: Preview.Preview): Supply.Supply
	return Supply.of(preview, { knows = look.options.knows, rest = look.rest })
end

local function refusedIn(supply: Supply.Supply): number
	local count = 0
	for _, node in supply.joined.nodes do
		if #node.refusers > 0 and #node.on == 0 and #node.into == 0 and not node.ends then
			count += 1
		end
	end
	return count
end

local function isSold(supply: Supply.Supply, items: { string }): boolean
	for _, item in items do
		if supply.sold[item] then
			return true
		end
	end
	return false
end

-- What leads to each node, to go back along, and what goes into each machine.
local function backOf(look: { rest: () -> () }, supply: Supply.Supply): ({ [Node]: { Node } }, { [Building]: { Node } })
	local from: { [Node]: { Node } } = {}
	local outOf: { [Building]: { Node } } = {}
	for _, node in supply.joined.nodes do
		look.rest()
		for _, to in node.on do
			local list = from[to] or {}
			from[to] = list
			table.insert(list, node)
		end
		for _, machine in node.into do
			local list = outOf[machine] or {}
			outOf[machine] = list
			table.insert(list, node)
		end
	end
	return from, outOf
end

-- The belts and the like on which a machine is brought more than one of the things that a recipe of its takes together, by
-- machine. The one that there is too much of fills the machine up, and then keeps the other from coming.
local function sharedIn(look: Look, supply: Supply.Supply): { [Building]: { [any]: boolean } }
	local shared: { [Building]: { [any]: boolean } } = {}
	local from: { [Node]: { Node } }, outOf: { [Building]: { Node } } = nil :: any, nil :: any
	for machine, brought in supply.joined.brought do
		local together: { [string]: boolean } = {}
		local isAny = false
		for _, recipe in Supply.recipes(machine.typeId, look.options.knows) do
			local count = 0
			for _, input in recipe.inputs do
				count += if brought[input.item] then 1 else 0
			end
			if count > 1 then
				isAny = true
				for _, input in recipe.inputs do
					together[input.item] = true
				end
			end
		end
		if not isAny then
			continue
		end
		if from == nil then
			from, outOf = backOf(look, supply)
		end
		local by: { [any]: string } = {}
		for item in together do
			local queue: { Node } = {}
			local seen: { [Node]: boolean } = {}
			for _, node in (outOf[machine] or {}) :: { Node } do
				if node.item == item then
					seen[node] = true
					table.insert(queue, node)
				end
			end
			while #queue > 0 do
				look.rest()
				local node = table.remove(queue) :: Node
				if not Trace.isSolid(look.preview, node.building) then
					local lane = Supply.lane(node)
					if by[lane] and by[lane] ~= item then
						local list = shared[machine] or {}
						shared[machine] = list
						list[lane] = true
					end
					by[lane] = item
				end
				for _, before in (from[node] or {}) :: { Node } do
					if not seen[before] then
						seen[before] = true
						table.insert(queue, before)
					end
				end
			end
		end
	end
	return shared
end

local function sizeOf(list: { [any]: any }): number
	local count = 0
	for _ in list do
		count += 1
	end
	return count
end

-- What earns something: whatever a Drill or a machine makes that gets sold, as it is or as what is made of it.
local function earnersOf(supply: Supply.Supply): { Node }
	local earners: { Node } = {}
	for _, node in supply.running.nodes do
		if node.before == nil and node.open and not node.waits then
			table.insert(earners, node)
		end
	end
	return earners
end

-- Whether all that earned something before still does with a change made. What goes `into` a machine that was put down does
-- too, though that has no way out yet, and what `maker` makes doesn't count. Nor does `but`, something that is in the way,
-- where what makes it goes on making something else that earns.
local function isHarmless(
	look: Look,
	supply: Supply.Supply,
	trial: Preview.Preview,
	into: Building?,
	maker: Building?,
	but: string?
): boolean
	local left: { [string]: boolean } = {}
	local works: { [number]: boolean } = {}
	for _, node in earnersOf(supply) do
		left[`{node.building.id} {node.item}`] = true
		works[node.building.id] = true
	end
	local brought = (if into then supply.joined.brought[into] else nil) or {}
	for _, node in look.earners do
		local building = node.building
		if
			not left[`{building.id} {node.item}`]
			and not (brought[node.item] and trial:building(building.id))
			and not (maker and maker.id == building.id)
			and not (but == node.item and works[building.id])
		then
			return false
		end
	end
	return true
end

-- Whether an item gets to a machine, or gets sold.
local function gets(supply: Supply.Supply, preview: Preview.Preview, item: string, to: Building?): boolean
	if to == nil then
		return supply.sold[item] ~= nil
	end
	local machine = preview:building(to.id)
	local brought = if machine then supply.joined.brought[machine] else nil
	return brought ~= nil and brought[item] ~= nil
end

-- A copy of the plot with some changes made.
local function try(look: Look, commands: { any }): Preview.Preview?
	if look.tries.left <= 0 then
		return nil
	end
	look.tries.left -= 1
	local trial = Preview.new(look.preview.world, look.preview.plotIndex)
	for _, list in { look.ran, commands } do
		for _, command in list do
			trial:run(command)
		end
	end
	look.rest()
	return trial
end

-- A fix, unless it has been tried often enough.
local function offer(look: Look, fix: Fix): Fix?
	local isSpent = look.options.isSpent
	return if isSpent and isSpent(fix) then nil else fix
end

-- Whether an item can be made at all with the layers that are open, in what is unlocked. `within` are those it is asked
-- about for.
local function canMake(look: Look, item: string, within: { [string]: boolean }?): boolean
	if Sources.dug[item] then
		return (Sources.layerOf(item) or math.huge) <= look.options.floors
	end
	local seen = within or {}
	if seen[item] then
		return false
	end
	seen[item] = true
	local found = false
	for _, recipe in Content.recipes :: { any } do
		if
			not found
			and look.options.has(recipe.machine)
			and (not recipe.boosted or look.options.knows(recipe.id))
			and table.find(Supply.outputs(recipe), item)
		then
			found = true
			for _, input in recipe.inputs do
				found = found and canMake(look, input.item, seen)
			end
		end
	end
	seen[item] = nil
	return found
end

-- Whether all that a recipe takes can be made.
local function canFeed(look: Look, recipe: Supply.Recipe): boolean
	for _, input in recipe.inputs do
		if not canMake(look, input.item) then
			return false
		end
	end
	return true
end

-- Whether what a node is in carries something else as well.
local function isMixed(look: Look, supply: Supply.Supply, node: Node): boolean
	local lane = Supply.lane(node)
	for _, other in supply.joined.nodes do
		look.rest()
		if other.item ~= node.item and Supply.lane(other) == lane then
			return true
		end
	end
	return false
end

-- Whether a machine is brought something now that it can do nothing with, and wasn't before, on a belt with something else on
-- it: what goes with that never comes, so it would fill the machine up and then keep the rest from coming. What is sought for
-- a machine doesn't count, as the rest comes after it, nor what a machine that is `made` takes in a recipe. By itself on its
-- belt it only fills that belt, and a Splitter sends the rest the other way.
local function isSpoilt(look: Look, supply: Supply.Supply, made: Building?, recipe: Supply.Recipe?): boolean
	for machine, brought in supply.joined.brought do
		look.rest()
		if Kinds.of[machine.typeId] ~= "machine" then
			continue
		end
		local was = look.preview:building(machine.id)
		local before = (if was then look.base.joined.brought[was] else nil) or {}
		for item in brought do
			local isFine = before[item] ~= nil or look.seeking[`{item} {machine.id}`] == true
			if made == machine and recipe then
				for _, input in recipe.inputs do
					isFine = isFine or input.item == item
				end
			end
			if isFine then
				continue
			end
			for _, each in Supply.recipes(machine.typeId, look.options.knows) do
				local takes, hasAll = false, true
				for _, input in each.inputs do
					takes = takes or input.item == item
					hasAll = hasAll and brought[input.item] ~= nil
				end
				isFine = isFine or (takes and hasAll)
			end
			if not isFine and isMixed(look, supply, brought[item]) then
				return true
			end
		end
	end
	return false
end

-- Whether a change that was tried out does what it is for and nothing else: no more waits at a machine that can't use it, no
-- machine gets something it has no use for, or two things that it needs together on one belt, that didn't, and all that got
-- sold still does.
local function passes(look: Look, supply: Supply.Supply, trial: Preview.Preview, check: Check, but: string?): boolean
	look.rest()
	return check(supply, trial)
		and refusedIn(supply) <= look.refused
		and isHarmless(look, supply, trial, nil, nil, but)
		and not isSpoilt(look, supply)
		and sizeOf(sharedIn(look, supply)) <= look.mixed
end

-- What an item that goes into something ends up at, by belts and the like alone: whether it can be sold, the machines it
-- gets to, and whether there is nowhere in it where it stops.
local function leadsTo(
	rest: () -> (),
	preview: Preview.Preview,
	there: Building,
	dir: number,
	item: string
): (boolean, { [number]: boolean }, boolean)
	local sells, isClear = false, true
	local machines: { [number]: boolean } = {}
	local seen: { [string]: boolean } = {}
	local queue: { { building: Building, dir: number } } = {}
	local function enter(building: Building, going: number): boolean
		local kind = Kinds.of[building.typeId]
		if kind == "seller" then
			sells = true
		elseif kind == "machine" or kind == "generator" then
			machines[building.id] = true
		else
			local key = if kind == "bridge" then `{building.id} {going}` else `{building.id}`
			if not seen[key] then
				seen[key] = true
				table.insert(queue, { building = building, dir = going })
			end
		end
		return true
	end
	enter(there, dir)
	local itemIndex = preview.placement.catalog.itemIndex
	while #queue > 0 do
		rest()
		local at = table.remove(queue) :: any
		local building: Building = at.building
		local kind = Kinds.of[building.typeId]
		local goes = false
		if kind == "tube_in" then
			preview:each(function(other)
				if Kinds.of[other.typeId] == "tube_out" and other.config == building.config then
					goes = enter(other, other.rot)
				end
			end)
		else
			for _, start in Trace.ahead(preview, building, if kind == "bridge" then at.dir else nil) do
				if
					kind == "sorter"
					and building.config ~= 0
					and (itemIndex[item] == building.config) ~= (start.dir == building.rot)
				then
					continue
				end
				local on = if Grid.inBounds(start.x, start.z) then preview:at(start.floor, start.x, start.z) else nil
				if
					on
					and on ~= building
					and (
						Kinds.of[on.typeId] == "tube_in"
						or Ports.accepts(preview.layout, start.floor, start.x, start.z, start.dir)
					)
				then
					goes = enter(on, start.dir)
				end
			end
		end
		isClear = isClear and goes
	end
	return sells, machines, isClear
end

-- What makes the item that is in a node.
local function makerOf(node: Node): Building
	local at = node
	while at.before do
		at = at.before
	end
	return at.building
end

type Start = { x: number, z: number, dir: number, node: Node, items: { string } }

-- The empty cells an item is sent into on a floor, with everything that comes the same way.
local function startsOf(look: Look, item: string, floor: number): { Start }
	look.rest()
	local starts: { Start } = {}
	for _, node in look.base.joined.nodes do
		if node.item ~= item then
			continue
		end
		for _, gap in node.gaps do
			if gap.floor == floor then
				local items = {}
				for _, other in look.at[node.building.id] do
					for _, its in other.gaps do
						if its.x == gap.x and its.z == gap.z and not table.find(items, other.item) then
							table.insert(items, other.item)
						end
					end
				end
				table.insert(starts, { x = gap.x, z = gap.z, dir = gap.dir, node = node, items = items })
			end
		end
	end
	return starts
end

-- Whether a belt can be crossed, by a Bridge in its place: it goes straight on, and nothing comes in from its sides.
local function isCrossed(preview: Preview.Preview, floor: number, x: number, z: number, dir: number): boolean
	local there = preview:at(floor, x, z)
	return there ~= nil
		and there.id > 0
		and Kinds.of[there.typeId] == "belt"
		and there.rot % 2 ~= dir % 2
		and not Ports.fedFrom(preview.layout, floor, x, z, dir)
		and not Ports.fedFrom(preview.layout, floor, x, z, Grid.opposite(dir))
end

-- The commands that lay belts along a way, with a Bridge over each belt in it.
function Mend.lay(preview: Preview.Preview, floor: number, path: { Cell }): { any }
	local commands: { any } = {}
	for index = 1, #path - 1 do
		local from, to = path[index], path[index + 1]
		local rot = if to.x > from.x then 1 elseif to.x < from.x then 3 elseif to.z > from.z then 2 else 0
		local there = preview:at(floor, from.x, from.z)
		if there then
			table.insert(commands, { kind = "Remove", id = there.id })
			table.insert(commands, {
				kind = "Place",
				typeId = "bridge",
				floor = floor,
				x = from.x,
				z = from.z,
				rot = there.rot,
				tier = there.tier,
				cross = rot,
			})
		else
			table.insert(
				commands,
				{ kind = "Place", typeId = "belt", floor = floor, x = from.x, z = from.z, rot = rot, tier = 1 }
			)
		end
	end
	return commands
end

type Way = { path: { Cell }, start: Start, through: { Building } }

-- The shortest way for a belt from one of some empty cells to something that `isEnd` takes, given the way in. `over` says
-- what it may go over: Bridges put across belts, or any belts at all, which then have to go.
local function wayTo(
	look: Look,
	floor: number,
	starts: { Start },
	isEnd: (there: Building, dir: number, start: Start) -> boolean,
	over: string?
): Way?
	local preview = look.preview
	type Step = { x: number, z: number, dir: number, from: Step?, start: Start, belts: number }
	local best: { [number]: number } = {}
	-- By how many belts are in the way first: one list for each number of them.
	local queues: { { Step } } = { {} }
	local function add(step: Step)
		local cell = Grid.cell(step.x, step.z)
		if best[cell] == nil or step.belts < best[cell] then
			best[cell] = step.belts
			local queue = queues[step.belts + 1] or {}
			queues[step.belts + 1] = queue
			table.insert(queue, step)
		end
	end
	local function isFree(x: number, z: number): boolean
		return (Spot.check(preview, "belt", floor, x, z, SOUTH))
	end
	for _, start in starts do
		if isFree(start.x, start.z) then
			add({ x = start.x, z = start.z, dir = start.dir, from = nil, start = start, belts = 0 })
		end
	end
	local rank = 1
	while queues[rank] do
		local queue = queues[rank]
		local nextUp = 1
		while nextUp <= #queue do
			local at = queue[nextUp]
			nextUp += 1
			look.rest()
			if best[Grid.cell(at.x, at.z)] < at.belts then
				continue
			end
			local here = preview:at(floor, at.x, at.z)
			for turn = 0, 3 do
				-- Straight on first, and only that off a Bridge.
				local dir = (at.dir + turn) % 4
				if turn > 0 and here and over == "bridge" then
					break
				end
				local x, z = Ports.beside(at.x, at.z, dir)
				if not Grid.inBounds(x, z) then
					continue
				end
				local there = preview:at(floor, x, z)
				if there == nil then
					if isFree(x, z) then
						add({ x = x, z = z, dir = dir, from = at, start = at.start, belts = at.belts })
					end
					continue
				end
				local takes = Kinds.of[there.typeId] == "tube_in" or Ports.accepts(preview.layout, floor, x, z, dir)
				if takes and isEnd(there, dir, at.start) then
					local path: { Cell } = { { x = x, z = z } }
					local through: { Building } = {}
					local back: Step? = at
					while back do
						local on = preview:at(floor, back.x, back.z)
						if on then
							table.insert(through, 1, on)
						end
						table.insert(path, 1, { x = back.x, z = back.z })
						back = back.from
					end
					return { path = path, start = at.start, through = through }
				elseif
					(over == "bridge" and isCrossed(preview, floor, x, z, dir))
					or (over == "belts" and there.id > 0 and Kinds.of[there.typeId] == "belt")
				then
					add({ x = x, z = z, dir = dir, from = at, start = at.start, belts = at.belts + 1 })
				end
			end
		end
		rank += 1
	end
	return nil
end

-- What to say for a belt from something to the Core Drill.
local function joinOf(maker: Building): string
	return if Kinds.of[maker.typeId] == "drill"
		then "draw_belt"
		elseif maker.typeId == FORGE then "join_forge"
		elseif maker.typeId == CRACKER then "gem_join"
		else "join_part"
end

local function wayFix(way: Way, floor: number, item: string, to: Building?): Fix
	local maker = makerOf(way.start.node)
	local id = if to == nil
		then joinOf(maker)
		elseif to.typeId == FORGE then "feed_forge"
		elseif to.typeId == CRACKER then "geode_line"
		else "feed_part"
	return {
		id = id,
		floor = floor,
		pick = "belt",
		part = if to then to.typeId else maker.typeId,
		item = item,
		path = way.path,
	}
end

-- A way for an item to a machine, or to be sold, that works once it is laid.
local function findWay(look: Look, item: string, to: Building?, check: Check, over: string?): (Way?, number)
	local preview = look.preview
	for floor = look.options.floors, 1, -1 do
		local starts = startsOf(look, item, floor)
		if #starts == 0 then
			continue
		end
		-- Belts with nothing on them first, as others may have no room for more.
		for _, anyBelt in { false, true } do
			local spent: { [Building]: boolean } = {}
			for _ = 1, MOST_ENDS do
				local last: Building? = nil
				local known: { [string]: boolean } = {}
				local way = wayTo(look, floor, starts, function(there, dir, start)
					if spent[there] then
						return false
					end
					local isSolid = Trace.isSolid(preview, there)
					if not isSolid and not anyBelt and look.at[there.id] then
						return false
					end
					local key = `{there.id} {dir} {table.concat(start.items, " ")}`
					local found = known[key]
					if found == nil then
						found = true
						for _, each in start.items do
							local sells, machines, isClear = leadsTo(look.rest, preview, there, dir, each)
							if not isClear then
								found = false
							elseif each == item then
								found = found and (if to then machines[to.id] == true else sells)
							end
						end
						known[key] = found
					end
					if found then
						last = there
					end
					return found
				end, over)
				if way == nil then
					break
				end
				local commands: { any } = {}
				if over == "belts" then
					for _, belt in way.through do
						table.insert(commands, { kind = "Remove", id = belt.id })
					end
				end
				local before = Preview.new(preview.world, preview.plotIndex)
				for _, command in commands do
					before:run(command)
				end
				for _, command in Mend.lay(before, floor, way.path) do
					table.insert(commands, command)
				end
				local trial = try(look, commands)
				if trial == nil then
					return nil, floor
				end
				local supply = supplyOf(look, trial)
				if passes(look, supply, trial, check) and offer(look, wayFix(way, floor, item, to)) then
					return way, floor
				end
				spent[last :: Building] = true
			end
		end
	end
	return nil, 0
end

-- What there is to go by for a copy of the plot, made by `try` with some commands.
local function lookAt(look: Look, trial: Preview.Preview, supply: Supply.Supply, commands: { any }): Look
	local after: Look = table.clone(look)
	after.preview, after.base, after.at = trial, supply, {}
	after.ran = table.clone(look.ran)
	table.move(commands, 1, #commands, #after.ran + 1, after.ran)
	for _, node in supply.joined.nodes do
		local list = after.at[node.building.id] or {}
		after.at[node.building.id] = list
		table.insert(list, node)
	end
	return after
end

-- A way for a belt from something in a copy of the plot.
local function hasWay(
	look: Look,
	trial: Preview.Preview,
	supply: Supply.Supply,
	from: Building?,
	item: string,
	to: Building?
): Way?
	if from == nil then
		return nil
	end
	local after = lookAt(look, trial, supply, {})
	local starts: { Start } = {}
	for _, start in startsOf(after, item, from.floor) do
		if start.node.building.id == from.id or makerOf(start.node).id == from.id then
			table.insert(starts, start)
		end
	end
	if #starts == 0 then
		return nil
	end
	return wayTo(after, from.floor, starts, function(there, dir)
		local sells, machines, isClear = leadsTo(look.rest, trial, there, dir, item)
		return isClear and (if to then machines[to.id] == true else sells)
	end)
end

-- Whether there would be one that does what it is for once it is laid too. `commands` made the copy.
local function wayWorks(
	look: Look,
	trial: Preview.Preview,
	supply: Supply.Supply,
	commands: { any },
	from: Building?,
	item: string,
	to: Building?,
	check: Check
): boolean
	local way = hasWay(look, trial, supply, from, item, to)
	if way == nil or from == nil then
		return false
	end
	local laid = try(lookAt(look, trial, supply, commands), Mend.lay(trial, from.floor, way.path))
	return laid ~= nil and passes(look, supplyOf(look, laid), laid, check)
end

-- Something to turn round, so that an item goes where it should at once, or else so that there is a way for a belt. `only`
-- says which: what is part of a line, or what is solid.
local function findTurn(look: Look, item: string, to: Building?, check: Check, atOnce: boolean, only: string?): Fix?
	local preview = look.preview
	local tries: { Building } = {}
	local function add(building: Building)
		local isLine = not Trace.isSolid(preview, building)
		if building.id > 0 and (only == nil or (only == "line") == isLine) and not table.find(tries, building) then
			table.insert(tries, building)
		end
	end
	for _, node in look.base.joined.nodes do
		if node.item == item and #node.on == 0 and #node.into == 0 and not node.ends then
			for _, wall in node.walls do
				add(wall)
			end
			for _, refuser in node.refusers do
				add(refuser)
			end
			add(node.building)
			add(makerOf(node))
		end
	end
	if to then
		add(to)
	end
	for index, building in tries do
		if index > MOST_TURNED then
			break
		end
		for turn = 1, 3 do
			local rot = (building.rot + turn) % 4
			local def = preview.placement.catalog.byId[building.typeId]
			if
				Kinds.of[building.typeId] == "seller"
				or def == nil
				or not Spot.check(
					preview,
					building.typeId,
					building.floor,
					building.x,
					building.z,
					rot,
					building.config,
					building.id
				)
			then
				continue
			end
			local move: any =
				{ kind = "Move", id = building.id, floor = building.floor, x = building.x, z = building.z, rot = rot }
			local trial = try(look, { move })
			if trial == nil then
				return nil
			end
			local supply = supplyOf(look, trial)
			if refusedIn(supply) > look.refused then
				continue
			end
			local works = passes(look, supply, trial, check)
			if not works and not atOnce then
				works = isHarmless(look, supply, trial)
					and wayWorks(look, trial, supply, { move }, trial:building(building.id), item, to, check)
			end
			local made = if works
				then offer(
					look,
					{ id = "turn_part", floor = building.floor, part = building.typeId, building = building }
				)
				else nil
			if made then
				return made
			end
		end
	end
	return nil
end

-- A belt on an item's way that was turned off it: with what it should go into right beside it. That is a machine, or
-- whatever sells it, or with `anywhere` whichever machine there is.
local function turnBack(look: Look, item: string, to: Building?, check: Check, anywhere: boolean?): Fix?
	local preview = look.preview
	local tried: { [Building]: boolean } = {}
	for _, node in look.base.joined.nodes do
		local belt = node.building
		if node.item ~= item or belt.id <= 0 or Kinds.of[belt.typeId] ~= "belt" or tried[belt] then
			continue
		end
		tried[belt] = true
		for turn = 1, 3 do
			look.rest()
			local rot = (belt.rot + turn) % 4
			local x, z = Ports.beside(belt.x, belt.z, rot)
			local there = if Grid.inBounds(x, z) then preview:at(belt.floor, x, z) else nil
			if there == nil or not Ports.accepts(preview.layout, belt.floor, x, z, rot) then
				continue
			end
			local sells, machines, isClear = leadsTo(look.rest, preview, there, rot, item)
			if not isClear or not (if to then machines[to.id] == true else anywhere or sells) then
				continue
			end
			local trial =
				try(look, { { kind = "Move", id = belt.id, floor = belt.floor, x = belt.x, z = belt.z, rot = rot } })
			if trial == nil then
				return nil
			end
			local made = if passes(look, supplyOf(look, trial), trial, check)
				then offer(look, { id = "turn_part", floor = belt.floor, part = belt.typeId, building = belt })
				else nil
			if made then
				return made
			end
		end
	end
	return nil
end

-- The way round and the command for putting a part down, as Build mode would. Nil when it doesn't fit.
local function putting(
	preview: Preview.Preview,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	config: number?
): { any }?
	if not Grid.inBounds(x, z) then
		return nil
	end
	local rot = Orient.best(preview, typeId, floor, x, z, SOUTH)
	local ok, _, replaced = Spot.check(preview, typeId, floor, x, z, rot, config)
	if not ok then
		return nil
	end
	local commands: { any } = {}
	for _, belt in replaced do
		table.insert(commands, { kind = "Remove", id = belt.id })
	end
	table.insert(
		commands,
		{ kind = "Place", typeId = typeId, floor = floor, x = x, z = z, rot = rot, tier = 1, config = config }
	)
	return commands
end

-- A small part to put where something stops, such as an Item Lift or a Splitter that was there before.
local function findSmall(look: Look, item: string, check: Check, typeIds: { string }): Fix?
	local preview = look.preview
	local tried: { [string]: boolean } = {}
	for floor = look.options.floors, 1, -1 do
		for _, start in startsOf(look, item, floor) do
			local cell = `{floor} {start.x} {start.z}`
			if tried[cell] then
				continue
			end
			tried[cell] = true
			for _, typeId in typeIds do
				look.rest()
				if not look.options.has(typeId) then
					continue
				end
				local kind = Kinds.of[typeId]
				local configs: { number } = { 0 }
				if kind == "lift" then
					configs = { 0, 1 }
				elseif kind == "sorter" then
					configs = {}
					for _, each in start.items do
						table.insert(configs, preview.placement.catalog.itemIndex[each])
					end
				elseif kind == "tube_in" then
					configs = {}
					preview:each(function(building)
						if Kinds.of[building.typeId] == "tube_out" and not table.find(configs, building.config) then
							table.insert(configs, building.config)
						end
					end)
				end
				for _, config in configs do
					look.rest()
					local commands = putting(preview, typeId, floor, start.x, start.z, config)
					local trial = if commands then try(look, commands) else nil
					if trial == nil then
						continue
					end
					local supply = supplyOf(look, trial)
					local made = if passes(look, supply, trial, check)
						then offer(look, {
							id = if kind == "lift" and config == 0 then "place_lift" else "place_here",
							floor = floor,
							pick = typeId,
							part = typeId,
							item = item,
							spot = { x = start.x, z = start.z, width = 1, depth = 1 },
							config = config,
						})
						else nil
					if made then
						return made
					end
				end
			end
		end
	end
	return nil
end

-- A Sorter or a Cargo Tube to set to something else.
local function findSetting(look: Look, item: string, check: Check): Fix?
	local preview = look.preview
	local list: { Building } = {}
	preview:each(function(building)
		local kind = Kinds.of[building.typeId]
		if (kind == "sorter" and look.at[building.id]) or kind == "tube_out" or kind == "tube_in" then
			table.insert(list, building)
		end
	end)
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	for _, building in list do
		local kind = Kinds.of[building.typeId]
		local configs: { number } = {}
		if kind == "sorter" then
			local carries = false
			for _, node in look.at[building.id] do
				table.insert(configs, preview.placement.catalog.itemIndex[node.item])
				carries = carries or node.item == item
			end
			if not carries then
				continue
			end
		else
			local other = if kind == "tube_in" then "tube_out" else "tube_in"
			preview:each(function(each)
				if Kinds.of[each.typeId] == other and not table.find(configs, each.config) then
					table.insert(configs, each.config)
				end
			end)
		end
		look.rest()
		for _, config in configs do
			if config == building.config then
				continue
			end
			local trial = try(look, { { kind = "Configure", id = building.id, config = config } })
			if trial == nil then
				return nil
			end
			local supply = supplyOf(look, trial)
			local made = if passes(look, supply, trial, check)
				then offer(look, {
					id = if kind == "sorter" then "set_sorter" else "set_tube",
					floor = building.floor,
					part = building.typeId,
					item = if kind == "sorter"
						then preview.placement.catalog.content.items[config].id
						else tostring(config),
					building = building,
					config = config,
				})
				else nil
			if made then
				return made
			end
		end
	end
	return nil
end

-- A Tube Catcher where a line starts from nothing, for one that was there before.
local function findCatcher(look: Look, item: string, to: Building?, check: Check): Fix?
	local preview = look.preview
	if to == nil or not look.options.has("tube_out") then
		return nil
	end
	local channels: { number } = {}
	for _, node in look.base.joined.nodes do
		if
			node.item == item
			and Kinds.of[node.building.typeId] == "tube_in"
			and #node.on == 0
			and not table.find(channels, node.building.config)
		then
			table.insert(channels, node.building.config)
		end
	end
	if #channels == 0 then
		return nil
	end
	local width, depth = Kinds.size(to.typeId, to.rot)
	for z = to.z - 1, to.z + depth do
		for x = to.x - 1, to.x + width do
			for _, config in channels do
				look.rest()
				local commands = putting(preview, "tube_out", to.floor, x, z, config)
				if commands == nil then
					continue
				end
				-- Facing the machine.
				local place = commands[#commands]
				place.rot = if x < to.x then 1 elseif x >= to.x + width then 3 elseif z < to.z then 2 else 0
				local trial = try(look, commands)
				if trial == nil then
					return nil
				end
				local supply = supplyOf(look, trial)
				local made = if passes(look, supply, trial, check)
					then offer(look, {
						id = "place_here",
						floor = to.floor,
						pick = "tube_out",
						part = "tube_out",
						item = item,
						spot = { x = x, z = z, width = 1, depth = 1 },
						config = config,
					})
					else nil
				if made then
					return made
				end
			end
		end
	end
	return nil
end

-- The commands for a belt in the place of a part.
local function plain(part: Building): { any }
	return {
		{ kind = "Remove", id = part.id },
		{
			kind = "Place",
			typeId = "belt",
			floor = part.floor,
			x = part.x,
			z = part.z,
			rot = part.rot,
			tier = part.tier,
		},
	}
end

-- A Splitter on a belt that an item is on, with an empty cell beside it that a belt can go on from.
local function findSplit(look: Look, item: string, to: Building?, check: Check): Fix?
	local preview = look.preview
	if not look.options.has("splitter") then
		return nil
	end
	for _, node in look.base.joined.nodes do
		local belt = node.building
		if node.item ~= item or Kinds.of[belt.typeId] ~= "belt" or (to and belt.floor ~= to.floor) then
			continue
		end
		look.rest()
		local isOpen = false
		for _, turn in { 1, 3 } do
			local x, z = Ports.beside(belt.x, belt.z, (belt.rot + turn) % 4)
			isOpen = isOpen or (Spot.check(preview, "belt", belt.floor, x, z, SOUTH))
		end
		-- A Splitter only takes what comes in at its back.
		if not isOpen or not Ports.fedFrom(preview.layout, belt.floor, belt.x, belt.z, Grid.opposite(belt.rot)) then
			continue
		end
		local commands: { any } = {
			{ kind = "Remove", id = belt.id },
			{
				kind = "Place",
				typeId = "splitter",
				floor = belt.floor,
				x = belt.x,
				z = belt.z,
				rot = belt.rot,
				tier = belt.tier,
			},
		}
		local trial = try(look, commands)
		if trial == nil then
			return nil
		end
		local supply = supplyOf(look, trial)
		local splitter = trial:at(belt.floor, belt.x, belt.z)
		local made = if isHarmless(look, supply, trial)
				and wayWorks(look, trial, supply, commands, splitter, item, to, check)
			then offer(look, {
				id = "place_here",
				floor = belt.floor,
				pick = "splitter",
				part = "splitter",
				item = item,
				spot = { x = belt.x, z = belt.z, width = 1, depth = 1 },
			})
			else nil
		if made then
			return made
		end
	end
	return nil
end

-- A Splitter in the way of what comes in at its side, for a belt in its place.
local function findPlain(look: Look, item: string, check: Check): Fix?
	local tried: { [Building]: boolean } = {}
	for _, node in look.base.joined.nodes do
		if node.item ~= item or #node.on > 0 or #node.into > 0 or node.ends then
			continue
		end
		for _, wall in node.walls do
			if wall.id <= 0 or Kinds.of[wall.typeId] ~= "splitter" or tried[wall] then
				continue
			end
			tried[wall] = true
			local trial = try(look, plain(wall))
			local made = if trial and passes(look, supplyOf(look, trial), trial, check)
				then offer(look, { id = "clash_part", floor = wall.floor, part = wall.typeId, building = wall })
				else nil
			if made then
				return made
			end
		end
	end
	return nil
end

-- Gets something that is made to a machine, or to be sold.
local function route(look: Look, item: string, to: Building?, check: Check): Fix?
	local way, floor = findWay(look, item, to, check)
	if way and #way.path - 1 <= SHORT_WAY then
		return wayFix(way, floor, item, to)
	end
	local found = findTurn(look, item, to, check, true)
		or turnBack(look, item, to, check)
		or findPlain(look, item, check)
		or findSmall(look, item, check, { "lift", "tube_in", "splitter", "sorter" })
		or findSetting(look, item, check)
		or findCatcher(look, item, to, check)
	if found then
		return found
	elseif way then
		return wayFix(way, floor, item, to)
	end
	found = if to == nil then findSmall(look, item, check, { "cash_portal" }) else nil
	if found then
		return found
	elseif look.options.has("bridge") then
		way, floor = findWay(look, item, to, check, "bridge")
		if way then
			return wayFix(way, floor, item, to)
		end
	end
	found = findTurn(look, item, to, check, false) or findSplit(look, item, to, check)
	if found then
		return found
	end
	-- Something is in the way: the first belt that has to go.
	way, floor = findWay(look, item, to, check, "belts")
	if way and #way.through > 0 then
		local first = way.through[1] :: Building
		return offer(look, { id = "clash_part", floor = floor, part = first.typeId, building = first })
	end
	return nil
end

-- A Drill on a rock with an item: the rock where it is of use at once, if there is one, or where it is once it has a belt. If
-- nothing digs that yet, any will do.
local function placeDrill(look: Look, item: string, to: Building?, check: Check): Fix?
	local isMore = look.base.joined.made[item] ~= nil
	local preview = look.preview
	local floors: { number } = {}
	for floor = 1, look.options.floors do
		table.insert(floors, floor)
	end
	local near = if to then to.floor else look.options.standing or look.options.floors
	table.sort(floors, function(a, b)
		local farA, farB = math.abs(a - near), math.abs(b - near)
		return if farA == farB then a > b else farA < farB
	end)
	local size = preview.placement.catalog.content.nodeSize
	local function fix(floor: number, rock: string, spot: any, rocks: { Cell }?): Fix?
		return offer(look, {
			id = "place_drill",
			floor = floor,
			pick = "drill",
			part = "drill",
			item = rock,
			spot = spot,
			rocks = rocks,
		})
	end
	-- The rocks on the nearest floor that has any: all of them, those that a belt can go on from, and those where that belt
	-- does what the Drill is for.
	local free: { Cell }, open: { Cell }, good: { Cell } = {}, {}, {}
	local rock, on = item, 0
	for _, floor in floors do
		local turned: Fix? = nil
		for _, node in preview.placement.catalog.content.floors[floor].nodes do
			if
				(node.item ~= item and not (node.cycle and table.find(node.cycle, item)))
				or preview:at(floor, node.x, node.z) ~= nil
			then
				continue
			end
			look.rest()
			local commands = putting(preview, "drill", floor, node.x, node.z)
			if commands == nil then
				continue
			end
			if on == 0 then
				on, rock = floor, node.item
			end
			if on == floor then
				table.insert(free, { x = node.x, z = node.z })
			end
			local command = commands[#commands]
			local best = command.rot
			for turn = 0, 3 do
				command.rot = (best + turn) % 4
				if turn > 0 and turned then
					break
				end
				local trial = try(look, commands)
				if trial == nil then
					break
				end
				local supply = supplyOf(look, trial)
				if passes(look, supply, trial, check) then
					local made = fix(floor, node.item, { x = node.x, z = node.z, width = size, depth = size })
					if turn == 0 and made then
						return made
					end
					turned = turned or made
				elseif turn == 0 and on == floor then
					local drill = trial:at(floor, node.x, node.z)
					if isHarmless(look, supply, trial) then
						if wayWorks(look, trial, supply, commands, drill, item, to, check) then
							table.insert(good, { x = node.x, z = node.z })
						elseif not isMore and hasWay(look, trial, supply, drill, item, to) then
							table.insert(open, { x = node.x, z = node.z })
						end
					end
				end
			end
		end
		if turned then
			return turned
		end
	end
	if on == 0 or (isMore and #good == 0) then
		return nil
	end
	return fix(on, rock, nil, if #good > 0 then good elseif #open > 0 then open else free)
end

-- The best place for a machine: where all that it needs comes to it and it has a way out. Whether what is wanted gets on
-- its way at once with it there comes with that.
local function machineSpot(look: Look, recipe: Supply.Recipe, check: Check): (Fix?, boolean)
	local preview = look.preview
	local typeId = recipe.machine
	-- Down where the last of what goes in comes from.
	local floor = 1
	for _, input in recipe.inputs do
		local lowest = 0
		for _, maker in (look.base.joined.made[input.item] or {}) :: { Building } do
			lowest = math.max(lowest, maker.floor)
		end
		floor = math.max(floor, lowest)
	end
	local width, depth = Kinds.size(typeId, SOUTH)
	-- Where a line ends first, and then on top of its belts.
	type End = { x: number, z: number, onLine: boolean }
	local ends: { End }, belts: { End } = {}, {}
	for _, input in recipe.inputs do
		for _, node in look.base.joined.nodes do
			if node.item == input.item then
				for _, gap in node.gaps do
					if gap.floor == floor then
						local onLine = not Trace.isSolid(preview, node.building)
						table.insert(ends, { x = gap.x, z = gap.z, onLine = onLine })
					end
				end
				if node.building.floor == floor and Kinds.of[node.building.typeId] == "belt" then
					table.insert(belts, { x = node.building.x, z = node.building.z, onLine = true })
				end
			end
		end
	end
	look.rest()
	local tried: { [number]: boolean } = {}
	for _, cells in { ends, belts } do
		local best: Fix? = nil
		for _, cell in cells do
			for x = cell.x - width + 1, cell.x do
				for z = cell.z - depth + 1, cell.z do
					if not Grid.inBounds(x, z) or tried[Grid.cell(x, z)] then
						continue
					end
					tried[Grid.cell(x, z)] = true
					look.rest()
					local commands = putting(preview, typeId, floor, x, z)
					local trial = if commands then try(look, commands) else nil
					if trial == nil then
						continue
					end
					local supply = supplyOf(look, trial)
					local machine = trial:at(floor, x, z)
					if machine == nil then
						-- The plot has changed meanwhile.
						continue
					end
					local brought = supply.joined.brought[machine] or {}
					local hasAll = refusedIn(supply) <= look.refused
					for _, input in recipe.inputs do
						hasAll = hasAll and brought[input.item] ~= nil
					end
					if
						not hasAll
						or not isHarmless(look, supply, trial, machine)
						or isSpoilt(look, supply, machine, recipe)
						or sizeOf(sharedIn(look, supply)) > look.mixed
					then
						continue
					end
					local made: Fix = {
						id = "place_machine",
						floor = floor,
						pick = typeId,
						part = typeId,
						item = Supply.outputs(recipe)[1],
						spot = { x = x, z = z, width = width, depth = depth },
						-- And not right in front of a Drill.
						onBelt = cell.onLine or #(commands :: { any }) > 1,
					}
					if offer(look, made) == nil then
						continue
					end
					if check(supply, trial) and isHarmless(look, supply, trial) then
						return made, true
					end
					local isOpen = false
					local def = preview.placement.catalog.byId[typeId]
					for _, out in Placement.outputs(def, machine.x, machine.z, machine.rot) do
						local outX, outZ = Ports.beside(out.x, out.z, machine.rot)
						isOpen = isOpen or (Grid.inBounds(outX, outZ) and trial:at(floor, outX, outZ) == nil)
					end
					if isOpen and best == nil then
						best = made
					end
				end
			end
		end
		if best then
			return best, false
		end
	end
	return nil, false
end

-- What makes room for a machine that takes one thing, on the line of what makes that: turning that round, a belt from it
-- for the machine to go on, or taking away what is in front of it.
local function makeRoom(look: Look, recipe: Supply.Recipe, check: Check): Fix?
	local preview = look.preview
	local input = recipe.inputs[1].item
	-- What there is with some more done, if there would be a place for the machine then, and whether there is.
	local function after(from: Look, commands: { any }): (Look?, boolean)
		local trial = try(from, commands)
		if trial == nil then
			return nil, false
		end
		local made = lookAt(from, trial, supplyOf(from, trial), commands)
		return made, machineSpot(made, recipe, check) ~= nil
	end
	-- With a belt to anywhere that takes one, which is as good as to the Core: a machine goes on top of it.
	local function wayOn(from: Look, floor: number, maker: Building): Way?
		local starts: { Start } = {}
		for _, start in startsOf(from, input, floor) do
			if makerOf(start.node).id == maker.id then
				table.insert(starts, start)
			end
		end
		return if #starts == 0
			then nil
			else wayTo(from, floor, starts, function(there)
				return Kinds.of[there.typeId] == "seller"
			end)
	end
	local function wayFor(from: Look, maker: Building): Way?
		local way = wayOn(from, maker.floor, maker)
		if way then
			local _, fits = after(from, Mend.lay(from.preview, maker.floor, way.path))
			return if fits then way else nil
		end
		return nil
	end
	-- Every way round that the makers can be turned, with room for the machine right there, or once there is a belt.
	for _, isAtOnce in { true, false } do
		for _, maker in (look.base.joined.made[input] or {}) :: { Building } do
			if maker.id <= 0 then
				continue
			end
			local way = if isAtOnce then nil else wayFor(look, maker)
			local laid = if way then offer(look, wayFix(way, maker.floor, input, nil)) else nil
			if laid then
				return laid
			end
			for turn = 1, 3 do
				local rot = (maker.rot + turn) % 4
				if
					not Spot.check(preview, maker.typeId, maker.floor, maker.x, maker.z, rot, maker.config, maker.id)
				then
					continue
				end
				local move: any =
					{ kind = "Move", id = maker.id, floor = maker.floor, x = maker.x, z = maker.z, rot = rot }
				local turned, fits = after(look, { move })
				if turned == nil then
					return nil
				elseif not isHarmless(look, turned.base, turned.preview, nil, maker) then
					continue
				elseif fits or (not isAtOnce and wayFor(turned, maker) ~= nil) then
					local made =
						offer(look, { id = "turn_part", floor = maker.floor, part = maker.typeId, building = maker })
					if made then
						return made
					end
				end
			end
		end
	end
	return nil
end

-- A machine for a recipe. `isMore` when something makes that already, so that only what is of use at once counts.
local function placeMachine(look: Look, recipe: Supply.Recipe, check: Check, isMore: boolean): Fix?
	local spot, works = machineSpot(look, recipe, check)
	if isMore then
		return if works then spot else nil
	end
	-- What goes in only goes down by itself, so where the deepest of it is made.
	local floor = 0
	for _, input in recipe.inputs do
		for _, maker in (look.base.joined.made[input.item] or {}) :: { Building } do
			floor = math.max(floor, maker.floor)
		end
	end
	if floor == 0 then
		floor = look.options.floors
	end
	return spot
		or (if #recipe.inputs == 1 then makeRoom(look, recipe, check) else nil)
		-- Where is up to the player.
		or offer(look, {
			id = "place_machine",
			floor = floor,
			pick = recipe.machine,
			part = recipe.machine,
			item = Supply.outputs(recipe)[1],
		})
end

-- What a machine lacks, for when there is no telling how to get it there: that much is always so.
local function feedAnyhow(look: Look, machine: Building, item: string): Fix
	local isAbove, isHere = false, false
	for _, maker in (look.base.joined.made[item] or {}) :: { Building } do
		isAbove = isAbove or maker.floor < machine.floor
	end
	for _, node in look.base.joined.nodes do
		isHere = isHere or (node.item == item and node.building.floor == machine.floor)
	end
	-- One that is down already only needs a belt, on either floor.
	local hasLift = false
	look.preview:each(function(building)
		if
			Kinds.of[building.typeId] == "lift"
			and Placement.liftFloor(building.floor, building.config) == machine.floor
		then
			local isFree = look.at[building.id] == nil
			for _, node in (look.at[building.id] or {}) :: { Node } do
				isFree = isFree or node.item == item
			end
			hasLift = hasLift or isFree
		end
	end)
	if isAbove and not isHere and not hasLift and look.options.has("lift") then
		return { id = "place_lift", floor = machine.floor - 1, pick = "lift", part = "lift", item = item }
	end
	return {
		id = if machine.typeId == FORGE and Sources.dug[item]
			then "feed_forge"
			elseif machine.typeId == CRACKER then "geode_line"
			else "feed_part",
		floor = machine.floor,
		part = machine.typeId,
		item = item,
		building = machine,
	}
end

local seek: (look: Look, items: { string }, to: Building?, check: Check) -> Fix?

local function byId(a: Building, b: Building): boolean
	return a.id < b.id
end

-- Gets something made that nothing makes.
local function produce(look: Look, items: { string }, to: Building?, check: Check): Fix?
	for _, item in items do
		if Sources.dug[item] then
			return placeDrill(look, item, to, check)
		end
	end
	local list: { Supply.Recipe } = {}
	for _, boosted in { false, true } do
		for _, recipe in Content.recipes :: { any } do
			if (recipe.boosted == true) == boosted and (not boosted or look.options.knows(recipe.id)) then
				-- One that needs a line of its own first isn't the quickest way.
				local isReady = true
				for _, input in recipe.inputs do
					isReady = isReady and (not boosted or look.base.joined.made[input.item] ~= nil)
				end
				for _, item in Supply.outputs(recipe) do
					if isReady and table.find(items, item) and not table.find(list, recipe) then
						table.insert(list, recipe)
					end
				end
			end
		end
	end
	local joined = look.base.joined
	local uses: { [string]: boolean } = {}
	for _, recipe in list do
		for _, input in recipe.inputs do
			uses[input.item] = true
		end
	end
	for _, recipe in list do
		look.rest()
		if not look.options.has(recipe.machine) or not canFeed(look, recipe) then
			continue
		end
		-- Machines that have something of what it takes, or nothing at all, where some of it is made.
		local floors: { [number]: boolean } = {}
		for _, input in recipe.inputs do
			for _, maker in (joined.made[input.item] or {}) :: { Building } do
				floors[maker.floor] = true
			end
		end
		if next(floors) == nil then
			floors[Sources.layerOf(items[1]) or look.options.floors] = true
			if recipe.machine == CRACKER then
				for floor = 1, look.options.floors do
					floors[floor] = true
				end
			end
		end
		local waiting: { { machine: Building, has: number } } = {}
		look.preview:each(function(building)
			if building.typeId ~= recipe.machine or not floors[building.floor] then
				return
			end
			local fired = joined.fired[building]
			if fired and #fired > 0 then
				return
			end
			local has = 0
			local brought = joined.brought[building] or {}
			for _, input in recipe.inputs do
				has += if brought[input.item] then 1 else 0
			end
			-- What it has may be for another recipe for the same.
			local isFor = has > 0 or next(brought) == nil
			for item in brought :: { [string]: Node } do
				isFor = isFor or uses[item] == true
			end
			if isFor then
				table.insert(waiting, { machine = building, has = has })
			end
		end)
		look.rest()
		table.sort(waiting, function(a, b)
			return if a.has == b.has then byId(a.machine, b.machine) else a.has > b.has
		end)
		for _, one in waiting do
			local brought = joined.brought[one.machine] or {}
			for _, input in recipe.inputs do
				if not brought[input.item] then
					local machine = one.machine
					local fix = seek(look, { input.item }, machine, function(supply, trial)
						return gets(supply, trial, input.item, machine)
					end)
					if fix then
						return fix
					end
				end
			end
		end
		local isMore = false
		for _, item in items do
			isMore = isMore or joined.made[item] ~= nil
		end
		if waiting[1] and not isMore then
			local machine = waiting[1].machine
			for _, input in recipe.inputs do
				if joined.made[input.item] and not (joined.brought[machine] or {})[input.item] then
					return feedAnyhow(look, machine, input.item)
				end
			end
		end
		for _, input in recipe.inputs do
			if joined.made[input.item] == nil then
				local fix = seek(look, { input.item }, nil, check)
				if fix then
					return fix
				end
			end
		end
		local fix = placeMachine(look, recipe, check, isMore)
		if fix then
			return fix
		end
	end
	return nil
end

-- The belt that brings something to a line it doesn't belong on: the last one before that with nothing else on it, or one that
-- goes off to there from a Splitter or a Sorter, or on from there into the line. Or the Splitter, where that is right beside
-- the line, for a belt in its place.
local function takeOff(look: Look, stop: Node, check: Check): Fix?
	local from, outOf = backOf(look, look.base)
	local queue: { Node } = { stop }
	local seen: { [Node]: boolean } = { [stop] = true }
	local tried: { [Building]: boolean } = {}
	local function isAlone(node: Node): boolean
		for _, other in (look.at[node.building.id] or {}) :: { Node } do
			if other.item ~= node.item then
				return false
			end
		end
		return true
	end
	local count, nextUp = 0, 1
	while nextUp <= #queue and count < MOST_TAKEN do
		local node = queue[nextUp]
		nextUp += 1
		look.rest()
		local before = from[node] or {}
		local building = node.building
		local kind = Kinds.of[building.typeId]
		local isEdge = #before > 1 or kind == "splitter"
		for _, one in before :: { Node } do
			isEdge = isEdge or #one.on + #one.into > 1
		end
		for _, on in node.on do
			isEdge = isEdge or #(from[on] or {}) > 1 or (isAlone(node) and not isAlone(on))
		end
		if isEdge and building.id > 0 and (kind == "belt" or kind == "splitter") and not tried[building] then
			tried[building] = true
			count += 1
			local trial =
				try(look, if kind == "splitter" then plain(building) else { { kind = "Remove", id = building.id } })
			local made = if trial and passes(look, supplyOf(look, trial), trial, check, stop.item)
				then offer(
					look,
					{ id = "clash_part", floor = building.floor, part = building.typeId, building = building }
				)
				else nil
			if made then
				return made
			end
		end
		for _, one in before :: { Node } do
			if not seen[one] then
				seen[one] = true
				table.insert(queue, one)
			end
		end
		if #before == 0 then
			-- It may only be made because of something that came to that machine by mistake.
			for _, recipe in (look.base.joined.fired[building] or {}) :: { Supply.Recipe } do
				if table.find(Supply.outputs(recipe), node.item) then
					for _, one in (outOf[building] or {}) :: { Node } do
						for _, input in recipe.inputs do
							if input.item == one.item and not seen[one] then
								seen[one] = true
								table.insert(queue, one)
							end
						end
					end
				end
			end
		end
	end
	return nil
end

-- What keeps something from where it stops, as `at` has no use for it there: the least there is to do first.
local function expel(look: Look, stop: Node, at: Building, check: Check): Fix?
	look.noted = look.noted or { item = stop.item, at = at }
	local fix = findSetting(look, stop.item, check)
		or turnBack(look, stop.item, nil, check, true)
		or findTurn(look, stop.item, nil, check, true, "line")
		or takeOff(look, stop, check)
		or findTurn(look, stop.item, nil, check, true, "solid")
	if fix then
		return fix
	end
	-- What doesn't belong there: the machine, or, where its own work is led back into it, what does that.
	local isOwn = false
	local back: Node? = stop
	while back do
		isOwn = isOwn or back.building == at
		back = back.before
	end
	for _, wrong in { if isOwn then stop.building else at, stop.building, makerOf(stop) } do
		local trial = if wrong.id > 0 then try(look, { { kind = "Remove", id = wrong.id } }) else nil
		local made = if trial and passes(look, supplyOf(look, trial), trial, check)
			then offer(look, { id = "clash_part", floor = wrong.floor, part = wrong.typeId, building = wrong })
			else nil
		if made then
			return made
		end
	end
	return nil
end

-- For a machine that is brought two things it needs together on one belt: the belt to take off, so that one of them can come
-- in by a way of its own.
local function separate(look: Look, machine: Building, wanted: { string }): Fix?
	local shared = sharedIn(look, look.base)[machine]
	if shared == nil then
		return nil
	end
	local mixed = sizeOf(sharedIn(look, look.base))
	local items: { string } = {}
	for item in (look.base.joined.brought[machine] or {}) :: { [string]: Node } do
		table.insert(items, item)
	end
	table.sort(items)
	for _, item in items do
		local turned = turnBack(look, item, nil, function(supply)
			return isSold(supply, wanted) and sizeOf(sharedIn(look, supply)) < mixed
		end, true)
		if turned then
			return turned
		end
	end
	for _, node in look.base.joined.nodes do
		look.rest()
		local belt = node.building
		if belt.id <= 0 or Kinds.of[belt.typeId] ~= "belt" or shared[Supply.lane(node)] or #look.at[belt.id] > 1 then
			continue
		end
		local isLast = false
		for _, on in node.on do
			isLast = isLast or shared[Supply.lane(on)] == true
		end
		if not isLast or not (look.base.joined.brought[machine] or {})[node.item] then
			continue
		end
		local commands: { any } = { { kind = "Remove", id = belt.id } }
		local trial = try(look, commands)
		if trial == nil then
			return nil
		end
		local after = lookAt(look, trial, supplyOf(look, trial), commands)
		local starts: { Start } = {}
		for _, start in startsOf(after, node.item, belt.floor) do
			if start.x == belt.x and start.z == belt.z then
				table.insert(starts, start)
			end
		end
		local way = if #starts == 0
			then nil
			else wayTo(after, belt.floor, starts, function(there, dir)
				local _, machines, isClear = leadsTo(look.rest, trial, there, dir, node.item)
				return isClear and machines[machine.id] == true and not (after.at[there.id] and there.id ~= machine.id)
			end)
		local laid = if way then try(after, Mend.lay(trial, belt.floor, way.path)) else nil
		local supply = if laid then supplyOf(look, laid) else nil
		local made = if laid
				and supply
				and isSold(supply, wanted)
				and refusedIn(supply) <= look.refused
				and isHarmless(look, supply, laid)
				and sizeOf(sharedIn(look, supply)) < mixed
			then offer(look, { id = "clash_part", floor = belt.floor, part = belt.typeId, building = belt })
			else nil
		if made then
			return made
		end
	end
	return nil
end

-- Finds what holds up something that has a way to where it should go: what is on the same belts, or in the machine it
-- goes through, that can't go on.
local function unhold(look: Look, item: string, to: Building?, check: Check): Fix?
	local joined, held = look.base.joined, look.base.held
	local goal = if to then (joined.brought[to] or {})[item] else joined.sold[item]
	if goal == nil then
		return nil
	end
	-- All that it comes through.
	local seen: { [Node]: boolean } = {}
	local way: { Node } = {}
	local function add(node: Node?)
		if node and not seen[node] then
			seen[node] = true
			table.insert(way, node)
		end
	end
	add(goal)
	local nextUp = 1
	while nextUp <= #way do
		local node = way[nextUp]
		nextUp += 1
		add(node.before)
		if node.before == nil then
			for _, brought in (joined.brought[node.building] or {}) :: { [string]: Node } do
				add(brought)
			end
		end
		for _, other in look.at[node.building.id] do
			if held[Supply.lane(other)] then
				add(other)
			end
		end
	end
	-- And where what is held up in it stops.
	local stops: { Node } = {}
	local starved: { { machine: Building, node: Node } } = {}
	local onward: { [Node]: boolean } = {}
	local queue: { Node } = {}
	local function follow(node: Node)
		if not onward[node] and held[Supply.lane(node)] then
			onward[node] = true
			table.insert(queue, node)
		end
	end
	for _, node in way do
		follow(node)
	end
	nextUp = 1
	while nextUp <= #queue do
		local node = queue[nextUp]
		nextUp += 1
		if #node.on == 0 and #node.into == 0 and not node.ends then
			table.insert(stops, node)
		end
		for _, on in node.on do
			follow(on)
		end
		for _, machine in node.into do
			local isUsed = false
			for _, recipe in (joined.fired[machine] or {}) :: { Supply.Recipe } do
				for _, input in recipe.inputs do
					isUsed = isUsed or input.item == node.item
				end
			end
			if isUsed then
				for _, out in (look.at[machine.id] or {}) :: { Node } do
					follow(out)
				end
			else
				table.insert(starved, { machine = machine, node = node })
			end
		end
	end
	for _, stop in stops do
		local fix: Fix? = nil
		if #stop.refusers > 0 then
			fix = expel(look, stop, stop.refusers[1], check)
		else
			fix = route(look, stop.item, nil, check)
		end
		if fix then
			return fix
		end
	end
	for _, one in starved do
		local waits = one.node.item
		-- Something made of it on the way may be what was meant, as with ore that a boosted recipe takes too.
		for _, recipe in Content.recipes :: { any } do
			if
				not recipe.boosted
				and #recipe.inputs == 1
				and recipe.inputs[1].item == waits
				and look.options.has(recipe.machine)
			then
				local fix, works = machineSpot(look, recipe, check)
				if works then
					return fix
				end
			end
		end
		look.noted = look.noted or { item = waits, at = one.machine }
		-- It isn't what the machine is there for, so it is best kept away from it.
		local away = takeOff(look, one.node, check)
		if away then
			return away
		end
		local isOfUse = false
		for _, recipe in Supply.recipes(one.machine.typeId, look.options.knows) do
			if not canFeed(look, recipe) then
				continue
			end
			local brought = joined.brought[one.machine] or {}
			local uses, missing = false, nil :: string?
			for _, input in recipe.inputs do
				if input.item == waits then
					uses, isOfUse = true, true
				elseif not brought[input.item] then
					missing = input.item
				end
			end
			if uses and missing then
				local lacks = missing :: string
				local fix = seek(look, { lacks }, one.machine, function(supply, trial)
					return gets(supply, trial, lacks, one.machine)
				end)
				if fix then
					return fix
				end
			end
		end
		local fix = if isOfUse then nil else expel(look, one.node, one.machine, check)
		if fix then
			return fix
		end
	end
	return nil
end

-- What gets an item to a machine, or sold.
function seek(look: Look, items: { string }, to: Building?, check: Check): Fix?
	local key = `{items[1]} {if to then to.id else ""}`
	if look.seeking[key] then
		return nil
	end
	look.seeking[key] = true
	look.rest()
	local joined = look.base.joined
	local fix: Fix? = nil
	for _, item in items do
		if fix == nil and joined.made[item] then
			local isThere = if to then (joined.brought[to] or {})[item] ~= nil else joined.sold[item] ~= nil
			fix = if isThere then unhold(look, item, to, check) else route(look, item, to, check)
		end
	end
	-- A new line, when nothing gets the old one going.
	fix = fix or produce(look, items, to, check)
	look.seeking[key] = nil
	return fix
end

-- What is wrong, when nothing there is to do about it helps, or all of it stops something else that sells: how is up to the
-- player.
local function stuckAt(look: Look): Fix?
	local noted = look.noted
	return if noted
		then {
			id = "stuck_part",
			floor = noted.at.floor,
			part = noted.at.typeId,
			item = noted.item,
			building = noted.at,
		}
		else nil
end

-- What to do about old items at the end of some belts, that all else is held up by: clear them, or, when that has been done
-- and they are back, what brings them.
local function unjam(
	look: Look,
	jams: { Building },
	waiting: { [Building]: string },
	behind: { [Building]: Building }
): Fix?
	local base, wanted = look.base, look.wanted
	local shared = sharedIn(look, base)
	local machines: { Building } = {}
	for machine in shared do
		table.insert(machines, machine)
	end
	table.sort(machines, byId)
	-- The node of what waits there, when more of it still comes, and the machines that are brought it with something else.
	local function causeOf(belt: Building): (Node?, { Building })
		local by: { Building } = {}
		local stop: Node? = nil
		for _, node in (look.at[belt.id] or {}) :: { Node } do
			if node.item == waiting[belt] then
				stop = node
			end
		end
		for _, machine in machines do
			local isFed = false
			-- A Bridge has a line each way.
			for _, node in (look.at[belt.id] or {}) :: { Node } do
				isFed = isFed or (node.item == waiting[belt] and shared[machine][Supply.lane(node)] == true)
			end
			for _, into in (if stop then stop.into else {}) :: { Building } do
				isFed = isFed or into == machine
			end
			if isFed then
				table.insert(by, machine)
			end
		end
		return stop, by
	end
	for _, belt in jams do
		local stop, by = causeOf(belt)
		local again = #by > 0 or (stop ~= nil and #stop.refusers > 0)
		-- Old items that no more of come after: most of them at once, wherever they are.
		local heap = if again then nil else behind[belt]
		local at = heap or belt
		local fix = offer(look, {
			id = "clear_belt",
			floor = at.floor,
			part = at.typeId,
			building = at,
			again = again,
			heap = if heap then waiting[belt] else nil,
		})
		if fix then
			return fix
		end
	end
	for _, belt in jams do
		local stop, by = causeOf(belt)
		for _, machine in by do
			look.noted = look.noted or { item = waiting[belt], at = machine }
			local fix = separate(look, machine, wanted)
			if fix then
				return fix
			end
		end
		if stop and stop.refusers[1] then
			local fix = expel(look, stop, stop.refusers[1], function(supply, trial)
				local there = trial:building(belt.id)
				for _, node in supply.joined.nodes do
					if node.building == there and node.item == stop.item and #node.refusers > 0 then
						return false
					end
				end
				return isSold(supply, wanted)
			end)
			if fix then
				return fix
			end
		end
	end
	-- With nothing to be done about any of them, at least where it stops.
	for _, belt in jams do
		for _, node in (look.at[belt.id] or {}) :: { Node } do
			local at = node.into[1] or node.refusers[1]
			if look.noted == nil and at then
				look.noted = { item = waiting[belt], at = at }
			end
		end
	end
	return stuckAt(look)
end

function Mend.find(preview: Preview.Preview, wanted: { string }, options: Options): (Fix?, boolean, boolean)
	local function rest()
		if options.rest then
			options.rest()
		end
	end
	local paused: { [number]: boolean } = {}
	local all: { Building } = {}
	local built: { Building } = {}
	preview:each(function(building)
		if options.carries then
			table.insert(built, building)
		end
		if building.paused then
			paused[building.id] = true
			table.insert(all, building)
		end
	end)
	rest()
	table.sort(all, byId)
	local jams: { Building } = {}
	local by: { [Building]: Supply.Jam } = {}
	local waiting: { [Building]: string } = {}
	local behind: { [Building]: Building } = {}
	local stuck: { [any]: Supply.Jam } = {}
	for _, jam in (options.jams or {}) :: { { id: number, item: string, full: boolean, behind: number? } } do
		local belt = preview:building(jam.id)
		if belt then
			table.insert(jams, belt)
			by[belt] = if jam.full then jam.item else true
			waiting[belt] = jam.item
			local heap = if jam.behind then preview:building(jam.behind) else nil
			if heap then
				behind[belt] = heap
			end
			stuck[belt] = by[belt]
		end
	end
	local function runs(which: { [any]: Supply.Jam }?, off: { [number]: boolean }?): Supply.Supply
		return Supply.of(preview, { knows = options.knows, stuck = which, paused = off, rest = rest })
	end
	local now = runs(stuck, paused)
	if isSold(now, wanted) then
		return nil, true, true
	end
	local carries = options.carries
	if carries then
		-- What has been made of it may still be on its way.
		local coming: { { building: Building, item: string } } = {}
		for _, building in built do
			rest()
			local item = carries(building.id)
			if item then
				table.insert(coming, { building = building, item = item })
			end
		end
		if #coming > 0 then
			-- But for what is behind something that can't go on.
			local left = Supply.of(
				preview,
				{ knows = options.knows, stuck = stuck, paused = paused, only = coming, held = now.held, rest = rest }
			)
			if isSold(left, wanted) then
				return nil, true, true
			end
		end
	end
	local earns = next(now.sold) ~= nil
	-- As it would be with nothing paused and nothing old on the belts.
	local base = if #jams == 0 and #all == 0 then now else runs()
	local at: { [number]: { Node } } = {}
	rest()
	for _, node in base.joined.nodes do
		local list = at[node.building.id] or {}
		at[node.building.id] = list
		table.insert(list, node)
	end
	rest()
	local look: Look = {
		preview = preview,
		ran = {},
		options = options,
		wanted = wanted,
		base = base,
		at = at,
		refused = refusedIn(base),
		earners = earnersOf(base),
		mixed = 0,
		noted = nil,
		tries = { left = MOST_TRIES },
		rest = rest,
		seeking = {},
	}
	look.mixed = sizeOf(sharedIn(look, base))
	if isSold(base, wanted) then
		-- What was left there and no more of comes, then what a machine has no use for, and last what only waits there for its
		-- other part, which goes on by itself once that comes.
		local order: { [Building]: number } = {}
		for index, belt in jams do
			local comes = false
			for _, node in (look.at[belt.id] or {}) :: { Node } do
				comes = comes or node.item == waiting[belt]
			end
			order[belt] = index + #jams * (if not comes then 0 elseif by[belt] == true then 1 else 2)
		end
		table.sort(jams, function(a, b)
			return order[a] < order[b]
		end)
		-- The fewest of those that still stop it, and the first of them.
		for index = #jams, 1, -1 do
			local belt = jams[index]
			stuck[belt] = nil
			if isSold(runs(stuck, paused), wanted) then
				stuck[belt] = by[belt]
			else
				table.remove(jams, index)
			end
		end
		for index = #all, 1, -1 do
			local building = all[index]
			paused[building.id] = nil :: any
			if isSold(runs(stuck, paused), wanted) then
				paused[building.id] = true
			else
				table.remove(all, index)
			end
		end
		local first = all[1]
		if first then
			return { id = "resume_part", floor = first.floor, part = first.typeId, building = first }, false, earns
		end
		return unjam(look, jams, waiting, behind), false, earns
	end
	local fix = seek(look, wanted, nil, function(supply)
		return isSold(supply, wanted)
	end)
	fix = fix or stuckAt(look)
	if fix == nil then
		-- What makes it is there, and there is no telling how to get it sold.
		for _, each in wanted do
			local maker = ((base.joined.made[each] or {}) :: { Building })[1]
			if fix == nil and maker and base.joined.sold[each] == nil then
				fix = offer(
					look,
					{ id = joinOf(maker), floor = maker.floor, part = maker.typeId, item = each, building = maker }
				)
			end
		end
	end
	return fix, false, earns
end

return Mend
