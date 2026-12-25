--!strict
-- A player whose factory stops: one thing in it goes wrong, and then they do what the guide says (Mend) and nothing
-- else, in the real simulation. For layers 2 to 6, on the factories the balance player builds.

local factories = require("./factories")
local kit = require("../build/kit")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Grid = place.load("src/shared/sim/Grid")
local Kinds = place.load("src/client/factory/Kinds")
local Mend = place.load("src/client/guide/Mend")
local Orient = place.load("src/client/build/Orient")
local Ports = place.load("src/client/build/Ports")
local Preview = place.load("src/client/build/Preview")
local Sources = place.load("src/shared/rules/Sources")
local Spot = place.load("src/client/build/Spot")
local Stalled = place.load("src/client/guide/Stalled")
local Supply = place.load("src/client/guide/Supply")

local mending = {}

-- The least that makes each item, out of the balance player's steps: one line of it.
mending.LEAN = {
	sunstone_ore = { "1-middle" },
	sunstone_bar = { "1-middle-forge" },
	sporeglass_ore = { "2-middle" },
	glowglass = { "2-rich-forge" },
	gem_common = { "2-geode-left-cracker" },
	prism_ore = { "3-middle" },
	prism_lens = { "3-rich-forge" },
	sun_prism = { "3-crown" },
	glow_lantern = { "3-lantern-1" },
	ember_ore = { "4-middle" },
	ember_ingot = { "4-rich-forge" },
	heat_engine = { "4-engine" },
	voltite_ore = { "5-middle" },
	bolt_crystal = { "5-rich-forge" },
	volt_coil = { "5-back-right-forge" },
	storm_battery = { "5-battery" },
	magma_cell = { "4-magma" },
	stardust = { "6-middle" },
	starsteel = { "6-rich-forge" },
	pocket_star = { "6-star" },
} :: { [string]: { string } }

-- Everything is on the belts by then.
mending.WARM_TICKS = 3_000
-- How long to wait for the next thing to sell, before it counts as stopped.
local WAIT_TICKS = 2_400
local LOOK_TICKS = 100
local CLEAR_TICKS = 100
-- The most that one thing gone wrong may take to put right.
local MOST_STEPS = 12
-- As in Catalog: a kind of item, within what a lane keeps for each.
local VARIANT = 1024

export type Random = (count: number) -> number

