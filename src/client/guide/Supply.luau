--!strict
-- What a whole plot makes, on every floor, and what gets sold of it. Goods follows what one Drill digs; this follows
-- everything at once, so it knows that a Crafter makes nothing until all that its recipe takes gets to it, and that a
-- belt with something on it that can't go on holds up all that is behind it. No Roblox APIs, so the tests run it under
-- Lune.
--   local supply = Supply.of(preview, { knows = knows })
--   supply.sold.glowglass      set when Glowglass gets sold, once everything has run for a while
--   supply.joined.sold         the same by how things are joined up alone, whatever is held up

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Feeds = require(script.Parent.Parent.build.Feeds)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Trace = require(script.Parent.Trace)

type Building = Preview.Building

-- An empty cell that an item is sent into, and what sends it there.
export type Gap = { floor: number, x: number, z: number, dir: number, from: Building }

-- An item in a building: on its way through it, or made by it.
export type Node = {
	building: Building,
	item: string,
	-- The way it went onto a Bridge.
	came: number?,
	-- Where it was before. Nil where it was dug or made.
	before: Node?,
	-- Where it can go: on, into a machine that has a use for it, or somewhere that takes it for good.
	on: { Node },
	into: { Building },
	ends: boolean,
	-- Where it can't: empty cells, and what is there but doesn't take it. A machine that has no use for it is in both.
	gaps: { Gap },
	walls: { Building },
	refusers: { Building },
	open: boolean,
	-- Behind something that goes on once a machine is brought what it lacks: that item, and the machines right in front that
	-- would take it.
	waits: { item: string, by: { Building } }?,
}

-- A recipe, as in the shared content.
export type Recipe = { id: string, machine: string, inputs: { { item: string, count: number } }, [string]: any }

export type Run = {
	nodes: { Node },
	-- The first way that each item is sold.
	sold: { [string]: Node },
	-- What each machine is brought, and what makes or digs each item.
	brought: { [Building]: { [string]: Node } },
	made: { [string]: { Building } },
	fired: { [Building]: { Recipe } },
}

export type Supply = {
	sold: { [string]: Node },
	-- How it all is joined up, as if nothing were held up.
	joined: Run,
	-- And how it runs with what is held up, by Supply.lane.
	running: Run,
	held: { [any]: boolean },
}

-- Nothing gets past it, or, given an item that a machine only takes more of once it is brought something else, nothing but
-- that.
export type Jam = true | string

export type Options = {
	-- Whether a boosted recipe is unlocked.
	knows: ((recipeId: string) -> boolean)?,
	-- What is paused, to count it as stopped: by id. Otherwise it all goes on as if nothing were paused.
	paused: { [number]: boolean }?,
	-- What has something waiting at its end that can't go on, whatever is joined up. By building.
	stuck: { [any]: Jam }?,
	-- What to follow, by the building it is in, in place of all that is dug.
	only: { { building: Building, item: string } }?,
	-- What is held up to begin with, by Supply.lane.
	held: { [any]: boolean }?,
	-- Called wherever it may stop for a while, and may yield. See Slices.
	rest: (() -> ())?,
}

-- What each type of machine makes.
local recipes: { [string]: { Recipe } } = {}
for _, recipe in Content.recipes :: { any } do
	local list = recipes[recipe.machine] or {}
	recipes[recipe.machine] = list
	table.insert(list, recipe)
end

local Supply = {}

-- What a recipe makes.
function Supply.outputs(recipe: Recipe): { string }
	local items: { string } = {}
	for _, output in recipe.outputs or recipe.weighted or {} do
		table.insert(items, output.item)
	end
	return items
end

-- The recipes a type of machine has.
function Supply.recipes(typeId: string, knows: ((recipeId: string) -> boolean)?): { Recipe }
	local known: { Recipe } = {}
	for _, recipe in (recipes[typeId] or {}) :: { Recipe } do
		if not recipe.boosted or (knows and knows(recipe.id)) then
			table.insert(known, recipe)
		end
	end
	return known
end

-- What is held up together: a building, but for a Bridge, whose two ways across have nothing to do with each other.
function Supply.lane(node: Node): any
	return if node.came then `{node.building.id} {node.came % 2}` else node.building
