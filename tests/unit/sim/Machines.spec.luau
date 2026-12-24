--!strict

local Content = require("../../../src/shared/content/Content")
local Model = require("../../../src/shared/sim/Model")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = simkit.N, simkit.E, simkit.S, simkit.W
local put, run, join = simkit.put, simkit.run, simkit.join

local function station(world: Sim.World, x: number, z: number): Model.Station
	return world.plots[1].byId[simkit.id(world, x, z)].station :: Model.Station
end

-- Puts an item into a machine or generator by hand.
local function feed(world: Sim.World, x: number, z: number, item: string, variant: number?)
	local index = world.catalog.itemIndex[item]
	Model.addInput(station(world, x, z), index + (variant or 1) * 1024)
end

describe("recipes", function()
	it("are chosen by what arrives", function()
		local layout = join({ put("drill", 11, 6, S), put("forge", 12, 10, S) }, run(12, 8, S, 2), run(13, 12, S, 10))
		for _, case in
			{
				{ ore = "sunstone_ore", part = "sunstone_bar" },
				{ ore = "sporeglass_ore", part = "glowglass" },
				{ ore = "prism_ore", part = "prism_lens" },
			}
		do
			local content = table.clone(Content) :: any
			content.floors = { { nodes = { { x = 11, z = 6, item = case.ore } }, blocked = {} } }
			local world = simkit.world(content, layout)
			simkit.steps(world, 600)
			local stats = world:drainStats(1)
			expect(simkit.total(stats.soldCount, case.part) > 20).toBe(true)
			expect(simkit.total(stats.soldCount, case.ore)).toBe(0)
		end
	end)

	it("take their time once, at every tier", function()
		for tier, ticks in { 20, 10, 5 } do
			local world = simkit.world(simkit.content(), { put("forge", 12, 20, S, { tier = tier }) })
			feed(world, 12, 20, "ore")
			feed(world, 12, 20, "ore")
			simkit.steps(world, ticks - 1)
			expect(world:drainStats(1).soldValue).toBe(0)
			world:step()
			expect(world:drainStats(1).soldValue).toBe(8)
			simkit.steps(world, ticks - 1)
			expect(world:drainStats(1).soldValue).toBe(0)
			world:step()
			expect(world:drainStats(1).soldValue).toBe(8)
		end
	end)

	it("wait for every input", function()
		local world = simkit.world(simkit.content(), { put("assembler", 10, 19, S) })
		feed(world, 10, 19, "bar")
		feed(world, 10, 19, "coal")
		simkit.steps(world, 100)
		expect(world:drainStats(1).soldValue).toBe(0)
		feed(world, 10, 19, "bar")
		simkit.steps(world, 21)
		expect(world:drainStats(1).soldCount).toEqual({ alloy = { none = 1 } })
	end)

	it("start with the one that uses what has waited longest", function()
		local content = simkit.content()
		table.insert(content.recipes, 1, {
			id = "coal_bar",
			machine = "forge",
			inputs = { { item = "coal", count = 1 } },
			outputs = { { item = "gem_a", count = 1 } },
			ticks = 20,
		})
		local world = simkit.world(content, { put("forge", 12, 20, S) })
		feed(world, 12, 20, "ore")
		world:step()
		feed(world, 12, 20, "coal")
		feed(world, 12, 20, "ore")
		simkit.steps(world, 70)
		local order = {}
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				table.insert(order, event.item)
			end
		end
		-- The coal came before the second ore.
		expect(order).toEqual({ "bar", "gem_a", "bar" })
	end)
end)

describe("inputs", function()
	it("are refused when no recipe uses them, and the belt waits", function()
		local layout = join({ put("drill", 11, 6, S), put("forge", 12, 10, S) }, run(12, 8, S, 2), run(13, 12, S, 10))
		local world = simkit.world(simkit.content({ { x = 11, z = 6, item = "coal" } }), layout)
		simkit.steps(world, 300)
		local status, progress, waiting, leaving, item = world:view(1, simkit.id(world, 12, 10))
		expect(status).toBe("WrongItem")
		expect(item).toBe("coal")
		expect(progress).toBe(0)
		expect(waiting).toBe(0)
		expect(leaving).toBe(0)
		-- Two to a cell, and one more waiting in the drill.
		expect(simkit.riding(world, "coal")).toBe(4)
		expect(world:drainStats(1).soldCount).toEqual({})
		expect((world:view(1, simkit.id(world, 11, 6)))).toBe("BlockedOutput")
	end)

	it("are held up to three crafts' worth", function()
		local nodes = { { x = 6, z = 10, item = "ore" }, { x = 6, z = 14, item = "coal" } }
		local layout = join(
			{ put("drill", 6, 10, E), put("forge", 10, 10, E), put("assembler", 14, 10, E), put("drill", 6, 14, E) },
			run(8, 10, E, 2),
			run(12, 10, E, 2),
			run(8, 14, E, 7),
			run(15, 14, N, 2)
		)
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 1500)
		local assembler = simkit.id(world, 14, 10)
		expect(world:inputCount(1, assembler, "bar")).toBe(6)
		expect(world:inputCount(1, assembler, "coal")).toBe(3)
		local status, _, waiting, leaving = world:view(1, assembler)
		expect(status).toBe("BlockedOutput")
		expect(waiting).toBe(9)
		expect(leaving).toBe(2)
	end)

	it("come in through any side but the front", function()
		for _, case in
			{
				{ x = 12, z = 9, rot = S, takes = true },
				{ x = 13, z = 9, rot = S, takes = true },
				{ x = 11, z = 10, rot = E, takes = true },
				{ x = 11, z = 11, rot = E, takes = true },
				{ x = 14, z = 10, rot = W, takes = true },
				{ x = 14, z = 11, rot = W, takes = true },
				{ x = 12, z = 12, rot = N, takes = false },
				{ x = 13, z = 12, rot = N, takes = false },
				-- These don't point at it.
				{ x = 12, z = 9, rot = E, takes = false },
				{ x = 11, z = 10, rot = N, takes = false },
			}
		do
			local world = simkit.world(simkit.content(), {
				put("forge", 12, 10, S),
				put("belt", case.x, case.z, case.rot),
			})
			local belt = world.plots[1].byId[simkit.id(world, case.x, case.z)]
			Model.pushItem(world.plots[1], belt.lanes[1], 200, world.catalog.itemIndex.ore + 1024)
			simkit.steps(world, 10)
			expect(station(world, 12, 10).recipe ~= nil).toBe(case.takes)
		end
	end)

	it("are taken from each feeder in turn", function()
		local nodes = { { x = 6, z = 10, item = "ore" }, { x = 17, z = 10, item = "ore" } }
		local layout = join({
			put("drill", 6, 10, E, { tier = 3 }),
			put("drill", 17, 10, W, { tier = 3 }),
			put("forge", 12, 10, S),
		}, run(8, 10, E, 4), run(16, 11, W, 3), run(13, 12, S, 10))
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 500)
		-- With both belts full, each drill makes an item for each one the forge takes from its belt.
		local made = { 0, 0 }
		local last: { [number]: number } = {}
		for _ = 1, 800 do
			world:step()
			for i, x in { 6, 17 } do
				local out = station(world, x, 10).outN
				if out == 0 and last[i] == 1 then
					made[i] += 1
				end
				last[i] = out
			end
		end
		expect(simkit.total(world:drainStats(1).soldCount, "bar") >= 40).toBe(true)
		expect(made[1]).toBe(made[2])
	end)
end)

