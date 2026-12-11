--!strict

local Content = require("../../../src/shared/content/Content")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = simkit.N, simkit.E, simkit.S, simkit.W
local put, run, join = simkit.put, simkit.run, simkit.join

local NODES = {
	{ x = 2, z = 9, item = "ore" },
	{ x = 6, z = 9, item = "geode" },
	{ x = 10, z = 9, item = "coal" },
	{ x = 14, z = 9, item = "ore", rich = true },
	{ x = 2, z = 17, item = "coal" },
	{ x = 14, z = 17, item = "ore" },
}

-- Ore becomes bars, and bars and coal become alloy. Geodes are cracked on floor 2 and lifted back up. A splitter sends
-- some ore straight to the Core, across a bridge.
local FACTORY = join(
	{
		put("drill", 2, 9, S),
		put("splitter", 3, 12, S),
		put("forge", 3, 13, S),
		put("bridge", 6, 12, E),
		put("drill", 10, 9, E),
		put("assembler", 4, 18, E),
		put("drill", 2, 17, E),
		put("drill", 6, 9, W),
		put("drill", 14, 9, S, { tier = 3 }),
		put("portal", 18, 14, N),
	},
	run(3, 11, S, 1),
	-- From the splitter to the Core.
	run(4, 12, E, 2),
	run(7, 12, E, 4),
	run(11, 12, S, 10),
	-- Bars down to the assembler, and coal across to it.
	run(4, 15, E, 1),
	run(5, 15, S, 3),
	run(4, 17, S, 1),
	-- Alloy to the Core.
	run(7, 19, E, 3),
	run(10, 19, S, 3),
	-- Geodes over the bridge to the lift.
	run(5, 10, N, 2),
	run(5, 8, E, 1),
	run(6, 8, E, 3),
	run(9, 8, N, 2),
	{ put("lift", 9, 6, N, { config = 0 }) },
	run(9, 5, N, 1, 2),
	{ put("cracker", 8, 3, N, { floor = 2 }) },
	run(8, 2, E, 4, 2),
	{ put("lift", 12, 2, E, { floor = 2, config = 1 }) },
	run(13, 2, E, 5),
	run(18, 2, S, 12),
	-- Rich ore joins it.
	run(15, 11, E, 3)
)

-- For each item: what has been made, less what is left or sold or used. Should be 0.
local function unaccounted(world: Sim.World, sold: Types.Counts, produced: Types.Counts): { [string]: number }
	local made = function(item: string): number
		return simkit.total(produced, item)
	end
	local used: { [string]: number } = {
		ore = made("bar"),
		coal = made("alloy"),
		bar = made("alloy") * 2,
		geode = made("gem_a") + made("gem_b"),
	}
	local result: { [string]: number } = {}
	for _, item in world.catalog.content.items do
		local id = item.id
		local held = simkit.held(world, id)
		local left = simkit.riding(world, id) + held.waiting + held.working + held.leaving
		result[id] = made(id) - simkit.total(sold, id) - left - (used[id] or 0)
	end
	return result
end

local function addCounts(into: Types.Counts, from: Types.Counts)
	for item, variants in from do
		into[item] = into[item] or {}
		for variant, count in variants do
			into[item][variant] = (into[item][variant] or 0) + count
		end
	end
end

-- How many items the machines on a plot have passed through.
local function passedCount(world: Sim.World): number
	local count = 0
	world:forEachBuilding(1, function(building)
		count += world:passedCount(1, building.id)
	end)
	return count
end

-- Returns what was sold, and how many items were passed through.
local function checkConservation(
	world: Sim.World,
	ticks: number,
	before: ((tick: number) -> ())?
): (Types.Counts, number)
	local sold: Types.Counts, produced: Types.Counts = {}, {}
	local passed, passedBefore = 0, passedCount(world)
	for tick = 1, ticks do
		if before then
			before(tick)
		end
		world:step()
		if tick % 50 == 0 then
			local stats = world:drainStats(1)
			addCounts(sold, stats.soldCount)
			addCounts(produced, stats.produced)
			passed += simkit.sum(stats.passed)
			expect(passedCount(world) - passedBefore).toBe(passed)
			for item, count in unaccounted(world, sold, produced) do
				expect(`{item}: {count}`).toBe(`{item}: 0`)
			end
		end
	end
	return sold, passed