end

local function follow(
	preview: Preview.Preview,
	drills: { Building },
	catchers: { [number]: { Building } },
	held: { [any]: boolean },
	options: Options
): Run
	local run: Run = { nodes = {}, sold = {}, brought = {}, made = {}, fired = {} }
	local seen: { [Building]: { [string]: Node } } = {}
	local known: { [string]: { Recipe } } = {}
	local uses: { [string]: { [string]: boolean } } = {}
	local rest = options.rest
	local itemIndex = preview.placement.catalog.itemIndex

	local function of(typeId: string): { Recipe }
		local list = known[typeId]
		if list == nil then
			list = Supply.recipes(typeId, options.knows)
			known[typeId] = list
			local taken: { [string]: boolean } = {}
			for _, recipe in list do
				for _, input in recipe.inputs do
					taken[input.item] = true
				end
			end
			uses[typeId] = taken
		end
		return list
	end

	local function add(building: Building, item: string, came: number?, before: Node?): Node
		local key = if came then `{item} {came}` else item
		local here = seen[building] or {}
		seen[building] = here
		local node = here[key]
		if node == nil then
			node = {
				building = building,
				item = item,
				came = came,
				before = before,
				on = {},
				into = {},
				ends = false,
				gaps = {},
				walls = {},
				refusers = {},
				open = false,
			}
			here[key] = node
			table.insert(run.nodes, node)
		end
		return node
	end

	local function make(building: Building, item: string)
		local by = run.made[item] or {}
		run.made[item] = by
		if not table.find(by, building) then
			table.insert(by, building)
		end
		add(building, item, nil, nil)
	end

	local function bring(machine: Building, node: Node)
		local brought = run.brought[machine] or {}
		run.brought[machine] = brought
		if brought[node.item] then
			return
		end
		brought[node.item] = node
		if options.paused and options.paused[machine.id] then
			return
		end
		local fired = run.fired[machine] or {}
		run.fired[machine] = fired
		for _, recipe in of(machine.typeId) do
			local hasAll = not table.find(fired, recipe)
			for _, input in recipe.inputs do
				hasAll = hasAll and brought[input.item] ~= nil
			end
			if hasAll then
				table.insert(fired, recipe)
				for _, item in Supply.outputs(recipe) do
					make(machine, item)
				end
			end
		end
	end

	local only = options.only
	if only then
		for _, each in only do
			add(each.building, each.item, nil, nil)
		end
	end
	for _, drill in drills do
		if only == nil and not (options.paused and options.paused[drill.id]) then
			for _, item in Feeds.digs(preview, drill) do
				make(drill, item)
			end
		end
	end

	local nextUp = 1
	while nextUp <= #run.nodes do
		local node = run.nodes[nextUp]
		nextUp += 1
		if rest then
			rest()
		end
		local building = node.building
		local jam = if options.stuck then options.stuck[building] else nil
		if held[Supply.lane(node)] then
			continue
		elseif jam and jam ~= node.item then
			if jam ~= true then
				local by: { Building } = {}
				for _, start in Trace.ahead(preview, building, node.came) do
					local there = if Grid.inBounds(start.x, start.z)
						then preview:at(start.floor, start.x, start.z)
						else nil
					if there and Kinds.of[there.typeId] == "machine" then
						of(there.typeId)
						if uses[there.typeId][jam] then
							table.insert(by, there)
						end
					end
				end
				node.waits = { item = jam, by = by }
			end
			continue
		end
		local kind = Kinds.of[building.typeId]
		if kind == "tube_in" then
			for _, catcher in (catchers[building.config] or {}) :: { Building } do
				table.insert(node.on, add(catcher, node.item, nil, node))
			end
			continue
		end
		for _, start in Trace.ahead(preview, building, node.came) do
			if
				kind == "sorter"
				and building.config ~= 0
				and (itemIndex[node.item] == building.config) ~= (start.dir == building.rot)
			then
				continue
			elseif not Grid.inBounds(start.x, start.z) then
				continue
			end
			local there = preview:at(start.floor, start.x, start.z)
			if there == nil then
				table.insert(
					node.gaps,
					{ floor = start.floor, x = start.x, z = start.z, dir = start.dir, from = building }
				)
				continue
			elseif there == building then
				continue
			end
			local toKind = Kinds.of[there.typeId]
			if toKind ~= "tube_in" and not Ports.accepts(preview.layout, start.floor, start.x, start.z, start.dir) then
				table.insert(node.walls, there)
			elseif toKind == "seller" then
				node.ends = true
				run.sold[node.item] = run.sold[node.item] or node
			elseif toKind == "generator" then
				if Feeds.takes(there.typeId, node.item) then
					node.ends = true
				else
					table.insert(node.refusers, there)
				end
			elseif toKind == "machine" then
				of(there.typeId)
				if uses[there.typeId][node.item] then
					table.insert(node.into, there)
					bring(there, node)
				else
					table.insert(node.refusers, there)
				end
			else
				local came = if toKind == "bridge" then start.dir else nil
				table.insert(node.on, add(there, node.item, came, node))
			end
		end
	end
	return run
