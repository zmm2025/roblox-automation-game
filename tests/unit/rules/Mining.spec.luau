--!strict

local Content = require("../../../src/shared/content/Content")
local Mining = require("../../../src/shared/rules/Mining")
local Sim = require("../../../src/shared/sim/Sim")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function levels(pickaxe: number, bag: number): Upgrades.Levels
	return { pickaxe_power = pickaxe, bigger_bag = bag, offline_vault = 1 }
end

-- Hits a node again and again, a second apart.
local function hits(
	state: Mining.State,
	item: string,
	count: number,
	with: Upgrades.Levels,
	vein: boolean?
): { Mining.Hit }
	local results: { Mining.Hit } = {}
	local now = state.hitAt or 0
	for _ = 1, count do
		now += 1
		table.insert(results, Mining.hit(state, now, item, with, vein))
	end
	return results
end

describe("hitting ore", function()
	it("puts it in the backpack", function()
		local state = Mining.new(1)
		local hit = Mining.hit(state, 0, "sunstone_ore", levels(1, 1))
		expect(hit).toEqual({ kind = "Ore", item = "sunstone_ore", count = 1 })
		expect(state.bag).toEqual({ sunstone_ore = 1 })
	end)

	it("gives more with Pickaxe Power", function()
		for level, count in { 1, 3, 8 } do
			local state = Mining.new(1)
			Mining.hit(state, 0, "prism_ore", levels(level, 1))
			expect(Mining.bagCount(state)).toBe(count)
		end
	end)

	it("waits for the pickaxe, give or take the tolerance", function()
		local state = Mining.new(1)
		local with = levels(1, 1)
		Mining.hit(state, 10, "sunstone_ore", with)
		expect(Mining.hit(state, 10.3, "sunstone_ore", with).kind).toBe("TooSoon")
		expect(Mining.bagCount(state)).toBe(1)
		-- The refused hit doesn't make the next one wait longer.
		expect(Mining.hit(state, 10.36, "sunstone_ore", with).kind).toBe("Ore")
		expect(Mining.hit(state, 10.76, "sunstone_ore", with).kind).toBe("Ore")
	end)

	it("stops when the backpack is full", function()
		for bag, slots in { 10, 20, 40, 80 } do
			local state = Mining.new(1)
			hits(state, "sunstone_ore", slots, levels(1, bag))
			expect(Mining.bagCount(state)).toBe(slots)
			expect(hits(state, "sunstone_ore", 1, levels(1, bag))[1].kind).toBe("BagFull")
			expect(Mining.bagCount(state)).toBe(slots)
		end
	end)

	it("takes what fits of the last hit", function()
		local state = Mining.new(1)
		local results = hits(state, "sunstone_ore", 5, levels(2, 1))
		expect((results[4] :: any).count).toBe(1)
		expect(results[5].kind).toBe("BagFull")
	end)

	it("gives a burst on a Hyper Vein", function()
		local state = Mining.new(1)
		hits(state, "sunstone_ore", 1, levels(1, 1), true)
		expect(Mining.bagCount(state)).toBe(10)
	end)
end)

describe("hitting a geode", function()
	it("gives a gem every third time, and never a geode", function()
		local state = Mining.new(7)
		local kinds = {}
		for _, hit in hits(state, "geode", 9, levels(3, 2)) do
			table.insert(kinds, if hit.kind == "Crack" then tostring(hit.left) else hit.kind)
		end
		expect(kinds).toEqual({ "2", "1", "Gem", "2", "1", "Gem", "2", "1", "Gem" })
		expect(Mining.bagCount(state)).toBe(3)
		expect(state.bag.geode).toBe(nil)
	end)

	it("doesn't count a hit that finds the backpack full", function()
		local state = Mining.new(7)
		local with = levels(1, 1)
		hits(state, "geode", 2, with)
		hits(state, "sunstone_ore", 10, with)
		expect(hits(state, "geode", 1, with)[1].kind).toBe("BagFull")
		Mining.sell(state)
		expect(hits(state, "geode", 1, with)[1].kind).toBe("Gem")
	end)

	it("gives the same gems for the same seed", function()
		local first, second, other = Mining.new(3), Mining.new(3), Mining.new(4)
		for _, state in { first, second, other } do
			hits(state, "geode", 120, levels(1, 4))
		end
		expect(first.bag).toEqual(second.bag)
		expect(first.bag).never.toEqual(other.bag)
	end)

	it("follows the Geode Cracker's weights", function()
		local state = Mining.new(11)
		local total: { [string]: number } = {}
		for _ = 1, 400 do
			hits(state, "geode", 75, levels(1, 3))
			for item, variants in Mining.sell(state) do
				total[item] = (total[item] or 0) + variants.none
			end
		end
		expect(total.gem_common / 10_000).toBeCloseTo(0.6, 0.02)
		expect(total.gem_uncommon / 10_000).toBeCloseTo(0.25, 0.02)
		expect(total.gem_rare / 10_000).toBeCloseTo(0.1, 0.01)
		expect(total.gem_epic / 10_000).toBeCloseTo(0.04, 0.01)
		expect(total.gem_legendary / 10_000).toBeCloseTo(0.009, 0.005)
	end)
end)