describe("outputs", function()
	it("stop the machine when they can't leave", function()
		local layout = join({ put("drill", 11, 6, S), put("forge", 12, 10, E) }, run(12, 8, S, 2))
		local world = simkit.world(simkit.content({ { x = 11, z = 6, item = "ore" } }), layout)
		simkit.steps(world, 1000)
		local id = simkit.id(world, 12, 10)
		local status, _, waiting, leaving = world:view(1, id)
		expect(status).toBe("BlockedOutput")
		expect(waiting).toBe(3)
		expect(leaving).toBe(2)
		expect(simkit.riding(world)).toBe(4)
		expect(simkit.total(world:drainStats(1).produced, "bar")).toBe(2)
		simkit.steps(world, 200)
		expect(world:drainStats(1).produced).toEqual({})
	end)

	-- How much each portal sold in some number of ticks, after a while to settle.
	local function shares(layout: any, portals: { number }, ticks: number): { number }
		local world = simkit.world(simkit.content({ { x = 11, z = 6, item = "ore" } }), layout)
		simkit.steps(world, 400)
		world:drainStats(1)
		simkit.steps(world, ticks)
		local sold: { [number]: number } = {}
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				sold[event.seller] = (sold[event.seller] or 0) + 1
			end
		end
		local list = {}
		for _, x in portals do
			table.insert(list, sold[simkit.id(world, x, 12)] or 0)
		end
		return list
	end

	local DRILL = { put("drill", 11, 6, S, { tier = 3 }) }
	local LEFT = join(run(11, 8, W, 3), run(8, 8, S, 4), { put("portal", 8, 12, N) })
	local RIGHT = join(run(12, 8, E, 3), run(15, 8, S, 4), { put("portal", 15, 12, N) })

	it("leave from any cell of the front edge", function()
		expect(shares(join(DRILL, LEFT), { 8 }, 1000)).toEqual({ 200 })
		expect(shares(join(DRILL, RIGHT), { 15 }, 1000)).toEqual({ 200 })
	end)

	it("leave from each cell of the front edge in turn", function()
		expect(shares(join(DRILL, LEFT, RIGHT), { 8, 15 }, 1000)).toEqual({ 100, 100 })
	end)

	it("skip a cell whose way out is blocked", function()
		expect(shares(join(DRILL, LEFT, run(12, 8, E, 2)), { 8 }, 1000)).toEqual({ 200 })
	end)

	it("leave from all three cells of a wide machine", function()
		local world = simkit.world(
			simkit.content(),
			{ put("assembler", 4, 4, S), put("portal", 3, 7, N), put("portal", 5, 7, N) }
		)
		for _ = 1, 30 do
			feed(world, 4, 4, "bar")
			feed(world, 4, 4, "bar")
			feed(world, 4, 4, "coal")
			simkit.steps(world, 21)
		end
		local sold: { [number]: number } = {}
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				sold[event.seller] = (sold[event.seller] or 0) + 1
			end
		end
		-- One portal is in front of two of the cells.
		expect(sold[simkit.id(world, 3, 7)]).toBe(10)
		expect(sold[simkit.id(world, 5, 7)]).toBe(20)
	end)

	it("go straight into a machine next door", function()
		local layout = { put("drill", 11, 16, S), put("forge", 12, 18, S) }
		local world =
			simkit.world(simkit.content({ { x = 11, z = 16, item = "ore" } }), join(layout, run(13, 20, S, 2)))
		simkit.steps(world, 400)
		expect(simkit.total(world:drainStats(1).soldCount, "bar") > 10).toBe(true)
	end)
end)

