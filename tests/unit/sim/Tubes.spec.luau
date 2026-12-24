--!strict
-- Cargo Tubes.

local Grid = require("../../../src/shared/sim/Grid")
local Model = require("../../../src/shared/sim/Model")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = simkit.N, simkit.E, simkit.S, simkit.W
local put, run, join = simkit.put, simkit.run, simkit.join

-- A launcher at 4, 4, and a catcher at 12, 4 with a belt after it.
local PAIR = join({ put("tube_in", 4, 4, N), put("tube_out", 12, 4, E) }, run(13, 4, E, 8))

local function laneAt(world: Sim.World, x: number, z: number, floor: number?): Model.Lane
	return world.plots[1].byId[simkit.id(world, x, z, floor)].lanes[1]
end

-- Puts an item in the middle of a belt, launcher or catcher.
local function drop(world: Sim.World, x: number, z: number, item: string, floor: number?, pos: number?)
	local kind = world.catalog.itemIndex[item] + 1024
	Model.pushItem(world.plots[1], laneAt(world, x, z, floor), pos or 120, kind)
end

-- How many items are on a cell.
local function count(world: Sim.World, x: number, z: number, floor: number?): number
	return laneAt(world, x, z, floor).n
end

-- Steps until there is an item on a cell. Returns how many ticks it took.
local function untilAt(world: Sim.World, x: number, z: number, floor: number?): number
	for ticks = 1, 200 do
		world:step()
		if count(world, x, z, floor) > 0 then
			return ticks
		end
	end
	error("it never got there")
end

local function configure(world: Sim.World, x: number, z: number, channel: number)
	world:apply(1, { kind = "Configure", id = simkit.id(world, x, z), config = channel })
end

describe("a tube", function()
	it("takes a second, at every tier", function()
		for tier = 1, 3 do
			local layout = { put("tube_in", 4, 4, N, { tier = tier }), put("tube_out", 12, 4, E, { tier = tier }) }
			local world = simkit.world(simkit.content(), layout)
			-- At the top of the launcher, where the tube starts.
			drop(world, 4, 4, "ore", 1, Grid.CELL_UNITS)
			-- The last tick is the one it comes out in.
			expect(untilAt(world, 12, 4)).toBe(11)
		end
	end)

	it("keeps an item as it was", function()
		local world = simkit.world(simkit.content(), PAIR)
		local plot = world.plots[1]
		Model.pushItem(plot, laneAt(world, 4, 4), 120, world.catalog.itemIndex.bar + 3 * 1024)
		local uid = laneAt(world, 4, 4).uid[1]
		untilAt(world, 12, 4)
		local seen = {}
		world:forEachItem(1, nil, function(_, _, item, variant, id)
			table.insert(seen, `{world:itemId(item)} {world:variantId(variant)} {id}`)
		end)
		expect(seen).toEqual({ `bar golden {uid}` })
	end)

	it("reaches any floor", function()
		for floor = 1, 3 do
			local world = simkit.world(
				simkit.content(),
				{ put("tube_in", 4, 4, N), put("tube_out", 20, 20, W, { floor = floor }) }
			)
			drop(world, 4, 4, "ore")
			untilAt(world, 20, 20, floor)
			expect(count(world, 4, 4)).toBe(0)
		end
	end)

	it("takes in as much as a belt of its tier", function()
		for tier, perSecond in { 2, 4, 8 } do
			local layout = join(
				run(4, 8, N, 4, 1, tier),
				{ put("tube_in", 4, 4, N, { tier = tier }), put("tube_out", 11, 17, S, { tier = tier }) },
				run(11, 18, S, 4, 1, tier)
			)
			local world = simkit.world(simkit.content(), layout)
			for tick = 1, 400 do
				if tick == 201 then
					world:drainStats(1)
				end
				-- The belt below it is always full.
				local lane = laneAt(world, 4, 8)
				local room = if lane.n == 0 then Grid.CELL_UNITS else lane.pos[lane.n] - Grid.SPACING
				if room >= 0 then
					drop(world, 4, 8, "ore", 1, room)
				end
				world:step()
			end
			expect(simkit.total(world:drainStats(1).soldCount, "ore")).toBe(perSecond * 20)
		end
	end)

	it("takes items in from every side", function()
		local content = simkit.content()
		local layout = join(
			{ put("tube_in", 4, 4, N), put("tube_out", 12, 4, E) },
			run(4, 3, S, 1),
			run(5, 4, W, 1),
			run(4, 5, N, 1),
			run(3, 4, E, 1)
		)
		for _, from in { { 4, 3 }, { 5, 4 }, { 4, 5 }, { 3, 4 } } do
			local world = simkit.world(content, layout)
			drop(world, from[1], from[2], "ore")
			untilAt(world, 12, 4)
		end
	end)

	it("lets an item out in front, and nothing in", function()
		local world = simkit.world(simkit.content(), join(PAIR, run(11, 4, E, 1), run(12, 5, N, 1), run(12, 3, S, 1)))
		for _, from in { { 11, 4 }, { 12, 5 }, { 12, 3 } } do
			drop(world, from[1], from[2], "coal")
		end
		drop(world, 4, 4, "ore")
		simkit.steps(world, 200)
		expect(count(world, 11, 4)).toBe(1)
		expect(count(world, 12, 5)).toBe(1)
		expect(count(world, 12, 3)).toBe(1)
		expect(count(world, 20, 4)).toBe(1)
	end)

	it("feeds a machine", function()
		local world = simkit.world(
			simkit.content(),
			{ put("tube_in", 4, 4, N), put("tube_out", 12, 4, E), put("forge", 13, 4, E) }
		)
		drop(world, 4, 4, "ore")
		simkit.steps(world, 80)
		expect(simkit.total(world:drainStats(1).produced, "bar")).toBe(1)
	end)
end)

