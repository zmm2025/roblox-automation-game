--!strict
-- Random factories, built and run through the server's command path, with the simulation's rules checked on every
-- tick (see tests/factorykit.luau). This is the quick version; the long one is `node scripts/sim.mjs random`.

local Content = require("../../../src/shared/content/Content")
local SavedLayout = require("../../../src/shared/rules/SavedLayout")
local Sim = require("../../../src/shared/sim/Sim")
local Wire = require("../../../src/shared/net/Wire")
local factorykit = require("../../factorykit")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SEEDS = 120
local TICKS = 300
-- See `did` in factorykit.
local EVERYTHING = {
	"Place",
	"Drag",
	"Move",
	"Turn",
	"Remove",
	"SetTier",
	"Configure",
	"Pause",
	"ClearBelt",
	"Mixed",
	"ClearItems",
	"Boost",
	"SetSpeed",
	"SetNextVariant",
	"UnlockFloor",
	"UnlockRecipe",
	"Recore",
}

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

	-- Two long sessions, one with bursts of clears and changes mixed in one tick. Between them the player and the server
	-- do everything there is to do. The server's world, a client's fed off the wire and one restored from a snapshot must
	-- be the same in every part, every tick.
	it("are the same on the server and on clients on every tick of a long session", function()
		local did: { [string]: number } = {}
		for seed, bursts in { [15] = true, [30] = false } do
			local result = factorykit.run(seed, { ticks = 6000, compareEvery = 1, bursts = bursts })
			expect(result.problem).toBe(nil)
			expect(result.sold > 100 and result.crafts > 30).toBe(true)
			for what, count in result.did do
				did[what] = (did[what] or 0) + count
			end
		end
		local never = {}
		for _, what in EVERYTHING do
			if did[what] == nil then
				table.insert(never, what)
			end
		end
		expect(never).toEqual({})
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

	-- Saves made before paused was saved have no seventh entry, and those made since have 1 there for a paused one. Both
	-- must load the way a rejoin loads them.
	it("loads old and new saves through the wire", function()
		-- One saved building, which mixes names and numbers.
		local function saved(...: any): { any }
			return { ... }
		end
		local function load(floors: any): { [string]: boolean }
			local world = Sim.new(Content)
			world:addPlot(1, 1)
			world:apply(1, { kind = "LoadLayout", buildings = SavedLayout.unpack(floors) })
			world:step()
			local again = factorykit.rejoin(world, 1, Wire.new(Content))
			local paused = {}
			for _, entry in again:layout(1) do
				paused[entry.typeId] = entry.paused == true
			end
			return paused
		end
		local old = { { saved("drill", 11, 17, 2, 1), saved("belt", 11, 19, 2, 1), saved("forge", 11, 20, 2, 1) } }
		expect(load(old)).toEqual({ drill = false, belt = false, forge = false })
		local new = {
			{
				saved("drill", 11, 17, 2, 1, 0, 1),
				saved("belt", 11, 19, 2, 1, 0, 1),
				saved("forge", 11, 20, 2, 1, 0, 1),
			},
		}
		-- A belt can't be paused, so its flag is dropped.
		expect(load(new)).toEqual({ drill = true, belt = false, forge = true })
	end)

	it("plays a recorded run back the same", function()
		local first = factorykit.run(3, { ticks = 300 })
		local again = factorykit.run(3, { ticks = 300, actions = first.actions })
		expect(first.ok and again.ok).toBe(true)
		expect(again.hash).toBe(first.hash)
		expect(again.sold).toBe(first.sold)
	end)
end)