describe("backing up", function()
	-- Drills along a belt that runs south to z = 9, and what is below it.
	local COLUMN = 12
	local function column(drills: { { item: string, tier: number? } }, tier: number, below: { any }, unlock: string?)
		local nodes, layout = {}, run(COLUMN, 2, S, 8, 1, tier)
		for index, drill in drills do
			local left = index % 2 == 1
			local x = if left then COLUMN - 2 else COLUMN + 1
			local z = 2 + (index - 1) // 2 * 2
			table.insert(nodes, { x = x, z = z, item = drill.item })
			table.insert(layout, put("drill", x, z, if left then E else W, { tier = drill.tier }))
		end
		local world = simkit.world(simkit.content(nodes), join(layout, below))
		if unlock then
			world:apply(1, { kind = "UnlockRecipe", recipeId = unlock })
			world:step()
		end
		return world
	end

	-- What is left of each item that was made: sold, used, or somewhere on the plot. All 0.
	local function unaccounted(world: Sim.World, made: Types.Counts, sold: Types.Counts, used: { [string]: number })
		local result = {}
		for _, def in world.catalog.content.items do
			local id = def.id
			local held = simkit.held(world, id)
			local left = simkit.riding(world, id) + held.waiting + held.working + held.leaving
			result[id] = simkit.total(made, id) - simkit.total(sold, id) - left - (used[id] or 0)
		end
		return result
	end

	it("sends nothing out but what the machine makes", function()
		local world =
			column({ { item = "ore" }, { item = "geode" } }, 1, join({ put("forge", 12, 10, S) }, run(12, 12, S, 10)))
		local forge = simkit.id(world, 12, 10)
		local made, sold = {}, {}
		for _ = 1, 600 do
			world:step()
			local stats = world:drainStats(1)
			for item, variants in stats.produced do
				made[item] = { none = simkit.total(made, item) + variants.none }
			end
			for item, variants in stats.soldCount do
				sold[item] = { none = simkit.total(sold, item) + variants.none }
			end
			-- No geode gets past the forge.
			world:forEachItem(1, 1, function(lane, _, item)
				if world:itemId(item) == "geode" then
					expect(lane.z < 10).toBe(true)
				end
			end)
		end
		expect(simkit.total(sold, "geode")).toBe(0)
		expect(simkit.total(sold, "ore")).toBe(0)
		-- Once a geode reaches it, nothing else can either.
		local status, _, _, _, item = world:view(1, forge)
		expect(status).toBe("WrongItem")
		expect(item).toBe("geode")
		local left = unaccounted(world, made, sold, { ore = simkit.total(made, "bar") })
		expect(left).toEqual({ ore = 0, coal = 0, bar = 0, alloy = 0, geode = 0, gem_a = 0, gem_b = 0, bolt = 0 })
		local hash = world:hash(1)
		simkit.steps(world, 100)
		world.plots[1].tick -= 100
		expect(world:hash(1)).toBe(hash)
	end)

	it("backs up to the drills when a machine is too slow, and a second machine behind a splitter fixes it", function()
		-- Four drills make 4 ore every 20 ticks, and a forge makes 1 bar in that time.
		local function rate(below: { any }): (number, number)
			local world = column({ { item = "ore" }, { item = "ore" }, { item = "ore" }, { item = "ore" } }, 2, below)
			simkit.steps(world, 1000)
			world:drainStats(1)
			simkit.steps(world, 400)
			local stats = world:drainStats(1)
			expect(simkit.total(stats.soldCount, "ore")).toBe(0)
			local jammed = 0
			for _, x in { 10, 13 } do
				for _, z in { 2, 4 } do
					local status = world:view(1, simkit.id(world, x, z))
					jammed += if status == "BlockedOutput" then 1 else 0
				end
			end
			return simkit.total(stats.soldCount, "bar"), jammed
		end
		local one, jammedOne = rate(join({ put("forge", 12, 10, S) }, run(12, 12, S, 10, 1, 2)))
		expect(one).toBe(20)
		expect(jammedOne > 0).toBe(true)
		-- A splitter sends every other ore to a second forge beside the first.
		local two, jammedTwo = rate(
			join(
				{ put("splitter", 12, 10, S), put("forge", 12, 11, S), put("forge", 14, 11, S) },
				run(13, 10, E, 1, 1, 2),
				run(14, 10, S, 1, 1, 2),
				run(12, 13, S, 9, 1, 2),
				run(14, 13, W, 1, 1, 2),
				run(13, 13, S, 9, 1, 2)
			)
		)
		expect(two).toBe(40)
		expect(jammedTwo > 0).toBe(true)
	end)

	it("aren't marked as refusing what a splitter sends another way", function()
		local world = column(
			{ { item = "ore" }, { item = "geode" } },
			1,
			join({ put("splitter", 12, 10, S), put("forge", 13, 10, S) }, run(12, 11, S, 11), run(13, 12, S, 10))
		)
		local refused = 0
		for _ = 1, 400 do
			world:step()
			local forge = world.plots[1].byId[simkit.id(world, 13, 10)].station :: any
			refused += if forge.refused ~= 0 then 1 else 0
		end
		expect(refused).toBe(0)
		expect(simkit.refusing(world)).toEqual({})
		local stats = world:drainStats(1)
		expect(simkit.total(stats.soldCount, "geode") > 0).toBe(true)
		expect(simkit.total(stats.soldCount, "bar") > 0).toBe(true)
	end)

	for _, case in
		{
			-- The assembler takes 2 bars and 1 coal every 20 ticks.
			{ name = "at 2:1", drills = { "bar", "coal", "bar" }, alloy = 20 },
			{ name = "at 2:1, two to one belt and one from the side", drills = { "bar", "bar", "coal" }, alloy = 20 },
		}
	do
		it(`keeps a mixed belt moving when it is the recipe's mix, {case.name}`, function()
			local drills = {}
			for i, item in case.drills do
				drills[i] = { item = item }
			end
			local world = column(drills, 2, join({ put("assembler", 11, 10, S) }, run(12, 13, S, 9, 1, 2)))
			simkit.steps(world, 1000)
			world:drainStats(1)
			for _ = 1, 10 do
				simkit.steps(world, 400)
				local sold = world:drainStats(1).soldCount
				expect(simkit.total(sold, "alloy")).toBe(case.alloy)
			end
			expect(simkit.held(world, "bar").waiting <= 4).toBe(true)
			expect(simkit.held(world, "coal").waiting <= 2).toBe(true)
		end)
	end

	for _, case in
		{
			{ name = "as fast as it works", drills = { "ore", "bolt" } },
			{ name = "faster than it works, so that the belt backs up", drills = { "ore", "bolt", "ore", "bolt" } },
			{ name = "faster than it works, in another order", drills = { "ore", "bolt", "bolt", "ore" } },
		}
	do
		it(`keeps a mixed belt moving at 1:1, for a recipe that takes one of each, {case.name}`, function()
			local drills = {}
			for i, item in case.drills do
				drills[i] = { item = item }
			end
			local world = column(drills, 2, join({ put("assembler", 11, 10, S) }, run(12, 13, S, 9, 1, 2)), "bars")
			simkit.steps(world, 1000)
			world:drainStats(1)
			for _ = 1, 10 do
				simkit.steps(world, 400)
				-- One ore and one bolt make 2 bars, every 20 ticks.
				expect(simkit.total(world:drainStats(1).soldCount, "bar")).toBe(40)
			end
		end)
	end

	it("says what it needs when a belt brings far too much of one thing", function()
		for _, case in
			{
				{ many = "bar", few = "coal" },
				{ many = "coal", few = "bar" },
			}
		do
			local drills = {}
			for i = 1, 5 do
				drills[i] = { item = case.many }
			end
			drills[6] = { item = case.few }
			local world = column(drills, 2, join({ put("assembler", 11, 10, S) }, run(12, 13, S, 9, 1, 2)))
			local assembler = simkit.id(world, 11, 10)
			simkit.steps(world, 3000)
			world:drainStats(1)
			simkit.steps(world, 400)
			-- Stuck behind a full load of the one it has too many of, waiting for the other.
			expect(world:drainStats(1).soldCount).toEqual({})
			local status, _, _, _, item = world:view(1, assembler)
			expect(status).toBe("IdleNoInput")
			expect(item).toBe(case.few)
			expect(simkit.broken(world)).toBe(nil)
		end
	end)

	it("takes each input from a side of its own at full speed", function()
		local nodes = {
			{ x = 4, z = 4, item = "bar" },
			{ x = 4, z = 7, item = "bar" },
			{ x = 12, z = 0, item = "coal" },
		}
		local layout = join({
			put("drill", 4, 4, E),
			put("drill", 4, 7, E),
			put("drill", 12, 0, S),
			put("assembler", 12, 4, S),
		}, run(6, 5, E, 6), run(6, 7, N, 2), run(12, 2, S, 2), run(13, 7, S, 15))
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 1000)
		world:drainStats(1)
		simkit.steps(world, 400)
		expect(simkit.total(world:drainStats(1).soldCount, "alloy")).toBe(20)
	end)

	it("switches recipe when what comes in changes, and keeps what it can't use yet", function()
		local world = simkit.world(simkit.content(), join({ put("assembler", 12, 4, S) }, run(13, 7, S, 15)))
		world:apply(1, { kind = "UnlockRecipe", recipeId = "bars" })
		world:step()
		-- A bar left over from making alloy, then ore and bolts for the boosted bars.
		feed(world, 12, 4, "bar")
		simkit.steps(world, 30)
		for _ = 1, 2 do
			feed(world, 12, 4, "ore")
			feed(world, 12, 4, "bolt")
		end
		simkit.steps(world, 45)
		local stats = world:drainStats(1)
		expect(simkit.total(stats.produced, "bar")).toBe(4)
		expect(station(world, 12, 4).inCount[world.catalog.itemIndex.bar]).toBe(1)
		-- Coal comes after all, and the bar is used.
		feed(world, 12, 4, "bar")
		feed(world, 12, 4, "coal")
		simkit.steps(world, 21)
		expect(simkit.total(world:drainStats(1).produced, "alloy")).toBe(1)
	end)

	it("takes an input of another recipe while it holds some of one that can't run", function()
		-- Holding a bar and coal for an alloy, it still takes the bolt that makes three alloys out of that bar.
		local world = simkit.world(simkit.content(), { put("assembler", 12, 4, S), put("belt", 13, 3, S) })
		world:apply(1, { kind = "UnlockRecipe", recipeId = "alloys" })
		world:step()
		feed(world, 12, 4, "bar")
		feed(world, 12, 4, "coal")
		local belt = world.plots[1].byId[simkit.id(world, 13, 3)]
		Model.pushItem(world.plots[1], belt.lanes[1], 200, world.catalog.itemIndex.bolt + 1024)
		simkit.steps(world, 30)
		expect(simkit.riding(world)).toBe(0)
		expect(simkit.total(world:drainStats(1).produced, "alloy")).toBe(3)
		expect(station(world, 12, 4).inCount[world.catalog.itemIndex.coal]).toBe(1)
	end)

	it("holds three crafts' worth of each input that its recipes use, and none of anything else", function()
		local world = simkit.world(simkit.content(), { put("assembler", 12, 4, S) })
		world:apply(1, { kind = "UnlockRecipe", recipeId = "alloys" })
		world:step()
		local caps = station(world, 12, 4).caps
		local index = world.catalog.itemIndex
		expect(caps[index.bar]).toBe(6)
		expect(caps[index.coal]).toBe(3)
		expect(caps[index.bolt]).toBe(3)
		expect(caps[index.ore]).toBe(nil)
		expect(caps[index.geode]).toBe(nil)
	end)

	it("stops when nothing can leave, and carries on once it can", function()
		local drills = { { item = "ore" }, { item = "ore" }, { item = "ore" } }
		local world = column(drills, 1, join({ put("forge", 12, 10, S) }, run(12, 12, S, 5)))
		simkit.steps(world, 1500)
		world:drainStats(1)
		local forge = simkit.id(world, 12, 10)
		local status, _, waiting, leaving = world:view(1, forge)
		expect(status).toBe("BlockedOutput")
		expect(waiting).toBe(3)
		expect(leaving).toBe(2)
		local hash = world:hash(1)
		for _ = 1, 200 do
			world:step()
			expect(simkit.broken(world)).toBe(nil)
		end
		expect(world:drainStats(1).produced).toEqual({})
		-- Only the tick has changed.
		world.plots[1].tick -= 200
		expect(world:hash(1)).toBe(hash)
		world.plots[1].tick += 200

		world:apply(1, { kind = "LoadLayout", buildings = run(12, 17, S, 5) })
		simkit.steps(world, 400)
		world:drainStats(1)
		for _ = 1, 10 do
			simkit.steps(world, 20)
			local sold = world:drainStats(1).soldCount
			expect(simkit.sum(sold)).toBe(1)
			expect(simkit.total(sold, "bar")).toBe(1)
		end
	end)

	it("lets a generator take only fuel, from any side", function()
		local drills = { { item = "coal" }, { item = "ore" } }
		local world = column(drills, 1, { put("generator", 12, 10, S) })
		local generator = simkit.id(world, 12, 10)
		simkit.steps(world, 500)
		local status, _, _, leaving, item = world:view(1, generator)
		expect(leaving).toBe(0)
		expect(world:drainStats(1).soldCount).toEqual({})
		-- The ore is stuck at its side, with the coal behind it.
		expect(status).toBe("WrongItem")
		expect(item).toBe("ore")

		-- Its front takes fuel like any other side.
		world = simkit.world(simkit.content(), { put("generator", 12, 10, S), put("belt", 12, 12, N) })
		local belt = world.plots[1].byId[simkit.id(world, 12, 12)]
		Model.pushItem(world.plots[1], belt.lanes[1], 200, world.catalog.itemIndex.coal + 1024)
		simkit.steps(world, 10)
		expect(simkit.riding(world)).toBe(0)
		expect((world:view(1, simkit.id(world, 12, 10)))).toBe("Working")
	end)

	it("never refuses anything at the Core or a Cash Portal", function()
		local nodes = { { x = 11, z = 20, item = "geode" }, { x = 16, z = 4, item = "coal" } }
		local world = simkit.world(
			simkit.content(nodes),
			join(
				{ put("drill", 11, 20, S, { tier = 3 }), put("drill", 16, 4, S, { tier = 3 }), put("portal", 16, 8, S) },
				run(16, 6, S, 2, 1, 3)
			)
		)
		simkit.steps(world, 400)
		world:drainStats(1)
		simkit.steps(world, 400)
		local sold = world:drainStats(1).soldCount
		expect(simkit.total(sold, "geode")).toBe(80)
		expect(simkit.total(sold, "coal")).toBe(80)
	end)