end

-- A random command, not always a valid one.
local function randomCommand(world: Sim.World, rng: simkit.Rng): Types.Command
	local id = rng(1, math.max(1, world.plots[1].nextId))
	local pick = rng(1, 21)
	if pick <= 9 then
		return simkit.randomPlace(world, rng) or { kind = "Remove", id = id }
	elseif pick <= 11 then
		return { kind = "Remove", id = id }
	elseif pick <= 13 then
		return {
			kind = "Move",
			id = id,
			floor = rng(1, 3),
			x = rng(-1, 24),
			z = rng(-1, 24),
			rot = rng(0, 4),
		}
	elseif pick <= 15 then
		return { kind = "SetTier", id = id, tier = rng(0, 4) }
	elseif pick == 16 then
		return { kind = "Configure", id = id, config = rng(0, 5) }
	elseif pick == 17 then
		return { kind = "SetSpeed", permille = rng(0, 3) * 700 }
	elseif pick == 18 then
		return { kind = "Boost", buildingIds = { id, id + 1 }, permille = 3000, untilTick = world:tick(1) + rng(0, 50) }
	elseif pick == 19 then
		return { kind = "SetNextVariant", drillId = id, variant = if rng(1, 2) == 1 then "shiny" else "golden" }
	elseif pick == 20 then
		return { kind = "UnlockRecipe", recipeId = if rng(1, 2) == 1 then "bars" else "alloys" }
	end
	return if rng(1, 10) == 1 then { kind = "ClearItems" } else { kind = "UnlockFloor", floor = rng(0, 4) }
end

describe("conservation", function()
	it("holds in a factory with every kind of machine", function()
		local world = simkit.world(simkit.content(NODES), FACTORY)
		local sold, passed = checkConservation(world, 5000)
		expect(passed > 100).toBe(true)
		for _, item in { "ore", "alloy", "gem_a", "gem_b" } do
			expect(simkit.total(sold, item) > 0).toBe(true)
		end
	end)

	it("holds while it is upgraded, boosted and reconfigured", function()
		local world = simkit.world(simkit.content(NODES), FACTORY)
		local rng = simkit.rng(11)
		checkConservation(world, 5000, function(tick)
			if tick % 20 == 0 then
				local id = rng(1, world.plots[1].nextId - 1)
				local pick = rng(1, 4)
				if pick == 1 then
					world:apply(1, { kind = "SetTier", id = id, tier = rng(1, 3) })
				elseif pick == 2 then
					world:apply(1, { kind = "SetSpeed", permille = rng(1, 5) * 500 })
				elseif pick == 3 then
					world:apply(1, { kind = "SetNextVariant", drillId = id, variant = "golden" })
				else
					world:apply(1, {
						kind = "Boost",
						buildingIds = { id },
						permille = 3000,
						untilTick = world:tick(1) + 100,
					})
				end
			end
		end)
	end)

	it("holds on plots put together at random", function()
		local passed = 0
		for seed = 1, 10 do
			local world = simkit.world(simkit.content(NODES, 2), {})
			local rng = simkit.rng(seed)
			for _ = 1, 150 do
				local command = simkit.randomPlace(world, rng)
				-- Generators use fuel up without counting it.
				if command and (command :: any).typeId ~= "generator" then
					world:apply(1, command)
					world:step()
				end
			end
			world:apply(1, { kind = "SetSpeed", permille = 0 })
			world:apply(1, { kind = "ClearItems" })
			world:step()
			world:drainStats(1)
			world:apply(1, { kind = "SetSpeed", permille = 1000 })
			local _, count = checkConservation(world, 1000)
			passed += count
		end
		expect(passed > 0).toBe(true)
	end)

	it("holds where machines pass through most of what they get", function()
		local items = { "ore", "coal", "geode", "ore", "coal", "ore" }
		local nodes: { Types.NodeDef } = {}
		local layout = join(
			run(12, 2, S, 6, 1, 2),
			{ put("forge", 12, 8, S), put("assembler", 11, 11, S), put("cracker", 12, 15, S) },
			run(12, 10, S, 1, 1, 2),
			run(12, 14, S, 1, 1, 2),
			run(13, 17, S, 5, 1, 2)
		)
		for index, item in items do
			local left = index % 2 == 1
			local x, z = if left then 10 else 13, 2 + (index - 1) // 2 * 2
			table.insert(nodes, { x = x, z = z, item = item })
			table.insert(layout, put("drill", x, z, if left then E else W))
		end
		local world = simkit.world(simkit.content(nodes), layout)
		local sold, passed = checkConservation(world, 5000)
		expect(passed > 2000).toBe(true)
		for _, item in { "ore", "coal", "alloy", "gem_a", "gem_b" } do
			expect(simkit.total(sold, item) > 0).toBe(true)
		end
	end)
end)