describe("channels", function()
	it("keep their items apart", function()
		for channel = 1, 8 do
			local layout = { put("tube_in", 4, 4, N, { config = channel }) }
			for other = 1, 8 do
				table.insert(layout, put("tube_out", 2 * other, 12, S, { config = other }))
			end
			local world = simkit.world(simkit.content(), layout)
			drop(world, 4, 4, "ore")
			simkit.steps(world, 40)
			for other = 1, 8 do
				expect(count(world, 2 * other, 12)).toBe(if other == channel then 1 else 0)
			end
		end
	end)

	it("start as the first one", function()
		local world = simkit.world(simkit.content(), PAIR)
		for _, at in { { 4, 4 }, { 12, 4 } } do
			expect((world:buildingAt(1, 1, at[1], at[2]) :: Types.BuildingInfo).config).toBe(1)
		end
	end)

	it("can be changed", function()
		local world = simkit.world(simkit.content(), PAIR)
		configure(world, 4, 4, 5)
		drop(world, 4, 4, "ore")
		simkit.steps(world, 60)
		-- Nothing catches on the fifth, so it waits.
		expect(simkit.riding(world, "ore")).toBe(1)
		expect(count(world, 4, 4)).toBe(1)
		configure(world, 12, 4, 5)
		expect(untilAt(world, 12, 4)).toBe(1)
	end)

	it("are refused when there is no such one", function()
		local world = simkit.world(simkit.content(), PAIR)
		world:drainStats(1)
		configure(world, 4, 4, 9)
		world:step()
		expect((world:drainStats(1).events[1] :: any).reason).toBe("BadConfig")
	end)
end)

describe("taking turns", function()
	local THREE = join(
		{ put("tube_in", 4, 4, N) },
		{ put("tube_out", 8, 8, E), put("tube_out", 8, 12, E), put("tube_out", 8, 16, E, { floor = 2 }) },
		run(9, 8, E, 4),
		run(9, 12, E, 4),
		run(9, 16, E, 4, 2)
	)

	-- Sends items through one at a time. Returns how many have gone each way.
	local function send(world: Sim.World, times: number): { number }
		for _ = 1, times do
			drop(world, 4, 4, "ore")
			simkit.steps(world, 40)
		end
		local totals = { 0, 0, 0 }
		world:forEachItem(1, nil, function(lane)
			local way = if lane.z == 8 then 1 elseif lane.z == 12 then 2 elseif lane.z == 16 then 3 else nil
			if way then
				totals[way] += 1
			end
		end)
		return totals
	end

	it("is shared evenly between catchers", function()
		local world = simkit.world(simkit.content(), THREE)
		expect(send(world, 1)).toEqual({ 1, 0, 0 })
		expect(send(world, 1)).toEqual({ 1, 1, 0 })
		expect(send(world, 1)).toEqual({ 1, 1, 1 })
		expect(send(world, 3)).toEqual({ 2, 2, 2 })
	end)

	it("skips catchers that are full", function()
		local blocked = join(
			{ put("tube_in", 4, 4, N), put("tube_out", 8, 8, E), put("tube_out", 8, 12, E) },
			-- The first leads nowhere.
			run(9, 12, E, 8)
		)
		local world = simkit.world(simkit.content(), blocked)
		for _ = 1, 10 do
			drop(world, 4, 4, "ore")
			simkit.steps(world, 40)
			expect(simkit.broken(world)).toBe(nil)
		end
		expect(count(world, 8, 8)).toBe(2)
		expect(count(world, 4, 4)).toBe(0)
		expect(simkit.riding(world, "ore")).toBe(10)
	end)

	it("makes items wait in the launcher while every catcher is full", function()
		local world = simkit.world(
			simkit.content(),
			join({ put("tube_in", 4, 4, N), put("tube_out", 12, 4, E) }, run(4, 7, N, 3))
		)
		for _ = 1, 10 do
			drop(world, 4, 7, "ore")
			simkit.steps(world, 60)
		end
		expect(count(world, 12, 4)).toBe(2)
		expect(simkit.riding(world, "ore")).toBe(10)
		expect(simkit.broken(world)).toBe(nil)
		-- They go again once there is somewhere to go.
		for x = 13, 20 do
			world:apply(1, { kind = "Place", typeId = "belt", floor = 1, x = x, z = 4, rot = E })
		end
		simkit.steps(world, 200)
		expect(count(world, 4, 4)).toBe(0)
	end)

	it("lets nothing out of a launcher's front, even with nowhere to send it", function()
		local layout = join(
			{ put("drill", 4, 4, S), put("tube_in", 5, 8, S), put("portal", 5, 12, N) },
			run(5, 6, S, 2),
			run(5, 9, S, 3)
		)
		local world = simkit.world(simkit.content({ { x = 4, z = 4, item = "ore" } }), layout)
		simkit.steps(world, 400)
		expect(count(world, 5, 8) > 0).toBe(true)
		expect(count(world, 5, 9)).toBe(0)
		expect(world:drainStats(1).soldCount).toEqual({})
	end)

	it("is shared evenly between launchers", function()
		local nodes = { { x = 4, z = 4, item = "ore" }, { x = 4, z = 8, item = "coal" } }
		local layout = {
			put("drill", 4, 4, E, { tier = 3 }),
			put("drill", 4, 8, E, { tier = 3 }),
			put("tube_in", 6, 4, N),
			put("tube_in", 6, 8, N),
			put("tube_out", 11, 21, S),
		}
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 400)
		world:drainStats(1)
		simkit.steps(world, 400)
		local sold = world:drainStats(1).soldCount
		-- A Mk 1 catcher passes on 2 a second.
		expect(simkit.sum(sold)).toBe(80)
		expect(math.abs(simkit.total(sold, "ore") - 40) <= 1).toBe(true)
	end)
