--!strict
-- Whether the belts that feed a machine are backed up, and what a drill digs next.

local Sim = require("../../../src/shared/sim/Sim")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = simkit.N, simkit.E, simkit.S, simkit.W
local put = simkit.put

-- A drill on a belt into a Forge, which sells what it makes. `drill` and `forge` are their tiers.
local function line(drill: number, forge: number): Sim.World
	return simkit.world(simkit.content({ { x = 11, z = 0, item = "ore" } }), {
		put("drill", 11, 0, S, { tier = drill }),
		put("belt", 12, 2, S, { tier = 3 }),
		put("belt", 12, 3, S, { tier = 3 }),
		put("belt", 12, 4, S, { tier = 3 }),
		put("belt", 12, 5, S, { tier = 3 }),
		put("forge", 12, 6, S, { tier = forge }),
		put("belt", 12, 8, S, { tier = 3 }),
		put("portal", 12, 9, S),
	})
end

describe("a machine's feed", function()
	it("is backed up when more comes than the machine takes, while it still works", function()
		local world = line(3, 1)
		simkit.steps(world, 600)
		local forge = simkit.id(world, 12, 6)
		expect(world:fedFull(1, forge)).toBe(true)
		expect((world:view(1, forge))).toBe("Working")
	end)

	it("isn't when the machine keeps up", function()
		local world = line(1, 3)
		simkit.steps(world, 600)
		expect(world:fedFull(1, simkit.id(world, 12, 6))).toBe(false)
	end)

	it("is only asked of machines", function()
		local world = line(3, 1)
		simkit.steps(world, 600)
		expect(world:fedFull(1, simkit.id(world, 12, 3))).toBe(false)
		expect(world:fedFull(1, simkit.id(world, 11, 0))).toBe(false)
	end)
end)

describe("what a drill digs next", function()
	it("is its node's item, and nothing for anything else", function()
		local world = line(1, 1)
		expect(world:digs(1, simkit.id(world, 11, 0))).toBe("ore")
		expect(world:digs(1, simkit.id(world, 12, 6))).toBe(nil)
	end)

	it("follows a mixed vein's cycle", function()
		local content = simkit.content({ { x = 11, z = 0, item = "ore", cycle = { "ore", "coal" } } })
		local world = simkit.world(content, { put("drill", 11, 0, S, { tier = 3 }), put("belt", 12, 2, S) })
		local drill = simkit.id(world, 11, 0)
		expect(world:digs(1, drill)).toBe("ore")
		simkit.steps(world, 6)
		expect(world:digs(1, drill)).toBe("coal")
	end)
end)

