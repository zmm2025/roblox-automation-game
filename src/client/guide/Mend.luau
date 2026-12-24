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
}

export type Options = {
	-- Whether a boosted recipe, or a building, is unlocked.
	knows: (recipeId: string) -> boolean,
	has: (typeId: string) -> boolean,
	-- How many floors are open, and the one the player is on.
	floors: number,
	standing: number?,
	-- What waits at the end of a belt for good, though it may no longer come that way: see World.jams.
	jams: { { id: number, item: string, full: boolean } }?,
	-- Which of what is wanted is in a building now, by its id: what can still get sold then counts as selling. See
	-- World.carries.
	carries: ((id: number) -> string?)?,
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
	-- What earns something as things stand: no fix may stop any of it.
	earners: { Node },
	-- What only a harmful fix would do something about, and the machine it stops at.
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
-- too, though that has no way out yet, and what `maker` makes doesn't count.
local function isHarmless(
	look: Look,
	supply: Supply.Supply,
	trial: Preview.Preview,
	into: Building?,
	maker: Building?
): boolean
	local left: { [string]: boolean } = {}
	for _, node in earnersOf(supply) do
		left[`{node.building.id} {node.item}`] = true
	end
	local brought = (if into then supply.joined.brought[into] else nil) or {}
	for _, node in look.earners do
		local building = node.building
		if
			not left[`{building.id} {node.item}`]
			and not (brought[node.item] and trial:building(building.id))
			and not (maker and maker.id == building.id)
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

-- Whether a change that was tried out does what it is for and nothing else: no more waits at a machine that can't use it,
-- and all that got sold still does.
local function passes(look: Look, supply: Supply.Supply, trial: Preview.Preview, check: Check): boolean
	look.rest()
	return check(supply, trial) and refusedIn(supply) <= look.refused and isHarmless(look, supply, trial)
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
				if passes(look, supply, trial, check) then
					return way, floor
				end
				spent[last :: Building] = true
			end
		end
	end
	return nil, 0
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

-- Whether there would be a way for a belt from something in a copy of the plot.
local function hasWay(
	look: Look,
	trial: Preview.Preview,
	supply: Supply.Supply,
	from: Building,
	item: string,
	to: Building?
): boolean
	local after = lookAt(look, trial, supply, {})
	local starts: { Start } = {}
	for _, start in startsOf(after, item, from.floor) do
		if start.node.building.id == from.id or makerOf(start.node).id == from.id then
			table.insert(starts, start)
		end
	end
	return #starts > 0
		and wayTo(after, from.floor, starts, function(there, dir)
				local sells, machines, isClear = leadsTo(look.rest, trial, there, dir, item)
				return isClear and (if to then machines[to.id] == true else sells)
			end)
			~= nil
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
			local works = check(supply, trial)
			if not works and not atOnce then
				works = hasWay(look, trial, supply, trial:building(building.id) :: Building, item, to)
			end
			if works and isHarmless(look, supply, trial) then
				return { id = "turn_part", floor = building.floor, part = building.typeId, building = building }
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
					if passes(look, supply, trial, check) then
						return {
							id = if kind == "lift" and config == 0 then "place_lift" else "place_here",
							floor = floor,
							pick = typeId,
							part = typeId,
							item = item,
							spot = { x = start.x, z = start.z, width = 1, depth = 1 },
							config = config,
						}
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
			if passes(look, supply, trial, check) then
				return {
					id = if kind == "sorter" then "set_sorter" else "set_tube",
					floor = building.floor,
					part = building.typeId,
					item = if kind == "sorter"
						then preview.placement.catalog.content.items[config].id
						else tostring(config),
					building = building,
					config = config,
				}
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
				if passes(look, supply, trial, check) then
					return {
						id = "place_here",
						floor = to.floor,
						pick = "tube_out",
						part = "tube_out",
						item = item,
						spot = { x = x, z = z, width = 1, depth = 1 },
						config = config,
					}
				end
			end
		end
	end
	return nil
end

-- A Splitter on a belt that an item is on, with an empty cell beside it that a belt can go on from.
local function findSplit(look: Look, item: string, to: Building?): Fix?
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
		if hasWay(look, trial, supply, splitter :: Building, item, to) and isHarmless(look, supply, trial) then
			return {
				id = "place_here",
				floor = belt.floor,
				pick = "splitter",
				part = "splitter",
				item = item,
				spot = { x = belt.x, z = belt.z, width = 1, depth = 1 },
			}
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
	found = findTurn(look, item, to, check, false) or findSplit(look, item, to)
	if found then
		return found
	end
	-- Something is in the way: the first belt that has to go.
	way, floor = findWay(look, item, to, check, "belts")
	if way and #way.through > 0 then
		local first = way.through[1] :: Building
		return { id = "clash_part", floor = floor, part = first.typeId, building = first }
	end
	return nil
end

-- A Drill on a rock with an item: the rock where it is of use at once, if there is one, or any.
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
	local function fix(floor: number, rock: string, spot: any, rocks: { Cell }?): Fix
		return {
			id = "place_drill",
			floor = floor,
			pick = "drill",
			part = "drill",
			item = rock,
			spot = spot,
			rocks = rocks,
		}
	end
	-- The rocks on the nearest floor that has any: all of them, and those that a belt can go on from.
	local free: { Cell }, open: { Cell } = {}, {}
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
					if turn == 0 then
						return made
					end
					turned = made
				elseif turn == 0 and on == floor then
					local drill = trial:at(floor, node.x, node.z) :: Building
					if hasWay(look, trial, supply, drill, item, to) and isHarmless(look, supply, trial) then
						table.insert(open, { x = node.x, z = node.z })
					end
				end
			end
		end
		if turned then
			return turned
		end
	end
	if on == 0 or (isMore and #open == 0) then
		return nil
	end
	return fix(on, rock, nil, if #open > 0 then open else free)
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
					local machine = trial:at(floor, x, z) :: Building
					local brought = supply.joined.brought[machine] or {}
					local hasAll = refusedIn(supply) <= look.refused
					for _, input in recipe.inputs do
						hasAll = hasAll and brought[input.item] ~= nil
					end
					if not hasAll or not isHarmless(look, supply, trial, machine) then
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
			if way then
				return wayFix(way, maker.floor, input, nil)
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
					return { id = "turn_part", floor = maker.floor, part = maker.typeId, building = maker }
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
		or {
			id = "place_machine",
			floor = floor,
			pick = recipe.machine,
			part = recipe.machine,
			item = Supply.outputs(recipe)[1],
		}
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
		if not look.options.has(recipe.machine) then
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

-- The belt that brings something to a line it doesn't belong on: the last one before that with nothing else on it.
local function takeOff(look: Look, stop: Node, check: Check): Fix?
	local at: Node? = stop
	while at do
		local building = at.building
		local isAlone = building.id > 0 and not Trace.isSolid(look.preview, building)
		for _, other in (look.at[building.id] or {}) :: { Node } do
			isAlone = isAlone and other.item == stop.item
		end
		if isAlone then
			local trial = try(look, { { kind = "Remove", id = building.id } })
			if trial and passes(look, supplyOf(look, trial), trial, check) then
				return { id = "clash_part", floor = building.floor, part = building.typeId, building = building }
			end
			return nil
		end
		at = at.before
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
	local starved: { { machine: Building, item: string } } = {}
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
				table.insert(starved, { machine = machine, item = node.item })
			end
		end
	end
	for _, stop in stops do
		local fix: Fix? = nil
		if #stop.refusers > 0 then
			-- The least there is to do first.
			fix = findSetting(look, stop.item, check)
				or findTurn(look, stop.item, nil, check, true, "line")
				or takeOff(look, stop, check)
				or findTurn(look, stop.item, nil, check, true, "solid")
			if fix == nil then
				-- What doesn't belong there: the machine, or, where its own work is led back into it, what does that.
				local refuser = stop.refusers[1]
				local isOwn = false
				local at: Node? = stop
				while at do
					isOwn = isOwn or at.building == refuser
					at = at.before
				end
				for _, wrong in { if isOwn then stop.building else refuser, stop.building, makerOf(stop) } do
					local trial = if wrong.id > 0 then try(look, { { kind = "Remove", id = wrong.id } }) else nil
					local supply = if trial then supplyOf(look, trial) else nil
					if trial and supply and check(supply, trial) then
						if isHarmless(look, supply, trial) then
							fix = { id = "clash_part", floor = wrong.floor, part = wrong.typeId, building = wrong }
							break
						end
						look.noted = look.noted or { item = stop.item, at = refuser }
					end
				end
			end
		else
			fix = route(look, stop.item, nil, check)
		end
		if fix then
			return fix
		end
	end
	for _, one in starved do
		-- Something made of it on the way may be what was meant, as with ore that a boosted recipe takes too.
		for _, recipe in Content.recipes :: { any } do
			if
				not recipe.boosted
				and #recipe.inputs == 1
				and recipe.inputs[1].item == one.item
				and look.options.has(recipe.machine)
			then
				local fix, works = machineSpot(look, recipe, check)
				if works then
					return fix
				end
			end
		end
		for _, recipe in Supply.recipes(one.machine.typeId, look.options.knows) do
			local brought = joined.brought[one.machine] or {}
			local uses, missing = false, nil :: string?
			for _, input in recipe.inputs do
				if input.item == one.item then
					uses = true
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
	local stuck: { [any]: Supply.Jam } = {}
	for _, jam in (options.jams or {}) :: { { id: number, item: string, full: boolean } } do
		local belt = preview:building(jam.id)
		if belt then
			table.insert(jams, belt)
			by[belt] = if jam.full then jam.item else true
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
	if isSold(base, wanted) then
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
		local first = all[1] or jams[1]
		return {
			id = if all[1] then "resume_part" else "clear_belt",
			floor = first.floor,
			part = first.typeId,
			building = first,
		},
			false,
			earns
	end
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
		noted = nil,
		tries = { left = MOST_TRIES },
		rest = rest,
		seeking = {},
	}
	local fix = seek(look, wanted, nil, function(supply)
		return isSold(supply, wanted)
	end)
	local noted = look.noted
	if fix == nil and noted then
		-- All that would do something about it stops something else that sells, so how is up to the player.
		fix = {
			id = "stuck_part",
			floor = noted.at.floor,
			part = noted.at.typeId,
			item = noted.item,
			building = noted.at,
		}
	end
	if fix == nil then
		-- What makes it is there, and there is no telling how to get it sold.
		for _, item in wanted do
			local maker = ((base.joined.made[item] or {}) :: { Building })[1]
			if maker then
				fix = { id = joinOf(maker), floor = maker.floor, part = maker.typeId, item = item, building = maker }
				break
			end
		end
	end
	return fix, false, earns
end

return Mend
