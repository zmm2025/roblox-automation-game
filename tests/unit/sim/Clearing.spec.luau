--!strict
-- Clearing belts, and pausing drills, machines and generators.

local Content = require("../../../src/shared/content/Content")
local Model = require("../../../src/shared/sim/Model")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local E, S, W = simkit.E, simkit.S, simkit.W
local put, run, join = simkit.put, simkit.run, simkit.join

local function outcome(world: Sim.World, command: Types.Command): string
	world:apply(1, command)
	world:step()
	for _, event in world:drainStats(1).events do
		if event.kind == "Rejected" then
			return event.reason
		end
	end
	return "Ok"
end

-- How many items ride the lanes of the building on each cell.
local function on(world: Sim.World, cells: { { number } }, floor: number?): number
	local count = 0
	for _, cell in cells do
		local building = world.plots[1].byId[simkit.id(world, cell[1], cell[2], floor)]
		for _, lane in building.lanes do
			count += lane.n
		end
	end
	return count
end

-- A drill feeding a belt that runs east, bends south into a lift, crosses another belt on a bridge, and meets a
-- splitter. Nothing sells, so everything stays where it stops.
local function jammed(): Sim.World
	local content = simkit.content({ { x = 2, z = 2, item = "ore" } })
	local layout = join(
		{ put("drill", 2, 2, E, { tier = 3 }) },
		run(4, 2, E, 3),
		run(7, 2, S, 2),
		{ put("bridge", 7, 4, S) },
		run(7, 5, S, 2),
		{ put("splitter", 7, 7, S) },
		run(7, 8, S, 2),
		-- The belt the bridge crosses: east to west, with its own items.
		run(9, 4, W, 2),
		run(6, 4, W, 3)
	)
	local world = simkit.world(content, layout)
	simkit.steps(world, 800)
	return world
end

local MAIN = { { 4, 2 }, { 5, 2 }, { 6, 2 }, { 7, 2 }, { 7, 3 }, { 7, 5 }, { 7, 6 } }

