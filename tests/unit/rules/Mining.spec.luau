--!strict

local Content = require("../../../src/shared/content/Content")
local Mining = require("../../../src/shared/rules/Mining")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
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
		for level, count in { 1, 2, 4, 8, 16, 24, 32, 36 } do
			local state = Mining.new(1)
			Mining.hit(state, 0, "prism_ore", levels(level, 8))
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
		for bag, slots in { 10, 20, 40, 80, 160, 320, 640, 1280 } do
			local state = Mining.new(1)
			hits(state, "sunstone_ore", slots, levels(1, bag))
			expect(Mining.bagCount(state)).toBe(slots)
			expect(hits(state, "sunstone_ore", 1, levels(1, bag))[1].kind).toBe("BagFull")
			expect(Mining.bagCount(state)).toBe(slots)
		end
	end)

	it("takes what fits of the last hit", function()
		local state = Mining.new(1)
		local results = hits(state, "sunstone_ore", 4, levels(3, 1))
		expect((results[3] :: any).count).toBe(2)
		expect(results[4].kind).toBe("BagFull")
	end)

	it("gives three times as much on a Hyper Vein", function()
		for level, count in { 3, 6, 12, 24, 48 } do
			local state = Mining.new(1)
			hits(state, "sunstone_ore", 1, levels(level, 6), true)
			expect(Mining.bagCount(state)).toBe(count)
		end
	end)
end)

describe("hitting a mixed vein", function()
	local CYCLE = { "voltite_ore", "voltite_ore", "voltite_ore", "bolt_crystal" }

	-- What each of some hits gives.
	local function gives(state: Mining.State, count: number, with: Upgrades.Levels, vein: boolean?): { string }
		local results = {}
		local now = state.hitAt or 0
		for _ = 1, count do
			now += 1
			local hit = Mining.hit(state, now, "voltite_ore", with, vein, CYCLE)
			table.insert(results, if hit.kind == "Ore" then `{hit.count} {hit.item}` else hit.kind)
		end
		return results
	end

	it("gives Bolt Crystals every fourth time", function()
		local state = Mining.new(1)
		expect(gives(state, 9, levels(1, 1))).toEqual({
			"1 voltite_ore",
			"1 voltite_ore",
			"1 voltite_ore",
			"1 bolt_crystal",
			"1 voltite_ore",
			"1 voltite_ore",
			"1 voltite_ore",
			"1 bolt_crystal",
			"1 voltite_ore",
		})
		expect(state.bag).toEqual({ voltite_ore = 7, bolt_crystal = 2 })
	end)

	it("gives as many Bolt Crystals as it does ore", function()
		expect(gives(Mining.new(1), 4, levels(3, 8))).toEqual({
			"4 voltite_ore",
			"4 voltite_ore",
			"4 voltite_ore",
			"4 bolt_crystal",
		})
		expect(gives(Mining.new(1), 4, levels(1, 8), true)[4]).toBe("3 bolt_crystal")
	end)

	it("doesn't count a hit that finds the backpack full", function()
		local state = Mining.new(1)
		expect(gives(state, 4, levels(3, 1))).toEqual({ "4 voltite_ore", "4 voltite_ore", "2 voltite_ore", "BagFull" })
		Mining.sell(state)
		expect(gives(state, 1, levels(3, 1))).toEqual({ "4 bolt_crystal" })
	end)

	it("is how the game's own are laid out", function()
		local count = 0
		for _, floor in Content.floors do
			for _, node in floor.nodes do
				if node.cycle then
					count += 1
					expect(node.cycle).toEqual(CYCLE)
				end
			end
		end
		expect(count > 0).toBe(true)
	end)
end)