end)

describe("upgrading and removing", function()
	it("keeps the items in a tube that still fit", function()
		local world = simkit.world(simkit.content(), PAIR)
		drop(world, 4, 4, "ore", 1, 300)
		drop(world, 4, 4, "ore", 1, 100)
		for tier = 2, 3 do
			world:apply(1, { kind = "SetTier", id = simkit.id(world, 4, 4), tier = tier })
			world:step()
			expect(simkit.broken(world)).toBe(nil)
			expect(simkit.riding(world, "ore")).toBe(2)
		end
		simkit.steps(world, 60)
		expect(count(world, 4, 4)).toBe(0)
		expect(simkit.riding(world, "ore")).toBe(2)
	end)

	it("takes what is inside a launcher with it", function()
		local world = simkit.world(simkit.content(), PAIR)
		drop(world, 4, 4, "ore", 1, 300)
		world:apply(1, { kind = "Remove", id = simkit.id(world, 4, 4) })
		simkit.steps(world, 40)
		expect(simkit.riding(world)).toBe(0)
	end)
end)

describe("what is drawn", function()
	it("says how far up the tube an item is", function()
		local world = simkit.world(simkit.content(), PAIR)
		drop(world, 4, 4, "ore")
		local positions = {}
		for _ = 1, 20 do
			world:step()
			world:forEachItem(1, 1, function(lane, pos)
				if lane.typeId == "tube_in" then
					expect(lane.length).toBe(Grid.CELL_UNITS + 10 * 24)
					table.insert(positions, pos)
				end
			end)
		end
		expect(positions[1]).toBe(144)
		-- It goes past the top of the cell and on up the tube.
		expect(math.max(table.unpack(positions)) > Grid.CELL_UNITS).toBe(true)
	end)

	it("keeps the launcher and the catcher on their own floors", function()
		local world =
			simkit.world(simkit.content(), { put("tube_in", 4, 4, N), put("tube_out", 12, 4, E, { floor = 3 }) })
		drop(world, 4, 4, "ore")
		local floors = {}
		for _ = 1, 20 do
			world:step()
			world:forEachItem(1, nil, function(lane)
				floors[lane.floor] = true
			end)
		end
		expect(floors).toEqual({ true, nil :: any, true })
	end)
end)

describe("snapshots", function()
	it("carry on with items in flight and turns under way", function()
		local content = simkit.content({ { x = 4, z = 6, item = "ore", rich = true } })
		local layout = join(
			{ put("drill", 4, 6, N, { tier = 3 }), put("tube_in", 4, 5, N), put("tube_in", 5, 5, N) },
			{ put("tube_out", 10, 8, E), put("tube_out", 10, 12, E), put("tube_out", 10, 4, E, { floor = 2 }) },
			run(11, 8, E, 3),
			run(11, 12, S, 10)
		)
		local world = simkit.world(content, layout)
		for _ = 1, 60 do
			simkit.steps(world, 7)
			local copy = Sim.new(content)
			copy:restore(1, world:snapshot(1))
			expect(copy:hash(1)).toBe(world:hash(1))
			local again = Sim.new(content)
			again:restore(1, copy:snapshot(1))
			simkit.steps(copy, 30)
			simkit.steps(again, 30)
			expect(again:hash(1)).toBe(copy:hash(1))
			-- The original goes on just the same.
			local other = Sim.new(content)
			other:restore(1, world:snapshot(1))
			simkit.steps(other, 7)
			simkit.steps(world, 7)
			expect(other:hash(1)).toBe(world:hash(1))
		end
		expect(simkit.total(world:drainStats(1).soldCount, "ore") > 20).toBe(true)
	end)
end)
