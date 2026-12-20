--!strict
-- Whether the belts that feed a machine are backed up, and what a drill digs next.

local Sim = require("../../../src/shared/sim/Sim")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local S = simkit.S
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