describe("hitting a geode", function()
	it("gives a gem every sixth time, and never a geode", function()
		local state = Mining.new(7)
		local kinds = {}
		for _, hit in hits(state, "geode", 12, levels(3, 2)) do
			table.insert(kinds, if hit.kind == "Crack" then tostring(hit.left) else hit.kind)
		end
		expect(kinds).toEqual({ "5", "4", "3", "2", "1", "Gem", "5", "4", "3", "2", "1", "Gem" })
		expect(Mining.bagCount(state)).toBe(2)
		expect(state.bag.geode).toBe(nil)
	end)

	it("doesn't count a hit that finds the backpack full", function()
		local state = Mining.new(7)
		local with = levels(1, 1)
		hits(state, "geode", 5, with)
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

	it("holds only the three commonest gems until a quest unlocks the rest", function()
		local state = Mining.new(11)
		local total: { [string]: number } = {}
		for _ = 1, 50 do
			hits(state, "geode", 240, levels(1, 3))
			for item, variants in Mining.sell(state) do
				total[item] = (total[item] or 0) + variants.none
			end
		end
		expect(total.gem_common / 2_000).toBeCloseTo(0.63, 0.03)
		expect(total.gem_uncommon / 2_000).toBeCloseTo(0.265, 0.03)
		expect(total.gem_rare / 2_000).toBeCloseTo(0.105, 0.02)
		expect(total.gem_epic).toBe(nil)
		expect((Mining.gem(state) :: any).item ~= "gem_secret").toBe(true)
	end)

	it("follows the Geode Cracker's weights", function()
		local state = Mining.new(11)
		state.recipes = { crack_geode_rare = true }
		local total: { [string]: number } = {}
		for _ = 1, 250 do
			hits(state, "geode", 240, levels(1, 3))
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

	it("wait while a server event is on, and come a while after", function()
		local veins = Mining.newVeins(1, 0)
		local due = veins.nextAt
		expect(Mining.stepVeins(veins, due, { 1 }, nil, true)).toBe(nil)
		expect(veins.nextAt).toBe(due + Content.handTools.hyperVein.waitSeconds)
		expect(Mining.stepVeins(veins, due + 1, { 1 })).toBe(nil)
		expect(assert(Mining.stepVeins(veins, veins.nextAt, { 1 })).kind).toBe("VeinStarted")
	end)

	it("don't keep coming on the same node, or after the same wait", function()
		local veins = Mining.newVeins(5, 0)
		local nodes: { [any]: boolean }, waits: { [number]: boolean } = {}, {}
		local distinctNodes, distinctWaits, before = 0, 0, veins.nextAt
		for _ = 1, 12 do
			local now = veins.nextAt
			local started = Mining.stepVeins(veins, now, { 1 }) :: any
			local wait = veins.nextAt - now
			if not nodes[started.vein.node] then
				nodes[started.vein.node] = true
				distinctNodes += 1
			end
			if not waits[wait] then
				waits[wait] = true
				distinctWaits += 1
			end
			Mining.stepVeins(veins, started.vein.endsAt, { 1 })
			expect(veins.nextAt > before).toBe(true)
			before = veins.nextAt
		end
		expect(distinctNodes >= 3).toBe(true)
		expect(distinctWaits >= 6).toBe(true)
	end)

	it("are the same for the same seed", function()
		expect(run(Mining.newVeins(5, 0), 2_000, { 1, 2, 3 })).toEqual(run(Mining.newVeins(5, 0), 2_000, { 1, 2, 3 }))
	end)

	it("come twice as often at twice the rate", function()
		local function starts(rate: number?): number
			local veins = Mining.newVeins(3, 0)
			local count = 0
			for now = 1, 20_000 do
				local event = Mining.stepVeins(veins, now, { 1 }, rate)
				if event and event.kind == "VeinStarted" then
					count += 1
				end
			end
			return count
		end
		local usual = starts()
		expect(starts(1)).toBe(usual)
		expect(math.abs(starts(2) - 2 * usual) <= usual / 10).toBe(true)
	end)

	it("overcharge the floor on the fifth hit only", function()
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

	-- Drills and forges on two floors, and a floor's buildings as Mining.overcharge takes them.
	local function factory(): (Sim.World, { Types.BuildingInfo })
		local world = Sim.new(Content)
		world:addPlot(1, 1)
		world:apply(1, { kind = "UnlockFloor", floor = 2 })
		local layout: { Types.LayoutBuilding } = {
			simkit.put("drill", 11, 17, 2),
			simkit.put("belt", 11, 19, 2),
			simkit.put("belt", 11, 20, 2),
			simkit.put("belt", 11, 21, 2),
			simkit.put("forge", 4, 4, 2),
			simkit.put("drill", 8, 12, 2, { floor = 2 }),
			simkit.put("forge", 4, 4, 2, { floor = 2 }),
		}
		world:apply(1, { kind = "LoadLayout", buildings = layout })
		world:step()
		local buildings = {}
		world:forEachBuilding(1, function(building)
			table.insert(buildings, building)
		end)
		expect(#buildings).toBe(#layout)
		return world, buildings
	end

	it("overcharge the drills and machines on their floor", function()
		local world, buildings = factory()
		local ids = { [simkit.id(world, 11, 17)] = true, [simkit.id(world, 4, 4)] = true }
		local command: any = Mining.overcharge(buildings, 1, 100)
		expect(command.kind).toBe("Boost")
		expect(command.permille).toBe(3_000)
		expect(command.untilTick).toBe(100 + Content.handTools.hyperVein.overchargeSeconds * 10)
		expect(#command.buildingIds).toBe(2)
		for _, id in command.buildingIds do
			expect(ids[id]).toBe(true)
		end
	end)

	it("triple a drill for as long as the overcharge lasts", function()
		local world, buildings = factory()
		local item = Content.floors[1].nodes[1].item
		world:apply(1, Mining.overcharge(buildings, 1, world:tick(1)))
		local function made(ticks: number): number
			simkit.steps(world, ticks)
			return simkit.total(world:drainStats(1).produced, item)
		end
		-- The drill makes 20 in 400 ticks.
		local ticks = Content.handTools.hyperVein.overchargeSeconds * 10
		expect(made(ticks)).toBeCloseTo(3 * 20 * ticks / 400, 1)
		expect(made(400)).toBeCloseTo(20, 1)
	end)
end)
