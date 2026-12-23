--!strict
-- Random factories, built and run through the server's command path, with the simulation's rules checked on every
-- tick (see tests/factorykit.luau). This is the quick version; the long one is `node scripts/sim.mjs random`.

local factorykit = require("../../factorykit")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SEEDS = 120
local TICKS = 300

describe("random factories", function()
	it(`keep every rule over {SEEDS} seeds of {TICKS} ticks`, function()
		local failures = {}
		local sold, crafts, accepted, refused = 0, 0, 0, 0
		for seed = 1, SEEDS do
			local options = { ticks = TICKS, order = seed % 20 == 0 }
			local result = if seed % 50 == 0 then factorykit.twice(seed, options) else factorykit.run(seed, options)
			if not result.ok then
				table.insert(failures, `seed {seed}, tick {result.tick}: {result.problem}`)
			end
			sold += result.sold
			crafts += result.crafts
			accepted += result.accepted
			refused += result.refusedCount
		end
		expect(failures).toEqual({})
		-- The factories do something: they sell, they craft, and some requests are refused.
		expect(sold > 200 and crafts > 100 and accepted > 3000 and refused > 1000).toBe(true)
	end)

	-- Small cases the random factories found, cut down. Each was a failure before its fix.

	-- Seed 6: the wire had no room for `paused`, so a Place lost it on its way to the simulation, and a saved factory's
	-- paused machines came back running.
	it("keeps a copy of a paused Forge paused", function()
		local result = factorykit.run(6, {
			ticks = 20,
			snapshotAt = 0,
			actions = {
				{
					tick = 13,
					kind = "request",
					commands = {
						{
							kind = "Place",
							typeId = "forge",
							floor = 1,
							x = 3,
							z = 0,
							rot = 1,
							tier = 1,
							config = 0,
							paused = true,
						},
					},
				},
			},
		})
		expect(result.problem).toBe(nil)
		expect(result.layout[1].paused).toBe(true)
	end)

	it("plays a recorded run back the same", function()
		local first = factorykit.run(3, { ticks = 300 })
		local again = factorykit.run(3, { ticks = 300, actions = first.actions })
		expect(first.ok and again.ok).toBe(true)
		expect(again.hash).toBe(first.hash)
		expect(again.sold).toBe(first.sold)
	end)
end)