describe("sell", function()
	it("empties the backpack into counts like a belt's", function()
		local state = Mining.new(1)
		hits(state, "sunstone_ore", 4, levels(1, 1))
		hits(state, "prism_ore", 2, levels(1, 1))
		expect(Mining.sell(state)).toEqual({ sunstone_ore = { none = 4 }, prism_ore = { none = 2 } })
		expect(Mining.bagCount(state)).toBe(0)
		expect(Mining.sell(state)).toEqual({})
	end)
end)

describe("Hyper Veins", function()
	local tuning = Content.handTools.hyperVein

	-- Runs the veins once a second, and lists what happens.
	local function run(
		veins: Mining.Veins,
		seconds: number,
		floors: { number }
	): { { at: number, event: Mining.VeinEvent } }
		local list: { { at: number, event: Mining.VeinEvent } } = {}
		for now = 0, seconds do
			local event = Mining.stepVeins(veins, now, floors)
			if event then
				table.insert(list, { at = now, event = event })
			end
		end
		return list
	end

	it("start 240 to 360 seconds apart, and last 60", function()
		for seed = 1, 20 do
			local last = 0
			for index, entry in run(Mining.newVeins(seed, 0), 4_000, { 1 }) do
				if entry.event.kind == "VeinStarted" then
					local gap = entry.at - last
					expect(gap >= tuning.minIntervalSeconds and gap <= tuning.maxIntervalSeconds).toBe(true)
					expect(index % 2).toBe(1)
					last = entry.at
				else
					expect(entry.at - last).toBe(tuning.durationSeconds)
				end
			end
			expect(last > 0).toBe(true)
		end
	end)

	it("only use ore nodes on the floors given", function()
		local items: { [string]: boolean } = {}
		for seed = 1, 60 do
			for _, entry in run(Mining.newVeins(seed, 0), 1_500, { 2 }) do
				expect(entry.event.vein.floor).toBe(2)
				items[entry.event.vein.node.item] = true
			end
		end
		expect(items).toEqual({ sporeglass_ore = true })
	end)

	it("wait while there is nowhere to go", function()
		local veins = Mining.newVeins(1, 0)
		expect(run(veins, 1_000, {})).toEqual({})
		expect(run(veins, 1_000, { 9 })).toEqual({})
		expect(assert(Mining.stepVeins(veins, 1_001, { 1 })).kind).toBe("VeinStarted")
	end)

	it("are the same for the same seed", function()
		expect(run(Mining.newVeins(5, 0), 2_000, { 1, 2, 3 })).toEqual(run(Mining.newVeins(5, 0), 2_000, { 1, 2, 3 }))
	end)

	it("overcharge the drills on the fifth hit only", function()
		local veins = Mining.newVeins(1, 0)
		local vein = run(veins, 2_000, { 1 })[1].event.vein
		local fired = {}
		for hit = 1, 10 do
			if Mining.hitVein(vein) then
				table.insert(fired, hit)
			end
		end
		expect(fired).toEqual({ 5 })
	end)

	it("triple a drill for 400 ticks", function()
		local node = Content.floors[1].nodes[1]
		local world = Sim.new(Content)
		world:addPlot(1, 1)
		world:apply(1, { kind = "Place", typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 2 })
		for z = node.z + 2, Content.core.z - 1 do
			world:apply(1, { kind = "Place", typeId = "belt", floor = 1, x = node.x, z = z, rot = 2 })
		end
		world:step()
		local id = simkit.id(world, node.x, node.z)
		world:apply(1, Mining.overcharge({ id }, world:tick(1)))
		local function made(): number
			simkit.steps(world, 400)
			return simkit.total(world:drainStats(1).produced, node.item)
		end
		expect(made()).toBeCloseTo(60, 1)
		expect(made()).toBeCloseTo(20, 1)
	end)
end)