end

-- What has something in it that can't go on.
local function heldIn(run: Run, options: Options): { [any]: boolean }
	-- What leads to each, so as to go back from where things end up.
	local from: { [Node]: { Node } } = {}
	local queue: { Node } = {}
	local outOf: { [Building]: { Node } } = {}
	local function open(node: Node)
		if not node.open then
			node.open = true
			table.insert(queue, node)
		end
	end
	local function rest()
		if options.rest then
			options.rest()
		end
	end
	-- Whether what a node waits behind goes on: not when none of those machines is brought the rest of what it takes.
	local function goesOn(waits: { item: string, by: { Building } }): boolean
		for _, machine in waits.by do
			for _, recipe in (run.fired[machine] or {}) :: { Recipe } do
				for _, input in recipe.inputs do
					if input.item == waits.item then
						return true
					end
				end
			end
		end
		return #waits.by == 0
	end
	for _, node in run.nodes do
		node.open = false
	end
	for _, node in run.nodes do
		rest()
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
		if node.ends or (node.waits and goesOn(node.waits)) then
			open(node)
		end
	end
	local nextUp = 1
	while nextUp <= #queue do
		local node = queue[nextUp]
		nextUp += 1
		for _, before in (from[node] or {}) :: { Node } do
			open(before)
		end
		if node.before == nil and run.fired[node.building] then
			-- What goes into the machine that made it is used up.
			for _, recipe in run.fired[node.building] do
				if table.find(Supply.outputs(recipe), node.item) then
					for _, input in recipe.inputs do
						for _, feeding in (outOf[node.building] or {}) :: { Node } do
							if feeding.item == input.item then
								open(feeding)
							end
						end
					end
				end
			end
		end
		rest()
	end
	local held: { [any]: boolean } = {}
	for _, node in run.nodes do
		if not node.open then
			held[Supply.lane(node)] = true
		end
	end
	rest()
	return held
end

function Supply.of(preview: Preview.Preview, options: Options?): Supply
	local with: Options = options or {}
	local drills: { Building } = {}
	local catchers: { [number]: { Building } } = {}
	preview:each(function(building)
		local kind = Kinds.of[building.typeId]
		if kind == "drill" then
			table.insert(drills, building)
		elseif kind == "tube_out" then
			local list = catchers[building.config] or {}
			catchers[building.config] = list
			table.insert(list, building)
		end
	end)
	if with.rest then
		with.rest()
	end
	-- As buildings come in no particular order.
	table.sort(drills, function(a, b)
		return a.id < b.id
	end)
	local held: { [any]: boolean } = if with.held then table.clone(with.held) else {}
	local joined = follow(preview, drills, catchers, held, with)
	local running = joined
	while true do
		-- What is held up holds up more, until nothing changes.
		local more = false
		for lane in heldIn(running, with) do
			if not held[lane] then
				held[lane], more = true, true
			end
		end
		if not more then
			break
		end
		running = follow(preview, drills, catchers, held, with)
	end
	return { sold = running.sold, joined = joined, running = running, held = held }
end

return Supply