end)

describe("status", function()
	it("names the input an idle machine waits for", function()
		local world = simkit.world(simkit.content(), {
			put("assembler", 4, 4, S),
			put("forge", 12, 4, S),
			put("cracker", 16, 4, S),
		})
		world:step()
		local function needs(x: number, z: number): string?
			local _, _, _, _, item = world:view(1, simkit.id(world, x, z))
			return item
		end
		-- With nothing, only one that takes a single thing can tell.
		expect(needs(4, 4)).toBe(nil)
		expect(needs(12, 4)).toBe("ore")
		expect(needs(16, 4)).toBe("geode")
		feed(world, 4, 4, "bar")
		feed(world, 4, 4, "bar")
		world:step()
		expect(needs(4, 4)).toBe("coal")
		feed(world, 4, 4, "coal")
		simkit.steps(world, 25)
		-- Done with what it had: it asks for what the recipe it ran last starts with.
		expect(needs(4, 4)).toBe("bar")
		feed(world, 4, 4, "coal")
		world:step()
		expect(needs(4, 4)).toBe("bar")
		expect((world:view(1, simkit.id(world, 4, 4)))).toBe("IdleNoInput")
	end)

	it("names the input of what it made last, out of several that take what it holds", function()
		for _, last in { "prism_ore", "glowglass" } do
			local world = simkit.world(Content, { put("assembler", 4, 4, S) })
			feed(world, 4, 4, "prism_lens")
			feed(world, 4, 4, last)
			simkit.steps(world, 400)
			feed(world, 4, 4, "prism_lens")
			world:step()
			local status, _, _, _, item = world:view(1, simkit.id(world, 4, 4))
			expect(status).toBe("IdleNoInput")
			expect(item).toBe(last)
		end
	end)

	it("names what it can't use while it works on something else", function()
		local nodes = { { x = 4, z = 4, item = "ore" }, { x = 12, z = 0, item = "geode" } }
		local layout = join(
			{ put("drill", 4, 4, E, { tier = 3 }), put("drill", 12, 0, S), put("forge", 12, 4, S) },
			run(6, 5, E, 6),
			run(12, 2, S, 2),
			run(13, 6, S, 16)
		)
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 400)
		local status, _, _, _, item = world:view(1, simkit.id(world, 12, 4))
		expect(status).toBe("Working")
		expect(item).toBe("geode")
	end)
end)

describe("variants", function()
	it("pass through a machine", function()
		local layout = join({ put("drill", 11, 6, S), put("forge", 12, 10, S) }, run(12, 8, S, 2), run(13, 12, S, 10))
		local world = simkit.world(simkit.content({ { x = 11, z = 6, item = "ore" } }), layout)
		simkit.steps(world, 500)
		world:drainStats(1)
		world:apply(1, { kind = "SetNextVariant", drillId = simkit.id(world, 11, 6), variant = "shiny" })
		simkit.steps(world, 500)
		local stats = world:drainStats(1)
		expect(stats.produced.ore.shiny).toBe(1)
		expect(stats.produced.bar.shiny).toBe(1)
		expect(stats.soldCount.bar.shiny).toBe(1)
		expect(stats.soldValue).toBe(stats.soldCount.bar.none * 8 + 80)
	end)

	it("take the highest input's", function()
		for _, case in { { 1, 1, 1 }, { 2, 1, 2 }, { 1, 3, 3 }, { 3, 2, 3 } } do
			local world = simkit.world(simkit.content(), { put("assembler", 10, 19, S) })
			feed(world, 10, 19, "bar", 1)
			feed(world, 10, 19, "bar", case[1])
			feed(world, 10, 19, "coal", case[2])
			simkit.steps(world, 25)
			local name = world:variantId(case[3])
			expect(world:drainStats(1).soldCount).toEqual({ alloy = { [name] = 1 } })
		end
	end)

	it("leave one that isn't used for the next craft", function()
		local world = simkit.world(simkit.content(), { put("forge", 12, 20, S) })
		feed(world, 12, 20, "ore", 1)
		feed(world, 12, 20, "ore", 3)
		simkit.steps(world, 25)
		expect(world:drainStats(1).soldCount).toEqual({ bar = { none = 1 } })
		simkit.steps(world, 20)
		expect(world:drainStats(1).soldCount).toEqual({ bar = { golden = 1 } })
	end)

	it("keep the rarer of two that were asked for", function()
		local layout = { put("drill", 11, 20, S) }
		local world = simkit.world(simkit.content({ { x = 11, z = 20, item = "ore" } }), layout)
		local id = simkit.id(world, 11, 20)
		world:apply(1, { kind = "SetNextVariant", drillId = id, variant = "golden" })
		world:apply(1, { kind = "SetNextVariant", drillId = id, variant = "shiny" })
		simkit.steps(world, 45)
		expect(world:drainStats(1).soldCount).toEqual({ ore = { golden = 1, none = 1 } })
	end)

	-- What a drill with a golden item due digs once it is moved, and with what variant.
	local function movedTo(nodes: { any }, x: number, rot: number, before: number?): Types.Counts
		local world = simkit.world(simkit.content(nodes), { put("drill", 4, 4, S) })
		local id = simkit.id(world, 4, 4)
		simkit.steps(world, before or 0)
		world:drainStats(1)
		world:apply(1, { kind = "SetNextVariant", drillId = id, variant = "golden" })
		world:apply(1, { kind = "Move", id = id, floor = 1, x = x, z = 4, rot = rot })
		local counts: Types.Counts = {}
		while next(counts) == nil do
			world:step()
			counts = world:drainStats(1).produced
		end
		return counts
	end

	it("can't be carried to another ore by moving the drill", function()
		local nodes =
			{ { x = 4, z = 4, item = "ore" }, { x = 8, z = 4, item = "geode" }, { x = 12, z = 4, item = "ore" } }
		expect(movedTo(nodes, 8, S)).toEqual({ geode = { none = 1 } })
		expect(movedTo(nodes, 12, S)).toEqual({ ore = { golden = 1 } })
		expect(movedTo(nodes, 4, E)).toEqual({ ore = { golden = 1 } })
	end)

	it("stay on the item they were for when a drill moves on a mixed vein", function()
		local cycle = { "geode", "ore", "ore" }
		local nodes: { any } = {
			{ x = 4, z = 4, item = "ore", cycle = cycle },
			{ x = 8, z = 4, item = "ore", cycle = table.clone(cycle) },
			{ x = 12, z = 4, item = "ore" },
		}
		-- One geode is dug first, so an ore is next.
		expect(movedTo(nodes, 4, E, 35)).toEqual({ ore = { golden = 1 } })
		expect(movedTo(nodes, 8, S, 35)).toEqual({ ore = { golden = 1 } })
		expect(movedTo(nodes, 12, S, 35)).toEqual({ ore = { none = 1 } })
	end)
end)