describe("what waits at a machine for good", function()
	-- Bars left on a belt from before, as `item`, with a drill behind them.
	local function left(item: string): Sim.World
		local world = line(1, 1)
		local lane = world.plots[1].byId[simkit.id(world, 12, 5)].lanes[1]
		repeat
			simkit.steps(world, 1)
		until lane.n > 0
		local index = world.catalog.itemIndex[item]
		lane.dat[1] += index - lane.dat[1] % 1024
		simkit.steps(world, 200)
		return world
	end

	local function said(world: Sim.World): string
		local list: { string } = {}
		for _, jam in world:jams(1) do
			table.insert(list, `{jam.id == simkit.id(world, 12, 5)} {jam.item} {jam.full}`)
		end
		return table.concat(list, ", ")
	end

	it("is what the machine has no use for, by the belt it is on", function()
		expect(said(left("bar"))).toBe("true bar false")
	end)

	it("isn't what the machine takes, though it has to wait for it", function()
		expect(said(left("ore"))).toBe("")
		local full = line(3, 1)
		simkit.steps(full, 600)
		expect(said(full)).toBe("")
	end)

	it("goes once the belt is cleared", function()
		local world = left("bar")
		world:apply(1, { kind = "ClearBelt", id = simkit.id(world, 12, 5), whole = true })
		simkit.steps(world, 200)
		expect(said(world)).toBe("")
	end)

	-- A drill whose belt ends in a Sorter or a Splitter, with one machine in front of that and something at its side.
	local function parted(item: string, part: string, config: number?, front: string, side: { any }): Sim.World
		return simkit.world(
			simkit.content({ { x = 11, z = 0, item = item } }),
			simkit.join({
				put("drill", 11, 0, S, { tier = 3 }),
				put("belt", 12, 2, S, { tier = 3 }),
				put("belt", 12, 3, S, { tier = 3 }),
				put("belt", 12, 4, S, { tier = 3 }),
				put(part, 12, 5, S, { config = config, tier = 3 }),
				put(front, 12, 6, S),
			}, side)
		)
	end

	-- What is said to wait for good at any time in a while, and how often something does wait there.
	local function saidIn(world: Sim.World): (string, number)
		local lane = world.plots[1].byId[simkit.id(world, 12, 5)].lanes[1]
		local waits, seen = 0, {} :: { [string]: boolean }
		for _ = 1, 600 do
			local before = lane.n > 0 and lane.pos[1] == lane.length
			simkit.steps(world, 1)
			waits += if before and lane.n > 0 and lane.pos[1] == lane.length then 1 else 0
			seen[said(world)] = true
		end
		local list: { string } = {}
		for each in seen do
			table.insert(list, each)
		end
		table.sort(list)
		return table.concat(list, " or "), waits
	end

	local GEODE = 5
	local function busyForge(): { any }
		return { put("forge", 13, 4, E), put("portal", 15, 4, S) }
	end

	-- The step to clear it came up again and again on lines that worked.
	it("isn't what a Sorter sends to a busy machine at its side", function()
		local list, waits = saidIn(parted("ore", "sorter", GEODE, "cracker", busyForge()))
		expect(list).toBe("")
		expect(waits > 100).toBe(true)
		-- With no machine there, it does.
		local world = parted("ore", "sorter", GEODE, "cracker", {})
		simkit.steps(world, 200)
		expect(said(world)).toBe("true ore false")
	end)

	it("isn't what a Splitter can still send another way", function()
		local list, waits = saidIn(parted("ore", "splitter", nil, "cracker", busyForge()))
		expect(list).toBe("")
		expect(waits > 100).toBe(true)
		-- Bars that a Crafter has all it holds of, with a way past it, and then without.
		local world = parted("bar", "splitter", nil, "assembler", { put("belt", 13, 5, E), put("portal", 14, 4, S) })
		expect((saidIn(world))).toBe("")
		world:apply(1, { kind = "Remove", id = simkit.id(world, 13, 5) })
		simkit.steps(world, 200)
		expect(said(world)).toBe("true bar true")
	end)

	it("is what a building has of what is asked for, on its way or being made", function()
		local world = line(1, 1)
		simkit.steps(world, 200)
		local belt, forge = simkit.id(world, 12, 5), simkit.id(world, 12, 6)
		local function ever(id: number, item: string): boolean
			local found = false
			for _ = 1, 40 do
				simkit.steps(world, 1)
				found = found or world:carries(1, id, { [item] = true }) == item
			end
			return found
		end
		expect(ever(belt, "ore")).toBe(true)
		expect(ever(belt, "bar")).toBe(false)
		expect(ever(forge, "bar")).toBe(true)
		expect(ever(simkit.id(world, 12, 8), "bar")).toBe(true)
		expect(world:carries(1, 9_999, { ore = true })).toBe(nil)
	end)

	-- With the belts at its side full of the same, the line stopped and nothing was said.
	it("is what a Splitter can't send another way, as that is stuck too", function()
		local belts = { put("belt", 13, 5, E), put("belt", 14, 5, E) }
		local sides: { [string]: { any } } = {
			refused = { put("cracker", 15, 5, E) },
			nowhere = {},
			round = { put("belt", 15, 5, N), put("belt", 15, 4, W), put("belt", 14, 4, S) },
		}
		for name, side in sides do
			local world = parted("ore", "splitter", nil, "cracker", simkit.join(belts, side))
			simkit.steps(world, 600)
			expect(`{name}: {string.find(said(world), "true ore false") ~= nil}`).toBe(`{name}: true`)
			expect(world:isJammed(1, simkit.id(world, 12, 5))).toBe(true)
		end
		-- Full, but going on.
		local world = parted("ore", "splitter", nil, "cracker", {
			put("belt", 13, 5, E),
			put("belt", 14, 5, E),
			put("forge", 15, 5, E),
			put("portal", 17, 5, S),
		})
		expect((saidIn(world))).toBe("")
		expect(world:isJammed(1, simkit.id(world, 12, 5))).toBe(false)
		expect(world:isJammed(1, 9_999)).toBe(false)
	end)

	-- Clearing the Splitter alone takes one or two at a time.
	it("knows where most of what would come after it lies", function()
		local world = parted("ore", "splitter", nil, "cracker", {})
		simkit.steps(world, 600)
		local belt = simkit.id(world, 12, 4)
		expect(world:jams(1)[1].behind).toBe(belt)
		expect(world:isJammed(1, belt)).toBe(false)
		expect(world:isJammed(1, belt, "ore")).toBe(true)
		expect(world:isJammed(1, belt, "bar")).toBe(false)
		world:apply(1, { kind = "ClearBelt", id = belt, whole = true })
		simkit.steps(world, 1)
		expect(world:isJammed(1, belt, "ore")).toBe(false)
		expect(world:jams(1)[1].behind).toBe(nil)
		-- On the same run, it is cleared with it.
		expect(left("bar"):jams(1)[1].behind).toBe(nil)
	end)

	it("is said once for a Splitter that two machines refuse", function()
		local world = parted("ore", "splitter", nil, "cracker", { put("cracker", 13, 4, E) })
		simkit.steps(world, 200)
		expect(said(world)).toBe("true ore false")
	end)
end)