-- A way to pick that is the same every time for the same seed.
function mending.random(seed: number): Random
	local at = seed
	return function(count)
		at = (at * 1_103_515_245 + 12_345) % 2_147_483_648
		return (at // 65_536) % count + 1
	end
end

function mending.run(world: any, ticks: number)
	for _ = 1, ticks do
		world:stepPlot(1)
	end
end

-- The items that count for a quest.
function mending.wanted(goal: any): { string }
	if goal.kind == "sell" then
		return { goal.item }
	end
	local items: { string } = {}
	for _, item in Content.items do
		if item.tags and table.find(item.tags, goal.tag) then
			table.insert(items, item.id)
		end
	end
	return items
end

-- Whether one of some items gets sold, and goes on being sold.
function mending.sells(world: any, items: { string }): boolean
	world:drainStats(1)
	local times = 0
	for _ = 1, WAIT_TICKS // LOOK_TICKS do
		mending.run(world, LOOK_TICKS)
		local sold = world:drainStats(1).soldCount
		for _, item in items do
			if sold[item] then
				times += 1
				break
			end
		end
		if times >= 3 then
			return true
		end
	end
	return false
end

-- What the guide says now, and whether it takes the quest to be going on by itself.
function mending.ask(world: any, items: { string }, options: any): (any, boolean, boolean)
	local preview = Preview.new(world, 1)
	return Mend.find(preview, items, {
		knows = options.knows,
		has = options.has,
		floors = options.floors,
		standing = options.standing,
		jams = world:jams(1),
		isSpent = options.isSpent,
	})
end

-- What came of watching a line: the longest wait from one sale to the next, in seconds, when each step came up and what it
-- was, and the last sale.
export type Watched = { longest: number, sales: number, last: number, shown: { { at: number, id: string } } }

-- Leaves a factory alone for a while with the guide on, as Guide has it: `stalled` learns what sells. `from` is the time it
-- starts at, in seconds.
function mending.watch(
	world: any,
	items: { string },
	options: any,
	seconds: number,
	stalled: any,
	from: number?
): Watched
	local watched: Watched = { longest = 0, sales = 0, last = from or 0, shown = {} }
	local wanted: { [string]: boolean } = {}
	for _, item in items do
		wanted[item] = true
	end
	local showing: string? = nil
	for tick = 1, seconds * 10 do
		world:stepPlot(1)
		local now = (from or 0) + tick / 10
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				stalled:sold(now, event.item, options.built or 0)
				if wanted[event.item] then
					watched.sales += 1
					watched.longest = math.max(watched.longest, now - watched.last)
					watched.last = now
				end
			end
		end
		stalled:count(now, "quest", watched.sales)
		-- As often as Guide does, and not in every tick.
		if tick % 2 == 0 then
			local preview = Preview.new(world, 1)
			local fix = stalled:look(now, `{options.built or 0}`, preview, items, function()
				return {
					preview = preview,
					options = {
						knows = options.knows,
						has = options.has,
						floors = options.floors,
						standing = options.standing,
						jams = world:jams(1),
						carries = function(id: number): string?
							return world:carries(1, id, wanted)
						end,
					},
				}
			end)
			if fix and fix.id ~= showing then
				table.insert(watched.shown, { at = now, id = fix.id })
			end
			showing = if fix then fix.id else nil
		end
	end
	return watched
end

function mending.stalled(): any
	return Stalled.new(math.huge)
end

export type Kind = "drill" | "belt" | "machine" | "turn" | "items"
mending.KINDS = { "drill", "belt", "machine", "turn", "items" } :: { Kind }

-- Makes one thing go wrong. Returns what, or nil when there is nothing that can.
function mending.spoil(world: any, kind: Kind, random: Random, only: { [number]: boolean }?): string?
	local list: { any } = {}
	world:forEachBuilding(1, function(building)
		local is = Kinds.of[building.typeId]
		local fits = if kind == "turn"
			then is == "machine" or is == "drill"
			elseif kind == "belt" or kind == "items" then is == "belt"
			else is == kind
		if fits and (only == nil or only[building.id]) then
			table.insert(list, building)
		end
	end)
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	for _ = 1, 40 do
		if #list == 0 then
			return nil
		end
		local at = table.remove(list, random(#list)) :: any
		local what = `{at.typeId} {at.floor} {at.x},{at.z}`
		if kind == "turn" then
			local was = at.rot
			local rot = (was + random(3)) % 4
			kit.apply(world, { { kind = "Move", id = at.id, floor = at.floor, x = at.x, z = at.z, rot = rot } })
			return `{what} turned {was} to {rot}`
		elseif kind == "items" then
			-- A belt that leads into a machine, with something on it that the machine doesn't take.
			local preview = Preview.new(world, 1)
			local x, z = at.x + ({ 0, 1, 0, -1 })[at.rot + 1], at.z + ({ -1, 0, 1, 0 })[at.rot + 1]
			local there = preview:at(at.floor, x, z)
			local lane = (world:run(1, at.id) :: any)[1]
			if there and Kinds.of[there.typeId] == "machine" and lane and lane.n > 0 then
				local uses: { [string]: boolean } = {}
				for _, recipe in
					Supply.recipes(there.typeId, function()
						return true
					end)
				do
					for _, input in recipe.inputs do
						uses[input.item] = true
					end
				end
				for index, item in Content.items do
					if not uses[item.id] and item.id ~= "sunstone_ore" then
						lane.dat[1] += index - lane.dat[1] % VARIANT
						return `{item.id} on {what}`
					end
				end
			end
		else
			kit.apply(world, { { kind = "Remove", id = at.id } })
			return what
		end
	end
	return nil
end

-- Joins one line to another, as a player may who runs a Belt on to the next: by a Splitter or a Sorter in it ("splitter",
-- "sorter"), or by taking a Belt out and going on from there ("belt"). Returns what, or nil when there is no way.
export type Join = "splitter" | "sorter" | "belt"
mending.JOINS = { "splitter", "sorter", "belt" } :: { Join }

function mending.join(world: any, kind: Join, random: Random): string?
	local belts: { any } = {}
	world:forEachBuilding(1, function(building)
		if building.typeId == "belt" then
			table.insert(belts, building)
		end
	end)
	table.sort(belts, function(a, b)
		return a.id < b.id
	end)
	local preview = Preview.new(world, 1)
	for _ = 1, 60 do
		if #belts == 0 then
			return nil
		end
		local at = table.remove(belts, random(#belts)) :: any
		local lane = (world:run(1, at.id) :: any)[1]
		local own: { [number]: boolean } = {}
		for _, one in world:run(1, at.id) :: any do
			own[one.building.id] = true
		end
		if lane == nil or not Ports.fedFrom(preview.layout, at.floor, at.x, at.z, (at.rot + 2) % 4) then
			continue
		end
		-- Out of its side over empty cells, to the first belt of another line that takes one.
		local dir = (at.rot + (if random(2) == 1 then 1 else 3)) % 4
		local seen: { [number]: boolean } = {}
		local x, z = Ports.beside(at.x, at.z, dir)
		if not Spot.check(preview, "belt", at.floor, x, z, kit.S) then
			continue
		end
		local queue: { any } = { { x = x, z = z } }
		seen[Grid.cell(x, z)] = true
		local path: { any }? = nil
		local nextUp = 1
		while path == nil and nextUp <= #queue do
			local cell = queue[nextUp]
			nextUp += 1
			for turn = 0, 3 do
				local toX, toZ = Ports.beside(cell.x, cell.z, turn)
				if path or not Grid.inBounds(toX, toZ) or seen[Grid.cell(toX, toZ)] then
					continue
				end
				local there = preview:at(at.floor, toX, toZ)
				if there == nil then
					if Spot.check(preview, "belt", at.floor, toX, toZ, kit.S) then
						seen[Grid.cell(toX, toZ)] = true
						table.insert(queue, { x = toX, z = toZ, from = cell })
					end
				elseif
					there.typeId == "belt"
					and not own[there.id]
					and Ports.accepts(preview.layout, at.floor, toX, toZ, turn)
				then
					local way: { any } = { { x = toX, z = toZ } }
					local back: any = cell
					while back do
						table.insert(way, 1, { x = back.x, z = back.z })
						back = back.from
					end
					path = way
				end
			end
		end
		if path == nil then
			continue
		end
		local commands: { any } = { { kind = "Remove", id = at.id } }
		local part: any =
			{ kind = "Place", typeId = kind, floor = at.floor, x = at.x, z = at.z, rot = at.rot, tier = at.tier }
		if kind == "belt" then
			part.rot = dir
		elseif kind == "sorter" then
			-- For something else than what goes on, half of the time.
			local item = if lane.n > 0 then lane.dat[1] % VARIANT else 1
			part.config = if random(2) == 1 then item else random(#Content.items)
		end
		table.insert(commands, part)
		for _, command in Mend.lay(preview, at.floor, path :: any) do
			table.insert(commands, command)
		end
		kit.apply(world, commands)
		local last = (path :: any)[#path :: any]
		return `{kind} at {at.floor} {at.x},{at.z} to {last.x},{last.z}`
	end
	return nil
end

-- Puts a part down where the guide says, the way build mode turns it.
local function put(world: any, fix: any, x: number, z: number, config: number?)
	local preview = Preview.new(world, 1)
	local rot = Orient.best(preview, fix.pick, fix.floor, x, z, kit.S)
	local ok, reason, replaced = Spot.check(preview, fix.pick, fix.floor, x, z, rot, config)
	if not ok then
		error(`a {fix.pick} doesn't go at {fix.floor} {x},{z}: {reason}`)
	end
	local commands: { any } = {}
	for _, belt in replaced do
		table.insert(commands, { kind = "Remove", id = belt.id })
	end
	table.insert(commands, {
		kind = "Place",
		typeId = fix.pick,
		floor = fix.floor,
		x = x,
		z = z,
		rot = rot,
		tier = 1,
		config = config,
	})
	kit.apply(world, commands)
end

-- Does what a fix says. `again` is what the guide says after each turn of something.
function mending.act(world: any, fix: any, random: Random?, again: (() -> any)?)
	if fix.path then
		local commands = Mend.lay(Preview.new(world, 1), fix.floor, fix.path)
		for _, command in commands do
			command.cross = nil
		end
		kit.apply(world, commands)
	elseif fix.spot then
		-- A Lift says which way it goes in the menu; the rest are set once they are down.
		put(world, fix, fix.spot.x, fix.spot.z, if fix.pick == "lift" then fix.config else nil)
	elseif fix.rocks then
		local node = fix.rocks[if random then random(#fix.rocks) else 1]
		put(world, fix, node.x, node.z)
	elseif fix.id == "turn_part" then
		for _ = 1, 3 do
			local at = world:building(1, fix.building.id)
			kit.apply(world, {
				{ kind = "Move", id = at.id, floor = at.floor, x = at.x, z = at.z, rot = (at.rot + 1) % 4 },
			})
			local now = if again then again() else nil
			if now == nil or now.id ~= "turn_part" or now.building.id ~= at.id then
				return
			end
		end
		error("no way round will do")
	elseif fix.id == "set_sorter" or fix.id == "set_tube" then
		kit.apply(world, { { kind = "Configure", id = fix.building.id, config = fix.config } })
	elseif fix.id == "clash_part" then
		kit.apply(world, { { kind = "Remove", id = fix.building.id } })
	elseif fix.id == "resume_part" then
		kit.apply(world, { { kind = "Pause", id = fix.building.id, paused = false } })
	elseif fix.id == "clear_belt" then
		kit.apply(world, { { kind = "ClearBelt", id = fix.building.id, whole = true } })
	else
		error(`nothing to do for {fix.id}`)
	end
end

local function where(fix: any): string
	local at = if fix.path then fix.path[1] else fix.spot or fix.building or { x = "any", z = "" }
	return `{fix.id} {fix.pick or fix.part} {fix.item or ""} {fix.floor} {at.x},{at.z}{if fix.path
		then ` to {fix.path[#fix.path].x},{fix.path[#fix.path].z}`
		else ""}`
end

-- `isTold` when the last step says what to do but not how, which is where this player gives up.
-- Puts a machine out in the open, where nothing is next to it: where a player does who is told no more than to have one.
-- Returns whether there was room.
local function putAnywhere(world: any, fix: any, random: Random): boolean
	local preview = Preview.new(world, 1)
	local width, depth = Kinds.size(fix.pick, kit.S)
	local places: { any } = {}
	for z = 1, 23 - depth do
		for x = 1, 23 - width do
			local isFree = true
			for nearZ = z - 1, z + depth do
				for nearX = x - 1, x + width do
					isFree = isFree and preview:at(fix.floor, nearX, nearZ) == nil
				end
			end
			if isFree and Spot.check(preview, fix.pick, fix.floor, x, z, kit.S) then
				table.insert(places, { x = x, z = z })
			end
		end
	end
	if #places == 0 then
		return false
	end
	local at = places[random(#places)]
	put(world, fix, at.x, at.z)
	return true
end

-- Puts an Item Lift in place of a belt that has what is to come down on it. Returns whether there was one.
local function liftDown(world: any, fix: any, random: Random): boolean
	local places: { any } = {}
	world:forEachItem(1, fix.floor, function(lane, _, item)
		if world:itemId(item) == fix.item and lane.typeId == "belt" then
			if Spot.check(Preview.new(world, 1), "lift", fix.floor, lane.x, lane.z, lane.dir, 0) then
				table.insert(places, lane)
			end
		end
	end)
	if #places == 0 then
		return false
	end
	local at = places[random(#places)]
	put(world, fix, at.x, at.z, 0)
	return true
end

export type Followed = { ok: boolean, why: string?, steps: { string }, isTold: boolean? }

local function isExact(fix: any): boolean
	return fix.path ~= nil
		or fix.spot ~= nil
		or fix.rocks ~= nil
		or (
			fix.building ~= nil
			and table.find({ "feed_part", "feed_forge", "geode_line", "join_part", "stuck_part" }, fix.id) == nil
		)
end

-- Follows the guide until the items sell.
function mending.follow(world: any, items: { string }, options: any, random: Random, most: number?): Followed
	local steps: { string } = {}
	while true do
		local fix, runs = mending.ask(world, items, options)
		if fix == nil then
			if mending.sells(world, items) then
				return { ok = true, why = nil, steps = steps }
			end
			-- Something may have come to a machine since that doesn't belong there.
			local late = mending.ask(world, items, options)
			if late == nil then
				return { ok = false, why = if runs then "it says all is well" else "it says nothing", steps = steps }
			end
			fix = late
		end
		if #steps >= (most or MOST_STEPS) then
			return { ok = false, why = "it goes on and on", steps = steps }
		end
		table.insert(steps, where(fix))
		if
			not isExact(fix)
			and (
				(fix.id == "place_machine" and putAnywhere(world, fix, random))
				or (fix.id == "place_lift" and liftDown(world, fix, random))
			)
		then
			mending.run(world, CLEAR_TICKS)
			continue
		elseif not isExact(fix) then
			return { ok = false, why = "it says no more than that", steps = steps, isTold = true }
		end
		local ok, problem = pcall(function(): any
			mending.act(world, fix, random, function()
				local now = mending.ask(world, items, options)
				return now
			end)
			return nil
		end)
		if not ok then
			return { ok = false, why = tostring(problem), steps = steps }
		end
		mending.run(world, CLEAR_TICKS)
	end
end

-- What came of doing all that the guide says for a while: each step, how often it came up and how often it was done, the most
-- that a belt of old items was cleared, the last step that is not one to carry out by itself and whether it still stands at
-- the end, how many sold, and the longest that nothing sold and nothing was said, in seconds.
export type Obeyed = {
	steps: { string },
	times: { [string]: number },
	done: { [string]: number },
	cleared: number,
	told: string?,
	isStuck: boolean,
	locked: string?,
	sales: number,
	last: number,
	silent: number,
}

-- How long the player takes to do as the card says.
local ACT_SECONDS = 3

-- Leaves a factory running for a while with the guide on, as Guide has it, for a player who does each thing it says and
-- nothing else.
function mending.obey(world: any, items: { string }, options: any, seconds: number, random: Random): Obeyed
	local obeyed: Obeyed = {
		steps = {},
		times = {},
		done = {},
		cleared = 0,
		told = nil,
		isStuck = false,
		locked = nil,
		sales = 0,
		last = 0,
		silent = 0,
	}
	local cleared: { [string]: number } = {}
	local wanted: { [string]: boolean } = {}
	for _, item in items do
		wanted[item] = true
	end
	local stalled = mending.stalled()
	local built = 0
	local showing: string? = nil
	local since, spokeAt = 0, 0
	world:drainStats(1)
	for tick = 1, seconds * 10 do
		world:stepPlot(1)
		local now = tick / 10
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				stalled:sold(now, event.item, built)
				if wanted[event.item] then
					obeyed.sales += 1
					obeyed.last = now
				end
			end
		end
		stalled:count(now, "quest", obeyed.sales)
		if tick % 2 == 1 then
			continue
		end
		local preview = Preview.new(world, 1)
		local fix = stalled:look(now, `{built}`, preview, items, function()
			return {
				preview = preview,
				options = {
					knows = options.knows,
					has = options.has,
					floors = options.floors,
					standing = options.standing,
					jams = world:jams(1),
					carries = function(id: number): string?
						return world:carries(1, id, wanted)
					end,
				},
			}
		end, function(id: number, item: string?): boolean
			return world:isJammed(1, id, item)
		end)
		local name = if fix then where(fix) else nil
		-- Each time takes away some of what lies there.
		local isOld = fix ~= nil and fix.id == "clear_belt" and not fix.again
		if name ~= showing then
			showing, since = name, now
			if name then
				table.insert(obeyed.steps, name)
				if not isOld then
					obeyed.times[name] = (obeyed.times[name] or 0) + 1
				end
				local from = if fix.item then Sources.layerOf(fix.item) else nil
				if (fix.pick and not options.has(fix.pick)) or (from and from > options.floors) then
					obeyed.locked = name
				end
			end
		end
		if fix then
			spokeAt = now
			if now - since >= ACT_SECONDS then
				local isDone = true
				if isExact(fix) then
					mending.act(world, fix, random, function()
						return (mending.ask(world, items, options))
					end)
				elseif fix.id == "place_machine" then
					isDone = putAnywhere(world, fix, random)
				elseif fix.id == "place_lift" then
					isDone = liftDown(world, fix, random)
				else
					isDone = false
				end
				obeyed.isStuck = not isDone
				if isDone and name then
					local list = if isOld then cleared else obeyed.done
					list[name] = (list[name] or 0) + 1
					obeyed.cleared = math.max(obeyed.cleared, cleared[name] or 0)
				end
				if not isDone then
					obeyed.told = name
				elseif fix.id ~= "clear_belt" then
					built += 1
				end
				since = now
			end
		end
		obeyed.silent = math.max(obeyed.silent, now - math.max(obeyed.last, spokeAt))
	end
	obeyed.isStuck = obeyed.isStuck and showing ~= nil and showing == obeyed.told
	return obeyed
end

-- What is unlocked by a quest, as Mend asks for it.
function mending.has(layer: number, quest: number): (typeId: string) -> boolean
	local open: { [string]: boolean } = {}
	for on = 1, layer do
		for index, def in Content.quests[on] do
			if on < layer or index < quest then
				for _, unlock in def.unlocks do
					if unlock.kind == "building" then
						open[unlock.id] = true
					end
				end
			end
		end
	end
	return function(typeId)
		return open[typeId] == true
	end
end

-- The factories in which a quest is under way: the least that sells what it asks for, if anything does, and all there
-- could be.
function mending.lean(layer: number, quest: number, items: { string }): string?
	local best: string?, fewest = nil, math.huge
	for _, id in factories.steps(layer, quest) do
		local factory = factories.by(layer, quest, { id })
		if #factory.steps < fewest then
			local supply = Supply.of(Preview.new(factory.world, 1), { knows = factory.knows })
			for _, item in items do
				if supply.sold[item] then
					best, fewest = id, #factory.steps
				end
			end
		end
	end
	return best
end

return mending