describe("clearing a belt", function()
	it("empties the whole run it is on, through bends and bridges, and stops at a splitter", function()
		local world = jammed()
		expect(on(world, MAIN) > 10).toBe(true)
		local splitterBefore = on(world, { { 7, 7 } })
		local behindBefore = on(world, { { 7, 8 }, { 7, 9 } })
		expect(splitterBefore > 0).toBe(true)
		-- Feed the crossing belt by hand.
		local crossing = world.plots[1].byId[simkit.id(world, 9, 4)].lanes[1]
		local index = world.catalog.itemIndex.coal + 1024
		crossing.n, crossing.pos[1], crossing.dat[1], crossing.uid[1] = 1, 10, index, 1

		expect(outcome(world, { kind = "ClearBelt", id = simkit.id(world, 5, 2), whole = true })).toBe("Ok")
		-- One tick has gone by, in which the drill may have put out one more.
		expect(on(world, MAIN) <= 1).toBe(true)
		expect(world.plots[1].byId[simkit.id(world, 7, 4)].lanes[1].n).toBe(0)
		-- The bridge's other lane, and the belt it carries, are another run.
		expect(on(world, { { 9, 4 }, { 8, 4 } }) + world.plots[1].byId[simkit.id(world, 7, 4)].lanes[2].n).toBe(1)
		expect(on(world, { { 7, 7 } }) >= splitterBefore - 1).toBe(true)
		expect(on(world, { { 7, 8 }, { 7, 9 } })).toBe(behindBefore)
	end)

	it("throws the items away, unsold and uncounted", function()
		local world = jammed()
		world:drainStats(1)
		expect(outcome(world, { kind = "ClearBelt", id = simkit.id(world, 7, 3), whole = true })).toBe("Ok")
		local stats = world:drainStats(1)
		expect(stats.soldValue).toBe(0)
		expect(simkit.sum(stats.soldCount)).toBe(0)
	end)

	it("follows a run once a tick, however often it is cleared, until the layout changes", function()
		local world = jammed()
		local follows = 0
		local original = Model.run
		Model.run = function(building)
			follows += 1
			return original(building)
		end
		local first, last = simkit.id(world, 4, 2), simkit.id(world, 7, 6)
		for _ = 1, 100 do
			world:apply(1, { kind = "ClearBelt", id = first, whole = true })
			world:apply(1, { kind = "ClearBelt", id = last, whole = true })
		end
		world:step()
		expect(follows).toBe(1)
		expect(on(world, MAIN) <= 1).toBe(true)

		-- A Belt on the splitter's cell joins what is behind it to the run, so the second clear reaches that too.
		expect(on(world, { { 7, 8 }, { 7, 9 } }) > 0).toBe(true)
		world:apply(1, { kind = "ClearBelt", id = first, whole = true })
		world:apply(1, { kind = "Remove", id = simkit.id(world, 7, 7) })
		world:apply(1, { kind = "Place", typeId = "belt", floor = 1, x = 7, z = 7, rot = S })
		world:apply(1, { kind = "ClearBelt", id = first, whole = true })
		world:step()
		Model.run = original
		expect(follows).toBe(3)
		expect(on(world, { { 7, 8 }, { 7, 9 } })).toBe(0)
	end)

	it("can empty just one cell", function()
		local world = jammed()
		local before = on(world, MAIN)
		local cell = on(world, { { 5, 2 } })
		expect(cell > 0).toBe(true)
		world:apply(1, { kind = "ClearBelt", id = simkit.id(world, 5, 2), whole = false })
		world:stepPlot(1)
		expect(on(world, { { 5, 2 } }) <= 1).toBe(true)
		expect(on(world, MAIN) >= before - cell).toBe(true)
	end)

	it("goes through a lift to the floor below", function()
		local content = simkit.content({ { x = 2, z = 2, item = "ore" } })
		local layout = join(
			{ put("drill", 2, 2, E, { tier = 3 }) },
			run(4, 2, E, 3),
			{ put("lift", 7, 2, E) },
			run(8, 2, E, 3, 2)
		)
		local world = simkit.world(content, layout)
		simkit.steps(world, 1500)
		expect(on(world, { { 8, 2 }, { 9, 2 }, { 10, 2 } }, 2) > 0).toBe(true)
		world:apply(1, { kind = "ClearBelt", id = simkit.id(world, 4, 2), whole = true })
		world:stepPlot(1)
		expect(on(world, { { 8, 2 }, { 9, 2 }, { 10, 2 } }, 2)).toBe(0)
		expect(on(world, { { 7, 2 } })).toBe(0)
	end)

	it("stops at machines and leaves what is inside them", function()
		local world = simkit.world(simkit.content({ { x = 11, z = 2, item = "ore" } }), {
			put("drill", 11, 2, S, { tier = 3 }),
			put("belt", 12, 4, S),
			put("belt", 12, 5, S),
			put("forge", 12, 6, S),
			put("belt", 12, 8, S),
			put("belt", 12, 9, S),
		})
		simkit.steps(world, 600)
		local held = simkit.held(world, "ore")
		expect(held.waiting > 0).toBe(true)
		local below = on(world, { { 12, 8 }, { 12, 9 } })
		expect(below > 0).toBe(true)
		world:apply(1, { kind = "ClearBelt", id = simkit.id(world, 12, 5), whole = true })
		world:stepPlot(1)
		expect(simkit.held(world, "ore").waiting >= held.waiting).toBe(true)
		expect(on(world, { { 12, 8 }, { 12, 9 } }) >= below).toBe(true)
	end)

	it("is refused for anything that isn't a belt", function()
		local world = jammed()
		expect(outcome(world, { kind = "ClearBelt", id = simkit.id(world, 2, 2), whole = true })).toBe(
			"UnknownBuilding"
		)
		expect(outcome(world, { kind = "ClearBelt", id = 999, whole = true })).toBe("UnknownBuilding")
		expect(outcome(world, { kind = "ClearBelt", id = simkit.id(world, 5, 2), whole = 1 :: any })).toBe("BadCommand")
	end)

	it("lists the lanes it would clear", function()
		local world = jammed()
		local lanes = world:run(1, simkit.id(world, 4, 2))
		local cells = {}
		for _, lane in lanes do
			table.insert(cells, `{lane.x},{lane.z},{lane.slot}`)
		end
		table.sort(cells)
		expect(cells).toEqual({ "4,2,1", "5,2,1", "6,2,1", "7,2,1", "7,3,1", "7,4,1", "7,5,1", "7,6,1" })
		expect(#world:run(1, simkit.id(world, 7, 7))).toBe(1)
		expect(#world:run(1, simkit.id(world, 2, 2))).toBe(0)
	end)
end)

describe("pausing", function()
	local function line(): Sim.World
		return simkit.world(
			simkit.content({ { x = 11, z = 2, item = "ore" } }),
			join({
				put("drill", 11, 2, S, { tier = 3 }),
				put("forge", 12, 8, S),
			}, run(12, 4, S, 4), run(12, 10, S, 12))
		)
	end

	it("stops a drill digging while its line drains", function()
		local world = line()
		simkit.steps(world, 400)
		local drill = simkit.id(world, 11, 2)
		expect(simkit.riding(world, "ore") > 3).toBe(true)
		expect(outcome(world, { kind = "Pause", id = drill, paused = true })).toBe("Ok")
		world:drainStats(1)
		simkit.steps(world, 600)
		local stats = world:drainStats(1)
		expect(simkit.total(stats.produced, "ore") <= 1).toBe(true)
		expect(simkit.riding(world, "ore")).toBe(0)
		expect(simkit.total(stats.soldCount, "bar") > 3).toBe(true)
		expect((world:view(1, drill))).toBe("Paused")
		expect(outcome(world, { kind = "Pause", id = drill, paused = false })).toBe("Ok")
		simkit.steps(world, 200)
		expect(simkit.total(world:drainStats(1).produced, "ore") > 5).toBe(true)
	end)

	it("lets a machine finish what it started, then take nothing more", function()
		local world = line()
		simkit.steps(world, 400)
		local forge = simkit.id(world, 12, 8)
		world:apply(1, { kind = "Pause", id = forge, paused = true })
		simkit.steps(world, 200)
		local held = simkit.held(world, "ore")
		expect(held.working).toBe(0)
		world:drainStats(1)
		simkit.steps(world, 200)
		local stats = world:drainStats(1)
		expect(simkit.total(stats.soldCount, "bar")).toBe(0)
		expect(simkit.held(world, "ore").waiting).toBe(held.waiting)
		-- Not that it has no use for ore.
		expect(simkit.refusing(world)).toEqual({})
		expect((world:view(1, forge))).toBe("Paused")
	end)

	it("stops a generator lighting more fuel", function()
		local world = simkit.world(simkit.content(), { put("generator", 12, 18, S) })
		local id = simkit.id(world, 12, 18)
		local station = world.plots[1].byId[id].station :: any
		local bolt = world.catalog.itemIndex.bolt + 1024
		station.inN, station.inputs[1], station.inCount[bolt % 1024], station.inTypes = 1, bolt, 1, 1
		world:apply(1, { kind = "Pause", id = id, paused = true })
		simkit.steps(world, 20)
		expect(station.burnLeft).toBe(0)
		expect(station.inN).toBe(1)
	end)

	it("is refused for belts, sellers and the Core", function()
		local world = line()
		expect(outcome(world, { kind = "Pause", id = simkit.id(world, 12, 4), paused = true })).toBe("UnknownBuilding")
		expect(outcome(world, { kind = "Pause", id = -1, paused = true })).toBe("UnknownBuilding")
		expect(outcome(world, { kind = "Pause", id = simkit.id(world, 11, 2), paused = "yes" :: any })).toBe(
			"BadCommand"
		)
	end)

	it("is kept in the layout, and in a snapshot", function()
		local world = line()
		local drill = simkit.id(world, 11, 2)
		world:apply(1, { kind = "Pause", id = drill, paused = true })
		simkit.steps(world, 5)
		local layout = world:layout(1)
		local paused = 0
		for _, entry in layout do
			if entry.paused then
				paused += 1
				expect(entry.typeId).toBe("drill")
			end
		end
		expect(paused).toBe(1)

		local again = simkit.world(simkit.content({ { x = 11, z = 2, item = "ore" } }), layout)
		expect((again:view(1, simkit.id(again, 11, 2)))).toBe("Paused")

		local copy = Sim.new(simkit.content({ { x = 11, z = 2, item = "ore" } }))
		copy:restore(1, world:snapshot(1))
		expect((copy:view(1, drill))).toBe("Paused")
		expect(copy:hash(1)).toBe(world:hash(1))
		world:apply(1, { kind = "Pause", id = drill, paused = false })
		world:stepPlot(1)
		copy:stepPlot(1)
		expect(copy:hash(1) ~= world:hash(1)).toBe(true)
	end)
end)

-- Two Drills of a Level each make 60 a minute at Level 2, and a Forge of that Level uses 120 a minute. At 32:36 in the
-- second playtest two such lines merged into one Belt in front of a Level 2 Forge, and the Belt stayed full.
describe("two lines into one machine", function()
	local function merged(beltTier: number, forgeTier: number): Sim.World
		local content = table.clone(Content) :: any
		content.floors = {
			{
				nodes = {
					{ x = 11, z = 2, item = "sporeglass_ore" },
					{ x = 6, z = 6, item = "sporeglass_ore" },
				},
				blocked = {},
			},
		}
		local layout = join(
			{
				put("drill", 11, 2, S, { tier = 2 }),
				put("drill", 6, 6, E, { tier = 2 }),
				put("forge", 12, 13, S, { tier = forgeTier }),
				put("belt", 11, 4, E, { tier = beltTier }),
			},
			run(12, 4, S, 9, 1, beltTier),
			run(8, 6, S, 2, 1, beltTier),
			-- The second line comes in from the side.
			run(8, 8, E, 4, 1, beltTier),
			run(12, 15, S, 7, 1, beltTier)
		)
		return simkit.world(content, layout)
	end

	it("keep both drills and the forge going flat out, with no lasting queue", function()
		for _, beltTier in { 1, 2 } do
			local world = merged(beltTier, 2)
			simkit.steps(world, 3000)
			world:drainStats(1)
			local riding = simkit.riding(world)
			simkit.steps(world, 6000)
			local stats = world:drainStats(1)
			-- 120 a minute for ten minutes.
			expect(simkit.total(stats.produced, "sporeglass_ore")).toBe(1200)
			expect(simkit.total(stats.produced, "glowglass")).toBe(1200)
			expect(math.abs(simkit.riding(world) - riding) <= 2).toBe(true)
		end
	end)

	it("keep a queue made while the forge was slower, until a drill is paused", function()
		local world = merged(2, 1)
		simkit.steps(world, 1200)
		world:apply(1, { kind = "SetTier", id = simkit.id(world, 12, 13), tier = 2 })
		simkit.steps(world, 600)
		local queued = simkit.riding(world, "sporeglass_ore")
		simkit.steps(world, 3000)
		-- In equals out, so the queue never shrinks.
		expect(simkit.riding(world, "sporeglass_ore")).toBe(queued)
		local drill = simkit.id(world, 6, 6)
		world:apply(1, { kind = "Pause", id = drill, paused = true })
		simkit.steps(world, 300)
		world:apply(1, { kind = "Pause", id = drill, paused = false })
		simkit.steps(world, 600)
		expect(simkit.riding(world, "sporeglass_ore") < queued // 2).toBe(true)
	end)
end)
