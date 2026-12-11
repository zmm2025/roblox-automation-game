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

	it("keep to the one that ran last while it can run", function()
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
		expect(order).toEqual({ "bar", "bar", "gem_a" })
	end)
end)

describe("inputs", function()
	it("are refused by a machine that doesn't pass things through", function()
		local layout = join({ put("drill", 11, 6, S), put("forge", 12, 10, S) }, run(12, 8, S, 2), run(13, 12, S, 10))
		local content = simkit.content({ { x = 11, z = 6, item = "coal" } })
		content.buildings = table.clone(content.buildings)
		for index, def in content.buildings do
			if def.id == "forge" then
				content.buildings[index] = table.clone(def)
				content.buildings[index].passThrough = false
			end
		end
		local world = simkit.world(content, layout)
		simkit.steps(world, 300)
		local status, progress, waiting, leaving = world:view(1, simkit.id(world, 12, 10))
		expect(status).toBe("WrongItem")
		expect(progress).toBe(0)
		expect(waiting).toBe(0)
		expect(leaving).toBe(0)
		expect(simkit.riding(world, "coal")).toBe(4)
	end)

	it("are held up to twice what a recipe needs", function()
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
		expect(world:inputCount(1, assembler, "bar")).toBe(4)
		expect(world:inputCount(1, assembler, "coal")).toBe(2)
		local status, _, waiting, leaving = world:view(1, assembler)
		expect(status).toBe("BlockedOutput")
		expect(waiting).toBe(6)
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
		expect(waiting).toBe(2)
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

describe("passing through", function()
	-- Drills along a belt that runs south to z = 9, and what is below it.
	local COLUMN = 12
	local function column(drills: { { item: string, tier: number? } }, tier: number, below: { any })
		local nodes, layout = {}, run(COLUMN, 2, S, 8, 1, tier)
		for index, drill in drills do
			local left = index % 2 == 1
			local x = if left then COLUMN - 2 else COLUMN + 1
			local z = 2 + (index - 1) // 2 * 2
			table.insert(nodes, { x = x, z = z, item = drill.item })
			table.insert(layout, put("drill", x, z, if left then E else W, { tier = drill.tier }))
		end
		return simkit.world(simkit.content(nodes), join(layout, below))
	end

	it("keeps a belt of mixed items moving", function()
		-- The assembler uses 2 bars and 1 coal every 20 ticks.
		local below = join({ put("assembler", 11, 10, S) }, run(12, 13, S, 9, 1, 2))
		for _, case in
			{
				-- Every 20 ticks: 5 bars and 1 coal, or the other way around.
				{ many = "bar", few = "coal", alloy = 5, spare = 15 },
				{ many = "coal", few = "bar", alloy = 2.5, spare = 22.5 },
			}
		do
			local many, few = case.many, case.few
			local world = column(
				{ { item = many, tier = 2 }, { item = many, tier = 2 }, { item = many }, { item = few } },
				2,
				below
			)
			simkit.steps(world, 400)
			world:drainStats(1)
			for _ = 1, 15 do
				simkit.steps(world, 200)
				local sold = world:drainStats(1).soldCount
				expect(simkit.total(sold, "alloy")).toBe(case.alloy * 2)
				expect(simkit.total(sold, many)).toBe(case.spare * 2)
				expect(simkit.total(sold, few)).toBe(0)
			end
		end
	end)

	it("makes more the more machines there are along a belt", function()
		-- Four drills make 4 ore every 20 ticks, and each forge turns one of them into a bar.
		for forges = 0, 4 do
			local below = {}
			for i = 0, 3 do
				local z = 10 + i * 3
				below = join(
					below,
					if i < forges then { put("forge", 12, z, S) } else run(12, z, S, 2),
					run(12, z + 2, S, 1)
				)
			end
			local world = column({ { item = "ore" }, { item = "ore" }, { item = "ore" }, { item = "ore" } }, 1, below)
			simkit.steps(world, 600)
			world:drainStats(1)
			local passedOre, passedBars = 0, 0
			for _ = 1, 100 do
				simkit.steps(world, 20)
				local stats = world:drainStats(1)
				expect(simkit.total(stats.soldCount, "bar")).toBe(forges)
				expect(simkit.total(stats.soldCount, "ore")).toBe(4 - forges)
				expect(stats.soldValue).toBe(forges * 8 + (4 - forges) * 2)
				expect(simkit.sum(stats.produced)).toBe(4 + forges)
				passedOre += simkit.total(stats.passed, "ore")
				passedBars += simkit.total(stats.passed, "bar")
			end
			-- The first forge passes 3 of the ore, the second 2, and so on. Each also passes the bars made before it.
			expect(passedOre).toBe(100 * ({ 0, 3, 5, 6, 6 })[forges + 1])
			expect(passedBars).toBe(100 * forges * (forges - 1) / 2)
		end
	end)

	it("leaves an item as it was", function()
		local world = column({ { item = "geode" } }, 1, join({ put("forge", 12, 10, S) }, run(13, 12, S, 10)))
		simkit.steps(world, 300)
		world:drainStats(1)
		local forge = simkit.id(world, 12, 10)
		local before = world:passedCount(1, forge)
		world:apply(1, { kind = "SetNextVariant", drillId = simkit.id(world, 10, 2), variant = "golden" })
		local uids: { [number]: boolean } = {}
		local seenAbove, seenBelow = false, false
		for _ = 1, 400 do
			world:step()
			world:forEachItem(1, 1, function(lane, _, item, variant, uid)
				expect(world:itemId(item)).toBe("geode")
				if world:variantId(variant) == "golden" then
					uids[uid] = true
					seenAbove = seenAbove or lane.z < 10
					seenBelow = seenBelow or lane.z > 11
				end
			end)
			local status = world:view(1, forge)
			expect(status).toBe("IdleNoInput")
		end
		expect(seenAbove and seenBelow).toBe(true)
		local count = 0
		for _ in uids do
			count += 1
		end
		expect(count).toBe(1)
		local stats = world:drainStats(1)
		expect(stats.soldCount).toEqual({ geode = { none = 19, golden = 1 } })
		expect(stats.passed).toEqual({ geode = { none = 19, golden = 1 } })
		expect(stats.produced).toEqual({ geode = { none = 19, golden = 1 } })
		expect(world:passedCount(1, forge) - before).toBe(20)
	end)

	it("stops when nothing can leave, and carries on once it can", function()
		local drills = { { item = "ore" }, { item = "ore" }, { item = "geode" }, { item = "ore" } }
		local world = column(drills, 1, join({ put("forge", 12, 10, S) }, run(12, 12, S, 5)))
		local made: Types.Counts = {}
		local function check()
			local stats = world:drainStats(1)
			for item, variants in stats.produced do
				made[item] = { none = simkit.total(made, item) + variants.none }
			end
			return stats
		end
		simkit.steps(world, 1500)
		check()
		local forge = simkit.id(world, 12, 10)
		local status, _, waiting, leaving = world:view(1, forge)
		expect(status).toBe("BlockedOutput")
		expect(waiting).toBe(2)
		expect(leaving).toBe(2)
		expect(simkit.riding(world)).toBe(2 * (8 + 5))
		local hash = world:hash(1)
		for _ = 1, 200 do
			world:step()
			expect(simkit.broken(world)).toBe(nil)
		end
		local stats = check()
		expect(stats.passed).toEqual({})
		expect(stats.produced).toEqual({})
		expect(simkit.riding(world)).toBe(2 * (8 + 5))
		-- Only the tick has changed.
		world.plots[1].tick -= 200
		expect(world:hash(1)).toBe(hash)
		world.plots[1].tick += 200

		world:apply(1, { kind = "LoadLayout", buildings = run(12, 17, S, 5) })
		simkit.steps(world, 400)
		stats = check()
		local sold = stats.soldCount
		for _, item in { "ore", "geode", "bar" } do
			local held = simkit.held(world, item)
			local left = simkit.riding(world, item) + held.waiting + held.working + held.leaving
			local used = if item == "ore" then simkit.total(made, "bar") else 0
			expect(simkit.total(made, item) - simkit.total(sold, item) - left - used).toBe(0)
		end
		for _ = 1, 10 do
			simkit.steps(world, 20)
			sold = world:drainStats(1).soldCount
			expect(simkit.sum(sold)).toBe(4)
			expect(simkit.total(sold, "bar")).toBe(1)
		end
	end)

	it("doesn't hold up what the machine makes", function()
		-- More ore than the belt below can take.
		local drills = { { item = "ore", tier = 3 }, { item = "ore", tier = 3 } }
		local world = column(drills, 3, join({ put("forge", 12, 10, S) }, run(12, 12, S, 10)))
		simkit.steps(world, 500)
		world:drainStats(1)
		simkit.steps(world, 1000)
		local sold = world:drainStats(1).soldCount
		expect(simkit.total(sold, "bar")).toBe(50)
		expect(simkit.total(sold, "ore")).toBe(150)
	end)

	it("goes one machine at a time around a loop", function()
		-- Four forges, each in front of another.
		local ring = {
			put("drill", 6, 8, E),
			put("forge", 8, 8, E),
			put("forge", 10, 8, S),
			put("forge", 10, 10, W),
			put("forge", 8, 10, N),
		}
		local world = simkit.world(simkit.content({ { x = 6, z = 8, item = "geode" } }), ring)
		local made, passed = 0, 0
		for _ = 1, 400 do
			world:step()
			expect(simkit.broken(world)).toBe(nil)
			local stats = world:drainStats(1)
			made += simkit.sum(stats.produced)
			passed += simkit.sum(stats.passed)
			-- Each forge and the drill can only hand on one.
			expect(simkit.sum(stats.passed) <= 5).toBe(true)
			expect(simkit.held(world, "geode").leaving).toBe(made)
		end
		expect(made > 4).toBe(true)
		expect(passed > 400).toBe(true)
	end)

	it("works for a generator", function()
		local drills = { { item = "coal" }, { item = "ore" } }
		local world = column(drills, 1, join({ put("generator", 12, 10, S) }, run(13, 12, S, 10)))
		simkit.steps(world, 500)
		world:drainStats(1)
		for _ = 1, 10 do
			simkit.steps(world, 100)
			local stats = world:drainStats(1)
			-- With power, each drill makes 6. Two of the coal are burned.
			expect(simkit.total(stats.passed, "ore") >= 5).toBe(true)
			expect(simkit.total(stats.passed, "coal") >= 3).toBe(true)
			local status = world:view(1, simkit.id(world, 12, 10))
			expect(status).toBe("Working")
		end

		-- It takes nothing in through its front.
		world = simkit.world(simkit.content(), { put("generator", 12, 10, S), put("belt", 12, 12, N) })
		local belt = world.plots[1].byId[simkit.id(world, 12, 12)]
		Model.pushItem(world.plots[1], belt.lanes[1], 200, world.catalog.itemIndex.coal + 1024)
		simkit.steps(world, 10)
		expect(simkit.riding(world)).toBe(1)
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
		expect(station(world, 10, 4).inN).toBe(2)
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

describe("leftovers", function()
	-- A belt of bars and coal past an assembler that could also use ore and bolts.
	local content = simkit.content({ { x = 4, z = 4, item = "bar" }, { x = 4, z = 7, item = "coal" } })
	local layout = join(
		{ put("drill", 4, 4, E, { tier = 2 }), put("drill", 4, 7, E), put("assembler", 12, 4, E) },
		run(6, 5, E, 6),
		run(6, 7, N, 2),
		run(15, 5, E, 8),
		run(23, 5, S, 1)
	)

	local function start(): Sim.World
		local world = simkit.world(content, layout)
		world:apply(1, { kind = "UnlockRecipe", recipeId = "bars" })
		world:step()
		return world
	end

	it("are sent on when all they do is keep other things out", function()
		local world = start()
		-- Nothing brings the bolt that goes with it.
		feed(world, 12, 4, "ore")
		simkit.steps(world, 40)
		expect(station(world, 12, 4).inCount[world.catalog.itemIndex.ore]).toBe(1)
		simkit.steps(world, 100)
		expect(station(world, 12, 4).inCount[world.catalog.itemIndex.ore]).toBe(nil)
		local stats = world:drainStats(1)
		expect(simkit.total(stats.passed, "ore")).toBe(1)
		simkit.steps(world, 300)
		expect(simkit.total(world:drainStats(1).produced, "alloy") > 5).toBe(true)
	end)

	it("are kept for five seconds first", function()
		local world = start()
		feed(world, 12, 4, "ore")
		local machine = station(world, 12, 4)
		repeat
			world:step()
		until machine.stale > 0
		simkit.steps(world, 48)
		expect(machine.inN).toBe(1)
		-- It may have to wait for room among what is passing through.
		simkit.steps(world, 10)
		expect(machine.inCount[world.catalog.itemIndex.ore]).toBe(nil)
	end)

	it("are kept when nothing else is waiting on them", function()
		local alone = simkit.world(simkit.content(), { put("assembler", 12, 4, E) })
		feed(alone, 12, 4, "bar")
		simkit.steps(alone, 500)
		expect(station(alone, 12, 4).inN).toBe(1)

		-- Bars go past, but it only wants coal to go with the four it has.
		local bars = simkit.world(
			simkit.content({ { x = 4, z = 4, item = "bar" } }),
			join({ put("drill", 4, 4, E), put("assembler", 12, 4, E) }, run(6, 5, E, 6), run(15, 5, E, 8))
		)
		simkit.steps(bars, 500)
		expect(station(bars, 12, 4).inN).toBe(4)
	end)

	it("carry on being counted through a snapshot", function()
		local world = start()
		feed(world, 12, 4, "ore")
		repeat
			world:step()
		until station(world, 12, 4).stale > 10
		local copy = Sim.new(content)
		copy:restore(1, world:snapshot(1))
		for _ = 1, 200 do
			world:step()
			copy:step()
			expect(copy:hash(1)).toBe(world:hash(1))
		end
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