describe("rolled outputs", function()
	local layout = { put("drill", 11, 16, S, { tier = 3 }), put("cracker", 12, 18, S) }

	local function rolls(seed: number, ticks: number): string
		local content = simkit.content({ { x = 11, z = 16, item = "geode" } })
		local world = simkit.world(content, join(layout, run(13, 20, S, 2)), seed)
		simkit.steps(world, ticks)
		local gems = {}
		for _, event in world:drainStats(1).events do
			-- It can't keep up, so some geodes pass through it.
			if event.kind == "Sold" and event.item ~= "geode" then
				table.insert(gems, if event.item == "gem_a" then "a" else "b")
			end
		end
		return table.concat(gems)
	end

	it("are the same for the same plot", function()
		expect(rolls(7, 1000)).toBe(rolls(7, 1000))
		expect(rolls(7, 1000) == rolls(8, 1000)).toBe(false)
	end)

	-- What a cracker makes when it is placed after so many belts that were put down and taken up again.
	local function placedAfter(belts: number): string
		local world = simkit.world(simkit.content({ { x = 11, z = 16, item = "geode" } }), {
			put("drill", 11, 16, S, { tier = 3 }),
			put("belt", 13, 20, S),
			put("belt", 13, 21, S),
		}, 7)
		local function apply(command: any)
			world:apply(1, command)
		end
		for _ = 1, belts do
			local id = world.plots[1].nextId
			apply({ kind = "Place", typeId = "belt", floor = 1, x = 2, z = 2, rot = N })
			apply({ kind = "Remove", id = id })
			world:step()
			world:drainStats(1)
		end
		local cracker = { kind = "Place", typeId = "cracker", floor = 1, x = 12, z = 18, rot = S }
		apply(cracker)
		local gems = {}
		while #gems < 40 do
			world:step()
			for item, variants in world:drainStats(1).produced do
				if item ~= "geode" then
					for _ = 1, simkit.total({ [item] = variants }, item) do
						table.insert(gems, if item == "gem_a" then "a" else "b")
					end
				end
			end
		end
		return table.concat(gems)
	end

	it("can't be changed by using up building numbers first", function()
		local usual = placedAfter(0)
		expect(string.find(usual, "a") ~= nil and string.find(usual, "b") ~= nil).toBe(true)
		for _, belts in { 1, 2, 3 } do
			expect(placedAfter(belts)).toBe(usual)
		end
	end)

	it("are decided as a craft starts, when its geode is used up", function()
		local content = simkit.content({ { x = 11, z = 16, item = "geode" } })
		local world = simkit.world(content, join(layout, run(13, 20, S, 2)), 7)
		local cracker = station(world, 12, 18)
		while cracker.recipe == nil do
			world:step()
		end
		local plot = world.plots[1]
		expect(plot.rolls).toBe(1)
		local item = cracker.roll
		expect(content.items[item].kind).toBe("gem")
		-- Emptied halfway, it gives back neither the geode nor the roll.
		local geodes = simkit.held(world, "geode")
		world:apply(1, { kind = "Move", id = simkit.id(world, 12, 18), floor = 1, x = 12, z = 18, rot = N })
		world:step()
		expect(simkit.held(world, "geode").working).toBe(geodes.working - 1)
		expect(station(world, 12, 18).roll).toBe(0)
		expect(plot.rolls).toBe(1)
	end)

	it("come from the tick's luck too, when there is one", function()
		local function gems(luck: number?, seed: number): string
			local world = simkit.world(
				simkit.content({ { x = 11, z = 16, item = "geode" } }),
				join(layout, run(13, 20, S, 2)),
				seed
			)
			local list = {}
			for tick = 1, 1000 do
				world:step(if luck then luck * 65_537 + tick else nil)
				for item, variants in world:drainStats(1).produced do
					if item ~= "geode" then
						for _ = 1, simkit.total({ [item] = variants }, item) do
							table.insert(list, if item == "gem_a" then "a" else "b")
						end
					end
				end
			end
			return table.concat(list)
		end
		expect(gems(1, 7)).toBe(gems(1, 7))
		expect(gems(1, 7) == gems(2, 7)).toBe(false)
		-- Two plots don't get the same gems on the same ticks.
		expect(gems(1, 7) == gems(1, 8)).toBe(false)
		expect(gems(nil, 7) == gems(1, 7)).toBe(false)
	end)

	it("follow their weights", function()
		local gems = rolls(3, 20000)
		local _, common = string.gsub(gems, "a", "a")
		expect(#gems > 1900).toBe(true)
		expect(common / #gems).toBeCloseTo(0.7, 0.03)
	end)
end)

describe("power and boosts", function()
	-- Each generator adds 20%, or 40% at Mk 2, up to 50%.
	local nodes = { { x = 4, z = 4, item = "ore" }, { x = 8, z = 4, item = "ore" } }
	local layout = {
		put("drill", 4, 4, S),
		put("drill", 8, 4, S),
		put("forge", 12, 4, S),
		put("generator", 16, 4, N),
		put("generator", 16, 8, N),
		put("generator", 16, 12, N),
	}

	local function worked(world: Sim.World): number
		local drill = station(world, 4, 4)
		drill.work = 0
		drill.outN = 0
		world:step()
		return drill.work
	end

	it("speed things up by what each generator adds", function()
		local world = simkit.world(simkit.content(nodes), layout)
		expect(worked(world)).toBe(1000)
		expect({ world:power(1) }).toEqual({ 0, 500 })
		feed(world, 16, 4, "coal")
		for _ = 1, 15 do
			expect(worked(world)).toBe(1200)
		end
		expect({ world:power(1) }).toEqual({ 200, 500 })
		world = simkit.world(simkit.content(nodes), layout)
		feed(world, 16, 4, "coal")
		feed(world, 16, 8, "coal")
		expect(worked(world)).toBe(1400)
		-- No more than 50% in all.
		feed(world, 16, 12, "coal")
		expect(worked(world)).toBe(1500)
		expect({ world:power(1) }).toEqual({ 500, 500 })
	end)

	it("doesn't matter how much there is to run", function()
		local world =
			simkit.world(simkit.content(nodes), join(layout, { put("forge", 12, 8, S), put("forge", 12, 12, S) }))
		feed(world, 16, 4, "coal")
		expect(worked(world)).toBe(1200)
	end)

	it("go up with the generator's tier", function()
		local world = simkit.world(simkit.content(nodes), layout)
		feed(world, 16, 4, "coal")
		expect(worked(world)).toBe(1200)
		world:apply(1, { kind = "SetTier", id = simkit.id(world, 16, 4), tier = 2 })
		expect(worked(world)).toBe(1400)
		-- It burns no faster.
		for _ = 1, 48 do
			expect(worked(world)).toBe(1400)
		end
		expect(worked(world)).toBe(1000)
	end)

	it("last longer on better fuel", function()
		local world = simkit.world(simkit.content(nodes), layout)
		feed(world, 16, 4, "bolt")
		for tick = 1, 110 do
			expect(worked(world)).toBe(if tick <= 100 then 1200 else 1000)
		end
	end)

	it("last as long as the fuel", function()
		local world = simkit.world(simkit.content(nodes), layout)
		feed(world, 16, 4, "coal")
		local generator = simkit.id(world, 16, 4)
		local _, _, waiting = world:view(1, generator)
		expect(waiting).toBe(1)
		for tick = 1, 60 do
			expect(worked(world)).toBe(if tick <= 50 then 1200 else 1000)
		end
		local status = world:view(1, generator)
		expect(status).toBe("IdleNoInput")
	end)

	it("take fuel from a belt", function()
		local withBelt = join(layout, { put("drill", 20, 4, S) }, run(21, 6, S, 2), run(21, 8, W, 4))
		-- The belt ends at the second generator.
		local content = simkit.content(join(nodes :: any, { { x = 20, z = 4, item = "coal" } :: any }) :: any)
		local world = simkit.world(content, withBelt :: any)
		simkit.steps(world, 400)
		local status = world:view(1, simkit.id(world, 16, 8))
		expect(status).toBe("Working")
		expect(station(world, 16, 8).inN).toBe(2)
	end)

	it("scale with the plot's speed", function()
		local world = simkit.world(simkit.content(nodes), layout)
		world:apply(1, { kind = "SetSpeed", permille = 2000 })
		expect(worked(world)).toBe(2000)
		feed(world, 16, 4, "coal")
		expect(worked(world)).toBe(2400)
	end)

	it("only reach the buildings named, until the tick named", function()
		local world = simkit.world(simkit.content(nodes), layout)
		local from = world:tick(1)
		world:apply(1, {
			kind = "Boost",
			buildingIds = { simkit.id(world, 4, 4), simkit.id(world, 12, 4), 9999 },
			permille = 3000,
			untilTick = from + 5,
		})
		local other = station(world, 8, 4)
		for _ = 1, 5 do
			local before = other.work
			expect(worked(world)).toBe(3000)
			expect(other.work - before).toBe(1000)
		end
		expect(worked(world)).toBe(1000)
	end)

	it("multiply together, up to eight times", function()
		local world = simkit.world(simkit.content(nodes), layout)
		local id = simkit.id(world, 4, 4)
		local from = world:tick(1)
		local function boost(permille: number, ticks: number)
			world:apply(1, { kind = "Boost", buildingIds = { id }, permille = permille, untilTick = from + ticks })
		end
		boost(3000, 30)
		boost(1500, 10)
		expect(worked(world)).toBe(4500)
		feed(world, 16, 4, "coal")
		expect(worked(world)).toBe(5400)
		world:apply(1, { kind = "SetSpeed", permille = 2000 })
		expect(worked(world)).toBe(8000)
		boost(1_000_000, 15)
		boost(1_000_000, 15)
		expect(worked(world)).toBe(8000)
		world:apply(1, { kind = "SetSpeed", permille = 1000 })
		simkit.steps(world, 11)
		-- Only the first is left.
		expect(worked(world)).toBe(3600)
		simkit.steps(world, 20)
		expect(worked(world)).toBe(1200)
	end)

	it("stay with a building that moves, and through a snapshot", function()
		local world = simkit.world(simkit.content(nodes), layout)
		local id = simkit.id(world, 4, 4)
		for _, permille in { 2000, 1500 } do
			world:apply(1, { kind = "Boost", buildingIds = { id }, permille = permille, untilTick = 1000 })
		end
		world:apply(1, { kind = "Move", id = id, floor = 1, x = 4, z = 4, rot = E })
		world:step()
		expect(worked(world)).toBe(3000)
		local other = Sim.new(simkit.content(nodes))
		other:addPlot(1, 1)
		other:restore(1, world:snapshot(1))
		expect(other:hash(1)).toBe(world:hash(1))
		expect(worked(other)).toBe(3000)
	end)

	it("carry on from where they were after an upgrade", function()
		local world = simkit.world(simkit.content(nodes), layout)
		local id = simkit.id(world, 4, 4)
		local drill = station(world, 4, 4)
		simkit.steps(world, 6)
		local before = drill.work
		world:apply(1, { kind = "SetTier", id = id, tier = 2 })
		world:step()
		expect(drill.work).toBe(before + 1000)
		expect(drill.goal).toBe(10_000)
	end)

	it("halve a rich node's time, rounding up", function()
		for tier, ticks in { 10, 5, 3 } do
			local rich = { { x = 11, z = 20, item = "ore", rich = true } }
			local world = simkit.world(simkit.content(rich), { put("drill", 11, 20, S, { tier = tier }) })
			simkit.steps(world, ticks * 20 - 1)
			expect(simkit.total(world:drainStats(1).soldCount, "ore")).toBe(20)
		end
	end)

	it("carry work over exactly", function()
		-- 20,000 work at 1,500 a tick is 13 1/3 ticks an item.
		local drill = { put("drill", 11, 20, S), put("forge", 4, 4, S) }
		local world = simkit.world(simkit.content({ { x = 11, z = 20, item = "ore" } }), drill)
		world:apply(1, { kind = "SetSpeed", permille = 1500 })
		simkit.steps(world, 400)
		world:drainStats(1)
		simkit.steps(world, 400)
		expect(simkit.total(world:drainStats(1).soldCount, "ore")).toBe(30)
	end)
end)

describe("boosted recipes", function()
	-- At rest the assembler makes an alloy from 2 bars and 1 coal. Unlocked, it makes 3 from 1 bar and 1 bolt.
	local ALONE = { put("assembler", 10, 4, S) }

	local function unlock(world: Sim.World, recipe: string)
		world:apply(1, { kind = "UnlockRecipe", recipeId = recipe })
		world:step()
	end

	local function made(world: Sim.World, item: string): number
		return simkit.total(world:drainStats(1).produced, item)
	end

	it("aren't used until they are unlocked", function()
		local world = simkit.world(simkit.content(), ALONE)
		feed(world, 10, 4, "bar")
		feed(world, 10, 4, "bolt")
		simkit.steps(world, 60)
		expect(made(world, "alloy")).toBe(0)
		expect(world:hasRecipe(1, "alloys")).toBe(false)
		expect(world:hasRecipe(1, "alloy")).toBe(true)
		unlock(world, "alloys")
		expect(world:hasRecipe(1, "alloys")).toBe(true)
		expect(world:hasRecipe(1, "bars")).toBe(false)
		simkit.steps(world, 20)
		expect(made(world, "alloy")).toBe(3)
	end)

	it("take nothing in until they are unlocked", function()
		local content = simkit.content({ { x = 4, z = 4, item = "bolt" } })
		local layout = join({ put("drill", 4, 4, E), put("assembler", 10, 4, E) }, run(6, 4, E, 4), run(13, 5, E, 9))
		local world = simkit.world(content, layout)
		simkit.steps(world, 300)
		expect(station(world, 10, 4).inN).toBe(0)
		unlock(world, "alloys")
		simkit.steps(world, 300)
		expect(station(world, 10, 4).inN).toBe(3)
	end)

	it("go first when there is everything for them", function()
		local world = simkit.world(simkit.content(), ALONE)
		unlock(world, "alloys")
		for _, item in { "coal", "bar", "bar", "bolt" } do
			feed(world, 10, 4, item)
		end
		simkit.steps(world, 21)
		expect(made(world, "alloy")).toBe(3)
		expect(simkit.held(world, "bar").waiting).toBe(1)
		expect(simkit.held(world, "coal").waiting).toBe(1)
	end)

	it("leave the plain one to carry on without them", function()
		local world = simkit.world(simkit.content(), ALONE)
		unlock(world, "alloys")
		for _, item in { "coal", "bar", "bar" } do
			feed(world, 10, 4, item)
		end
		simkit.steps(world, 21)
		expect(made(world, "alloy")).toBe(1)
	end)

	it("hold everything they make until it can leave", function()
		local world = simkit.world(simkit.content(), ALONE)
		unlock(world, "alloys")
		for _ = 1, 2 do
			feed(world, 10, 4, "bar")
			feed(world, 10, 4, "bolt")
		end
		simkit.steps(world, 100)
		-- There is no room for three more.
		expect(made(world, "alloy")).toBe(3)
		expect(simkit.broken(world)).toBe(nil)
		for z = 7, 21 do
			world:apply(1, { kind = "Place", typeId = "belt", floor = 1, x = 11, z = z, rot = S })
		end
		local sold = 0
		for _ = 1, 200 do
			world:step()
			sold += simkit.total(world:drainStats(1).soldCount, "alloy")
			expect(simkit.broken(world)).toBe(nil)
		end
		expect(sold).toBe(6)
	end)

	it("give everything they make the rarest variant", function()
		local world = simkit.world(simkit.content(), { put("assembler", 10, 19, S) })
		unlock(world, "alloys")
		feed(world, 10, 19, "bar")
		feed(world, 10, 19, "bolt", 2)
		simkit.steps(world, 60)
		expect(world:drainStats(1).soldCount.alloy).toEqual({ shiny = 3 })
	end)

	it("are unlocked once, and only if they can be", function()
		local world = simkit.world(simkit.content(), ALONE)
		unlock(world, "alloys")
		world:drainStats(1)
		for _, case in { { "alloys", "RecipeUnlocked" }, { "alloy", "RecipeUnlocked" }, { "no_such", "UnknownRecipe" } } do
			unlock(world, case[1])
			expect((world:drainStats(1).events[1] :: any).reason).toBe(case[2])
		end
	end)

	it("reach machines placed before and after, and go through a snapshot", function()
		local content = simkit.content()
		local world = simkit.world(content, ALONE)
		local locked = world:hash(1)
		unlock(world, "alloys")
		world:apply(1, { kind = "Place", typeId = "assembler", floor = 2, x = 10, z = 4, rot = S })
		world:step()
		expect(world:hash(1) == locked).toBe(false)
		local copy = Sim.new(content)
		copy:restore(1, world:snapshot(1))
		for _, each in { world, copy } do
			expect(each:hasRecipe(1, "alloys")).toBe(true)
			for _, building in each.plots[1].byId do
				local item = each.catalog.itemIndex
				Model.addInput(building.station :: any, item.bar + 1024)
				Model.addInput(building.station :: any, item.bolt + 1024)
			end
			simkit.steps(each, 30)
			expect(made(each, "alloy")).toBe(6)
		end
		expect(copy:hash(1)).toBe(world:hash(1))
	end)
end)

describe("a mixed vein", function()
	local CYCLE = { "ore", "ore", "ore", "bolt" }
	local content = simkit.content({ { x = 11, z = 20, item = "ore", cycle = CYCLE } })

	-- What a drill against the Core sells, in order.
	local function sold(world: Sim.World, ticks: number): { string }
		simkit.steps(world, ticks)
		local items = {}
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				table.insert(items, event.item)
			end
		end
		return items
	end

	it("gives its items in turn", function()
		local world = simkit.world(content, { put("drill", 11, 20, S, { tier = 2 }) })
		expect(sold(world, 100)).toEqual({ "ore", "ore", "ore", "bolt", "ore", "ore", "ore", "bolt", "ore", "ore" })
	end)

	it("keeps its turn through an upgrade and a snapshot", function()
		local world = simkit.world(content, { put("drill", 11, 20, S) })
		expect(sold(world, 45)).toEqual({ "ore", "ore" })
		world:apply(1, { kind = "SetTier", id = simkit.id(world, 11, 20), tier = 3 })
		expect(sold(world, 1)).toEqual({ "ore" })
		local copy = Sim.new(content)
		copy:restore(1, world:snapshot(1))
		expect(sold(copy, 10)).toEqual(sold(world, 10))
		expect(copy:hash(1)).toBe(world:hash(1))
		expect(sold(world, 10)).toEqual({ "ore", "ore" })
	end)

	it("can be sorted", function()
		local nodes = { { x = 4, z = 4, item = "ore", cycle = CYCLE } }
		local world = simkit.world(
			simkit.content(nodes),
			join(
				{ put("drill", 4, 4, E, { tier = 3 }), put("sorter", 8, 4, E, { filter = "bolt" }) },
				run(6, 4, E, 2),
				run(9, 4, E, 4),
				run(8, 5, S, 4)
			)
		)
		simkit.steps(world, 100)
		local ahead, aside = {}, {}
		world:forEachItem(1, nil, function(lane, _, index)
			if lane.x > 8 then
				ahead[world:itemId(index)] = true
			elseif lane.z > 4 then
				aside[world:itemId(index)] = true
			end
		end)
		expect(ahead).toEqual({ bolt = true })
		expect(aside).toEqual({ ore = true })
	end)
end)

-- G291: Sun Bars from layer 1 go into Solar Crowns on layer 3, twice as many as Prism Ore makes.
describe("Double Solar Crowns", function()
	-- A Crafter on floor 3 at 12, 9, facing south to the Core, with nothing fed to it.
	local function crafter(): Sim.World
		local content = table.clone(Content) :: any
		content.floors = {
			{ nodes = {}, blocked = {} },
			{ nodes = {}, blocked = {} },
			{ nodes = {}, blocked = {} },
		}
		return simkit.world(content, join({ put("assembler", 12, 9, S, { floor = 3 }) }, run(13, 12, S, 10, 3)))
	end

	local function made(world: Sim.World): number
		return simkit.total(world:drainStats(1).produced, "sun_prism")
	end

	local function hold(world: Sim.World, item: string): number
		local machine = world.plots[1].byId[simkit.id(world, 12, 9, 3)].station :: Model.Station
		return machine.inCount[world.catalog.itemIndex[item]] or 0
	end

	local function give(world: Sim.World, item: string)
		local machine = world.plots[1].byId[simkit.id(world, 12, 9, 3)].station :: Model.Station
		Model.addInput(machine, world.catalog.itemIndex[item] + 1024)
	end

	it("is locked until a quest unlocks it, and the Crafter has no room for Sun Bars until then", function()
		local world = crafter()
		local machine = world.plots[1].byId[simkit.id(world, 12, 9, 3)].station :: Model.Station
		expect(machine.caps[world.catalog.itemIndex.sunstone_bar]).toBe(nil)
		give(world, "prism_lens")
		give(world, "sunstone_bar")
		simkit.steps(world, 40)
		expect(made(world)).toBe(0)

		world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_sun_prism" })
		world:step()
		expect(machine.caps[world.catalog.itemIndex.sunstone_bar]).toBe(3)
		simkit.steps(world, 40)
		expect(made(world)).toBe(2)
	end)

	it("makes two from a Sun Bar before one from Prism Ore", function()
		local world = crafter()
		world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_sun_prism" })
		world:step()
		-- Prism Ore waited longest, but the boosted recipe goes first.
		give(world, "prism_ore")
		give(world, "prism_lens")
		give(world, "sunstone_bar")
		simkit.steps(world, 40)
		expect(made(world)).toBe(2)
		expect(hold(world, "prism_ore")).toBe(1)
		expect(hold(world, "sunstone_bar")).toBe(0)
	end)

	it("makes one from Prism Ore when there is no Sun Bar", function()
		local world = crafter()
		world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_sun_prism" })
		world:step()
		give(world, "prism_ore")
		give(world, "prism_lens")
		simkit.steps(world, 40)
		expect(made(world)).toBe(1)
		expect(hold(world, "prism_ore")).toBe(0)
	end)

	-- Sun Bars come down two floors, through an Item Lift from floor 1 to 2 and a second from 2 to 3, into the
	-- Crafter's back. Prism Crystals come in on its left and Prism Ore on its right.
	it(
		"takes Sun Bars from two floors up, and Prism Crystals and Prism Ore from sides of their own, without jamming",
		function()
			local content = table.clone(Content) :: any
			content.floors = {
				{ nodes = { { x = 11, z = 2, item = "sunstone_bar" } }, blocked = {} },
				{ nodes = {}, blocked = {} },
				{
					nodes = { { x = 8, z = 9, item = "prism_lens" }, { x = 17, z = 9, item = "prism_ore" } },
					blocked = {},
				},
			}
			local layout = join({
				put("drill", 11, 2, S),
				put("lift", 12, 5, S, { config = 0 }),
				put("lift", 12, 6, S, { floor = 2, config = 0 }),
				put("drill", 8, 9, E, { floor = 3 }),
				put("drill", 17, 9, W, { floor = 3 }),
				put("assembler", 12, 9, S, { floor = 3 }),
			}, run(12, 4, S, 1), run(12, 7, S, 2, 3), run(10, 9, E, 2, 3), run(16, 9, W, 2, 3), run(13, 12, S, 10, 3))
			local world = simkit.world(content, layout)
			world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_sun_prism" })
			simkit.steps(world, 1200)
			world:drainStats(1)
			simkit.steps(world, 600)
			local stats = world:drainStats(1)
			-- One Drill's Prism Crystals, 30 a minute, each with a Sun Bar: 60 Solar Crowns a minute.
			expect(simkit.total(stats.soldCount, "sun_prism")).toBe(60)
			expect(simkit.total(stats.soldCount, "sunstone_bar")).toBe(0)
			expect(simkit.refusing(world)).toEqual({})
			expect(simkit.broken(world)).toBe(nil)
		end
	)
end)

-- Sun Bars from layer 1 go into Starsteel on layer 6, two for each Stardust, where a Forge makes one.
describe("Double Starsteel", function()
	-- Six floors with no nodes, and a Crafter on floor 6 at 12, 9, facing south to the Core, with nothing fed to it.
	local function floors(): { any }
		local list = {}
		for _ = 1, 6 do
			table.insert(list, { nodes = {}, blocked = {} })
		end
		return list
	end

	local function crafter(): Sim.World
		local content = table.clone(Content) :: any
		content.floors = floors()
		return simkit.world(content, join({ put("assembler", 12, 9, S, { floor = 6 }) }, run(13, 12, S, 10, 6)))
	end

	local function machine(world: Sim.World): Model.Station
		return world.plots[1].byId[simkit.id(world, 12, 9, 6)].station :: Model.Station
	end

	local function made(world: Sim.World): number
		return simkit.total(world:drainStats(1).produced, "starsteel")
	end

	local function give(world: Sim.World, item: string)
		Model.addInput(machine(world), world.catalog.itemIndex[item] + 1024)
	end

	it("is locked until a quest unlocks it, and a Crafter has no room for Stardust or Sun Bars until then", function()
		local world = crafter()
		local catalog = world.catalog
		expect(machine(world).caps[catalog.itemIndex.stardust]).toBe(nil)
		expect(machine(world).caps[catalog.itemIndex.sunstone_bar]).toBe(nil)
		give(world, "stardust")
		give(world, "sunstone_bar")
		simkit.steps(world, 40)
		expect(made(world)).toBe(0)

		world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_starsteel" })
		world:step()
		expect(machine(world).caps[catalog.itemIndex.stardust]).toBe(3)
		simkit.steps(world, 40)
		expect(made(world)).toBe(2)
	end)

	-- No other Crafter recipe starts from Stardust, so one given nothing else holds it until a Sun Bar comes.
	it("waits with Stardust alone", function()
		local world = crafter()
		world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_starsteel" })
		world:step()
		give(world, "stardust")
		simkit.steps(world, 100)
		expect(made(world)).toBe(0)
		expect(machine(world).inCount[world.catalog.itemIndex.stardust]).toBe(1)
		give(world, "sunstone_bar")
		simkit.steps(world, 40)
		expect(made(world)).toBe(2)
		expect(simkit.broken(world)).toBe(nil)
	end)

	-- Sun Bars go down from floor 1 in a Cargo Tube, which comes out on floor 6 into the Crafter's back, and Stardust
	-- comes in on its left.
	it("takes Sun Bars down a Cargo Tube from floor 1, and Stardust from beside it, without jamming", function()
		local content = table.clone(Content) :: any
		content.floors = floors()
		content.floors[1] = { nodes = { { x = 11, z = 2, item = "sunstone_bar" } }, blocked = {} }
		content.floors[6] = { nodes = { { x = 8, z = 9, item = "stardust" } }, blocked = {} }
		local layout = join({
			put("drill", 11, 2, S),
			put("tube_in", 12, 5, S),
			put("tube_out", 12, 7, S, { floor = 6 }),
			put("drill", 8, 9, E, { floor = 6 }),
			put("assembler", 12, 9, S, { floor = 6 }),
		}, run(12, 4, S, 1), run(12, 8, S, 1, 6), run(10, 9, E, 2, 6), run(13, 12, S, 10, 6))
		local world = simkit.world(content, layout)
		world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_starsteel" })
		simkit.steps(world, 1200)
		world:drainStats(1)
		simkit.steps(world, 600)
		local stats = world:drainStats(1)
		-- One Drill's Stardust, 30 a minute, each with a Sun Bar: 60 Starsteel a minute.
		expect(simkit.total(stats.soldCount, "starsteel")).toBe(60)
		expect(simkit.total(stats.soldCount, "sunstone_bar")).toBe(0)
		expect(simkit.total(stats.soldCount, "stardust")).toBe(0)
		expect(simkit.refusing(world)).toEqual({})
		expect(simkit.broken(world)).toBe(nil)
	end)
end)