describe("determinism", function()
	it("gives the same hash on every tick for the same commands", function()
		local content = simkit.content(NODES)
		local first, second = simkit.world(content, {}), simkit.world(content, {})
		local rng = simkit.rng(5)
		local rejected = 0
		local hashes: { [number]: boolean } = {}
		local distinct = 0
		for _ = 1, 1000 do
			local command = randomCommand(first, rng)
			first:apply(1, command)
			second:apply(1, table.clone(command) :: any)
			first:step()
			second:step()
			local hash = first:hash(1)
			expect(second:hash(1)).toBe(hash)
			if not hashes[hash] then
				hashes[hash] = true
				distinct += 1
			end
			local a, b = first:drainStats(1), second:drainStats(1)
			expect(b.soldValue).toBe(a.soldValue)
			expect(#b.events).toBe(#a.events)
			for _, event in a.events do
				rejected += if event.kind == "Rejected" then 1 else 0
			end
		end
		expect(distinct).toBe(1000)
		-- Both kinds were tried.
		expect(rejected > 50 and rejected < 900).toBe(true)
	end)

	it("gives the same hash on every tick while items pass through machines", function()
		local content = simkit.content(NODES)
		local first, second = simkit.world(content, FACTORY), simkit.world(content, FACTORY)
		local rng = simkit.rng(6)
		local passed = 0
		for tick = 1, 2000 do
			if tick % 10 == 0 then
				local id = rng(1, first.plots[1].nextId - 1)
				local command: any = if rng(1, 2) == 1
					then { kind = "SetTier", id = id, tier = rng(1, 3) }
					else { kind = "SetNextVariant", drillId = id, variant = "shiny" }
				first:apply(1, command)
				second:apply(1, command)
			end
			first:step()
			second:step()
			expect(second:hash(1)).toBe(first:hash(1))
			local a, b = first:drainStats(1), second:drainStats(1)
			expect(b.passed).toEqual(a.passed)
			passed += simkit.sum(a.passed)
		end
		expect(passed > 100).toBe(true)
	end)

	it("doesn't depend on the order things were placed in", function()
		local function build(order: { number }): Sim.World
			local world = Sim.new(simkit.content(NODES))
			world:addPlot(1, 1)
			world:apply(1, { kind = "UnlockFloor", floor = 3 })
			for _, index in order do
				local command = table.clone(FACTORY[index]) :: any
				command.kind = "Place"
				world:apply(1, command)
			end
			return world
		end

		-- The cracker's rolls depend on its id, so it has to come first every time.
		local order = {}
		for index, entry in FACTORY do
			table.insert(order, if entry.typeId == "cracker" then 1 else #order + 1, index)
		end
		local expected: { [number]: number } = {}
		local rng = simkit.rng(9)
		for _ = 1, 5 do
			local world = build(order)
			for tick = 1, 1500 do
				world:step()
				if tick % 100 == 0 then
					local hash = world:hash(1)
					expected[tick] = expected[tick] or hash
					expect(hash).toBe(expected[tick])
				end
			end
			for i = #order, 3, -1 do
				local j = rng(2, i)
				order[i], order[j] = order[j], order[i]
			end
		end
	end)

	it("doesn't depend on the order of a layout", function()
		local rng = simkit.rng(2)
		local layout = table.clone(FACTORY)
		local expected: number? = nil
		for _ = 1, 4 do
			local world = simkit.world(simkit.content(NODES), layout)
			simkit.steps(world, 1000)
			expected = expected or world:hash(1)
			expect(world:hash(1)).toBe(expected)
			for i = #layout, 2, -1 do
				local j = rng(1, i)
				layout[i], layout[j] = layout[j], layout[i]
			end
		end
	end)

	it("notices differences", function()
		local content = simkit.content(NODES)
		local function hashAfter(change: ((Sim.World) -> ())?): number
			local world = simkit.world(content, FACTORY)
			simkit.steps(world, 200)
			if change then
				change(world)
			end
			return world:hash(1)
		end
		local same = hashAfter()
		expect(hashAfter()).toBe(same)
		for _, change in
			{
				function(world: Sim.World)
					world:step()
				end,
				function(world: Sim.World)
					local lane = world.plots[1].byId[simkit.id(world, 3, 11)].lanes[1]
					lane.pos[1] = (lane.pos[1] or 0) + 1
					lane.dat[1] = lane.dat[1] or 1025
					lane.n = math.max(lane.n, 1)
				end,
				function(world: Sim.World)
					(world.plots[1].byId[simkit.id(world, 2, 9)].station :: any).nextVariant = 2
				end,
				function(world: Sim.World)
					world.plots[1].speed = 1001
				end,
			} :: { (Sim.World) -> () }
		do
			expect(hashAfter(change) == same).toBe(false)
		end
		-- Counters and draining them don't count.
		expect(hashAfter(function(world)
			world:drainStats(1);
			(world.plots[1].byId[simkit.id(world, 3, 13)].station :: any).passed += 1
		end)).toBe(same)
	end)
end)

describe("snapshot", function()
	it("carries on exactly where the plot was", function()
		for seed = 1, 4 do
			local content = simkit.content(NODES)
			local world = simkit.world(content, FACTORY, seed)
			local rng = simkit.rng(seed)
			for _ = 1, 400 do
				world:apply(1, randomCommand(world, rng))
				world:step()
			end
			local copy = Sim.new(content)
			copy:restore("copy", world:snapshot(1))
			expect(copy:tick("copy")).toBe(world:tick(1))
			expect(copy:hash("copy")).toBe(world:hash(1))
			expect(buffer.tostring(copy:snapshot("copy"))).toBe(buffer.tostring(world:snapshot(1)))
			for _ = 1, 500 do
				world:step()
				copy:step()
				expect(copy:hash("copy")).toBe(world:hash(1))
			end
			-- Commands still mean the same thing.
			for _ = 1, 100 do
				local command = randomCommand(world, rng)
				world:apply(1, command)
				copy:apply("copy", command)
				world:step()
				copy:step()
				expect(copy:hash("copy")).toBe(world:hash(1))
			end
		end
	end)

	it("keeps what is on its way through a machine", function()
		local content = simkit.content(NODES)
		local world = simkit.world(content, FACTORY)
		local assembler = world.plots[1].byId[simkit.id(world, 4, 18)].station :: any
		local coal = world.catalog.itemIndex.coal + 1024
		for _ = 1, 4 do
			local waited = 0
			repeat
				world:step()
				waited += 1
			until waited == 1000 or (assembler.outN > 0 and assembler.out[1] == coal)
			expect(assembler.out[1]).toBe(coal)
			expect(assembler.outN > 0).toBe(true)
			local copy = Sim.new(content)
			copy:restore(1, world:snapshot(1))
			expect(passedCount(copy)).toBe(0)
			for _ = 1, 500 do
				expect(copy:hash(1)).toBe(world:hash(1))
				world:drainStats(1)
				world:step()
				copy:step()
				expect(copy:drainStats(1).passed).toEqual(world:drainStats(1).passed)
			end
			expect(passedCount(copy) > 0).toBe(true)
		end
	end)

	it("keeps what is drawn", function()
		local content = simkit.content(NODES)
		local world = simkit.world(content, FACTORY)
		simkit.steps(world, 500)
		local copy = Sim.new(content)
		copy:restore(1, world:snapshot(1))
		local function items(from: Sim.World): { string }
			local list = {}
			from:forEachItem(1, nil, function(lane, pos, item, variant, _, side)
				table.insert(
					list,
					`{lane.floor} {lane.x} {lane.z} {lane.slot} {lane.dir} {pos} {item} {variant} {side}`
				)
			end)
			return list
		end
		expect(#items(world) > 20).toBe(true)
		expect(items(copy)).toEqual(items(world))
	end)

	it("refuses one from another version", function()
		local world = simkit.world(simkit.content(), {})
		local snapshot = world:snapshot(1)
		buffer.writeu8(snapshot, 0, 255)
		expect(function()
			world:restore(2, snapshot)
		end).toThrow("another version")
	end)
end)

describe("commands", function()
	local function outcome(world: Sim.World, command: any): string
		world:drainStats(1)
		world:apply(1, command)
		world:step()
		for _, event in world:drainStats(1).events do
			if event.kind == "Rejected" then
				expect(event.command).toEqual(command)
				return event.reason
			end
		end
		return "Ok"
	end

	it("are refused with a reason", function()
		local world = simkit.world(
			simkit.content(NODES, 2),
			{ put("belt", 5, 5, N), put("drill", 2, 9, S), put("belt", 8, 8, N, { tier = 2 }) }
		)
		local belt, drill, fast = simkit.id(world, 5, 5), simkit.id(world, 2, 9), simkit.id(world, 8, 8)
		local before = world:layout(1)
		for _, case in
			{
				{ "Occupied", { kind = "Place", typeId = "belt", floor = 1, x = 5, z = 5, rot = 0 } },
				{ "FloorLocked", { kind = "Place", typeId = "belt", floor = 3, x = 5, z = 5, rot = 0 } },
				{ "BadTier", { kind = "Place", typeId = "belt", floor = 1, x = 6, z = 5, rot = 0, tier = 9 } },
				{ "BadConfig", { kind = "Place", typeId = "belt", floor = 1, x = 6, z = 5, rot = 0, config = -1 } },
				{
					"BadConfig",
					{ kind = "Place", typeId = "sorter", floor = 1, x = 6, z = 5, rot = 0, filter = "no_such" },
				},
				{ "UnknownType", { kind = "Place", typeId = "core", floor = 1, x = 6, z = 5, rot = 0 } },
				{ "UnknownBuilding", { kind = "Remove", id = 99 } },
				{ "UnknownBuilding", { kind = "Remove", id = -1 } },
				{ "UnknownBuilding", { kind = "Move", id = 99, floor = 1, x = 0, z = 0, rot = 0 } },
				{ "Occupied", { kind = "Move", id = belt, floor = 1, x = 10, z = 22, rot = 0 } },
				{ "NotOnNode", { kind = "Move", id = drill, floor = 1, x = 0, z = 0, rot = 0 } },
				{ "BadTier", { kind = "SetTier", id = belt, tier = 4 } },
				{ "BadTier", { kind = "SetTier", id = belt, tier = 1.5 } },
				{ "BadTier", { kind = "SetTier", id = fast, tier = 2 } },
				{ "BadTier", { kind = "SetTier", id = fast, tier = 1 } },
				{ "BadConfig", { kind = "Configure", id = belt, config = 65536 } },
				{ "FloorUnlocked", { kind = "UnlockFloor", floor = 1 } },
				{ "UnknownFloor", { kind = "UnlockFloor", floor = 3 } },
				{ "UnknownRecipe", { kind = "UnlockRecipe", recipeId = "no_such" } },
				{ "RecipeUnlocked", { kind = "UnlockRecipe", recipeId = "alloy" } },
				{ "BadCommand", { kind = "SetSpeed", permille = -1 } },
				{ "BadCommand", { kind = "SetSpeed", permille = 0.5 } },
				{ "BadCommand", { kind = "Boost", buildingIds = { belt }, permille = math.huge, untilTick = 5 } },
				{ "BadCommand", { kind = "Boost", buildingIds = { drill }, permille = 999, untilTick = 5 } },
				{ "UnknownVariant", { kind = "SetNextVariant", drillId = drill, variant = "no_such" } },
				{ "UnknownBuilding", { kind = "SetNextVariant", drillId = belt, variant = "shiny" } },
				{ "BadCommand", { kind = "LoadLayout", buildings = { { typeId = "belt" } } } },
				{ "BadCommand", { kind = "NoSuch" } },
			} :: { { any } }
		do
			expect(outcome(world, case[2])).toBe(case[1])
		end
		expect(world:layout(1)).toEqual(before)
	end)

	it("give buildings ids that aren't used again", function()
		local world = simkit.world(simkit.content(), {})
		local place = { kind = "Place", typeId = "belt", floor = 1, x = 5, z = 5, rot = 0 } :: any
		expect(outcome(world, place)).toBe("Ok")
		local first = simkit.id(world, 5, 5)
		expect(outcome(world, { kind = "Remove", id = first })).toBe("Ok")
		expect(world:buildingAt(1, 1, 5, 5)).toBe(nil)
		expect(outcome(world, place)).toBe("Ok")
		expect(simkit.id(world, 5, 5) > first).toBe(true)
	end)

	it("report what they did", function()
		local world = simkit.world(simkit.content(), {})
		local place = { kind = "Place", typeId = "belt", floor = 1, x = 5, z = 5, rot = 0 } :: any
		local function kinds(command: any): { string }
			world:apply(1, command)
			world:step()
			local list = {}
			for _, event in world:drainStats(1).events do
				table.insert(list, event.kind)
			end
			return list
		end
		expect(kinds(place)).toEqual({ "Placed" })
		local id = simkit.id(world, 5, 5)
		expect(kinds({ kind = "SetTier", id = id, tier = 2 })).toEqual({ "Changed" })
		expect(kinds({ kind = "Move", id = id, floor = 1, x = 6, z = 5, rot = 1 })).toEqual({ "Changed" })
		expect(kinds({ kind = "Remove", id = id })).toEqual({ "Removed" })
	end)

	it("apply in the order they came, at the start of the next tick", function()
		local world = simkit.world(simkit.content(), {})
		world:apply(1, { kind = "Place", typeId = "belt", floor = 1, x = 5, z = 5, rot = 0 })
		world:apply(1, { kind = "Place", typeId = "forge", floor = 1, x = 5, z = 5, rot = 0 })
		expect(world:buildingAt(1, 1, 5, 5)).toBe(nil)
		world:step()
		local building = world:buildingAt(1, 1, 5, 5) :: any
		expect(building.typeId).toBe("belt")
	end)

	it("move a building with its tier and setting, but not its items", function()
		local world = simkit.world(
			simkit.content(NODES),
			join(
				{ put("drill", 2, 9, S, { tier = 2 }), put("sorter", 3, 11, S, { filter = "coal" }) },
				run(3, 12, S, 3)
			)
		)
		simkit.steps(world, 300)
		local sorter = simkit.id(world, 3, 11)
		local belts = simkit.riding(world)
		expect(outcome(world, { kind = "Move", id = sorter, floor = 2, x = 8, z = 8, rot = W })).toBe("Ok")
		local building = world:building(1, sorter) :: any
		expect(building.config).toBe(2)
		expect(building.floor).toBe(2)
		expect(simkit.riding(world)).toBe(belts - 2)
		expect(world:buildingAt(1, 1, 3, 11)).toBe(nil)

		local drill = simkit.id(world, 2, 9)
		expect(outcome(world, { kind = "Move", id = drill, floor = 1, x = 14, z = 17, rot = N })).toBe("Ok")
		building = world:building(1, drill) :: any
		expect(building.tier).toBe(2)
		expect(simkit.id(world, 15, 18)).toBe(drill)
	end)

	it("only take the items in what is removed", function()
		local layout = join({ put("drill", 2, 9, S) }, run(3, 11, S, 5))
		local world = simkit.world(simkit.content(NODES), layout)
		simkit.steps(world, 600)
		expect(simkit.riding(world)).toBe(10)
		expect(outcome(world, { kind = "Remove", id = simkit.id(world, 3, 13) })).toBe("Ok")
		expect(simkit.riding(world)).toBe(8)
		expect(simkit.held(world, "ore").leaving).toBe(1)
	end)

	it("turn a lift around when there is room", function()
		local world = simkit.world(simkit.content(NODES), {
			put("lift", 5, 5, N, { floor = 2 }),
			put("belt", 5, 5, N),
		})
		local lift = simkit.id(world, 5, 5, 2)
		expect(outcome(world, { kind = "Configure", id = lift, config = 1 })).toBe("Occupied")
		expect(simkit.id(world, 5, 5, 3)).toBe(lift)
		outcome(world, { kind = "Remove", id = simkit.id(world, 5, 5, 1) })
		expect(outcome(world, { kind = "Configure", id = lift, config = 1 })).toBe("Ok")
		expect(simkit.id(world, 5, 5, 1)).toBe(lift)
		expect(world:buildingAt(1, 3, 5, 5)).toBe(nil)
	end)

	it("clear every item", function()
		local world = simkit.world(simkit.content(NODES), FACTORY)
		simkit.steps(world, 800)
		world:apply(1, { kind = "SetSpeed", permille = 0 })
		world:apply(1, { kind = "ClearItems" })
		world:step()
		expect(simkit.riding(world)).toBe(0)
		for _, item in { "ore", "coal", "bar", "geode" } do
			expect(simkit.held(world, item)).toEqual({ waiting = 0, working = 0, leaving = 0 })
		end
		world:apply(1, { kind = "SetSpeed", permille = 1000 })
		simkit.steps(world, 400)
		expect(simkit.riding(world) > 20).toBe(true)
	end)

	it("load what fits of a layout and report the rest", function()
		local world = simkit.world(simkit.content(NODES), { put("belt", 5, 5, N) })
		world:apply(1, {
			kind = "LoadLayout",
			buildings = { put("belt", 5, 5, E), put("belt", 6, 5, E), put("no_such", 7, 5, E) },
		})
		world:step()
		local reasons = {}
		for _, event in world:drainStats(1).events do
			if event.kind == "Rejected" then
				table.insert(reasons, `{(event.command :: any).typeId}: {event.reason}`)
			end
		end
		expect(reasons).toEqual({ "belt: Occupied", "no_such: UnknownType" })
		expect((world:buildingAt(1, 1, 6, 5) :: any).typeId).toBe("belt")
	end)

	it("build the same layout again", function()
		local content = simkit.content(NODES)
		local sorter = put("sorter", 20, 5, N, { filter = "any_variant", tier = 2 })
		local world = simkit.world(content, join(FACTORY, { sorter, put("sorter", 21, 5, N, { filter = "bar" }) }))
		local layout = world:layout(1)
		expect(#layout).toBe(#FACTORY + 2)
		local copy = simkit.world(content, layout)
		expect(copy:layout(1)).toEqual(layout)
		expect(copy:hash(1)).toBe(world:hash(1))

		-- A sorter's item is saved by name, so it survives items being renumbered.
		local reordered = table.clone(content)
		reordered.items = table.clone(content.items)
		table.insert(reordered.items, 1, { id = "new_item", layer = 1, kind = "ore", value = 1 } :: any)
		for _, entry in simkit.world(reordered, layout):layout(1) do
			if entry.x == 21 then
				expect(entry.filter).toBe("bar")
				expect(entry.config).toBe(4)
			end
		end
	end)
end)

describe("drainStats", function()
	it("counts since the last time", function()
		local layout = join({ put("drill", 14, 17, S) }, run(15, 19, S, 3), run(15, 22, W, 2))
		local world = simkit.world(simkit.content(NODES), layout)
		simkit.steps(world, 200)
		local stats = world:drainStats(1)
		local count = stats.soldCount.ore.none
		expect(count > 3).toBe(true)
		expect(stats.soldValue).toBe(count * 2)
		expect(stats.produced.ore.none).toBe(10)
		expect(stats.events[1]).toEqual({ kind = "Sold", seller = -1, item = "ore", variant = "none", value = 2 })
		expect(#stats.events).toBe(count)
		expect(world:drainStats(1)).toEqual({
			soldCount = {},
			soldValue = 0,
			produced = {},
			passed = {},
			events = {},
		})
	end)
end)

describe("plots", function()
	it("are separate", function()
		local content = simkit.content(NODES)
		local world = simkit.world(content, FACTORY)
		world:addPlot("other", 2)
		simkit.steps(world, 100)
		expect(world:tick("other")).toBe(100)
		expect(world:layout("other")).toEqual({})
		world:stepPlot("other")
		expect(world:tick("other")).toBe(101)
		expect(world:tick(1)).toBe(101)
		world:removePlot("other")
		expect(function()
			world:tick("other")
		end).toThrow("no plot other")
	end)
end)

describe("measureRate", function()
	it("reports what a layout earns", function()
		local layout = join({ put("drill", 14, 17, S) }, run(15, 19, S, 3), run(15, 22, W, 2))
		expect(Sim.measureRate(simkit.content(NODES), layout, 1)).toEqual({
			cashPerTick = 0.1,
			soldPerTick = { ore = 0.05 },
		})
		expect(Sim.measureRate(simkit.content(NODES), layout, 1, 400)).toEqual({
			cashPerTick = 0.1,
			soldPerTick = { ore = 0.05 },
		})
	end)

	it("earns nothing from an empty plot", function()
		expect(Sim.measureRate(simkit.content(), {}, 3, 100)).toEqual({ cashPerTick = 0, soldPerTick = {} })
	end)

	it("measures the game's own first line", function()
		local layout = {
			put("drill", 11, 17, S),
			put("belt", 12, 19, S),
			put("belt", 12, 20, S),
			put("belt", 12, 21, S),
		}
		local rate = Sim.measureRate(Content, layout, 1)
		expect(rate.cashPerTick).toBe(0.1)
	end)
end)

describe("fuzz", function()
	it("holds its invariants for 10,000 ticks of random commands", function()
		for seed = 1, 2 do
			local world = simkit.world(simkit.content(NODES), FACTORY)
			local rng = simkit.rng(seed * 77)
			local passed = 0
			for tick = 1, 10000 do
				if tick % 4 == 0 then
					world:apply(1, randomCommand(world, rng))
				end
				world:step()
				local problem = simkit.broken(world)
				if problem then
					error(`seed {seed}, tick {tick}: {problem}`)
				end
				if tick % 100 == 0 then
					passed += simkit.sum(world:drainStats(1).passed)
				end
			end
			expect(passed > 50).toBe(true)
			local count = 0
			world:forEachBuilding(1, function()
				count += 1
			end)
			expect(count > 50).toBe(true)
		end
	end)
end)
