--!strict
-- The edges of the pickaxe, the backpack and Hyper Veins: what Mining.spec doesn't reach.

local Content = require("../../../src/shared/content/Content")
local Mining = require("../../../src/shared/rules/Mining")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local PICKAXE = Content.handTools.pickaxe
local VEIN = Content.handTools.hyperVein

local function levels(pickaxe: number, bag: number): Upgrades.Levels
	return { pickaxe_power = pickaxe, bigger_bag = bag, offline_vault = 1 }
end

describe("geodeRecipe", function()
	local recipes = Content.handTools.geode.recipes

	it("is the last recipe when nothing is unlocked", function()
		expect(Mining.geodeRecipe(nil)).toBe(recipes[#recipes])
		expect(Mining.geodeRecipe({})).toBe(recipes[#recipes])
	end)

	it("is the first unlocked one in the list", function()
		expect(Mining.geodeRecipe({ [recipes[1]] = true })).toBe(recipes[1])
		expect(Mining.geodeRecipe({ [recipes[1]] = true, [recipes[#recipes]] = true })).toBe(recipes[1])
	end)

	it("ignores unlocked recipes that aren't a geode's", function()
		expect(Mining.geodeRecipe({ forge_sunstone_bar = true })).toBe(recipes[#recipes])
	end)

	it("ignores one that is listed as locked", function()
		expect(Mining.geodeRecipe({ [recipes[1]] = false })).toBe(recipes[#recipes])
	end)
end)

describe("swing", function()
	it("always swings the first time", function()
		local state = Mining.new(1)
		expect(Mining.swing(state, 0)).toBe(true)
		expect(state.hitAt).toBe(0)
	end)

	it("swings again exactly when the cooldown less the tolerance is over, and not a moment before", function()
		local state = Mining.new(1)
		Mining.swing(state, 100)
		local ready = 100 + PICKAXE.cooldownSeconds - PICKAXE.toleranceSeconds
		expect(Mining.swing(state, ready - 0.001)).toBe(false)
		expect(state.hitAt).toBe(100)
		expect(Mining.swing(state, ready)).toBe(true)
		expect(state.hitAt).toBe(ready)
	end)

	it("doesn't count a swing that is too soon", function()
		local state = Mining.new(1)
		Mining.swing(state, 10)
		Mining.swing(state, 10.1)
		Mining.swing(state, 10.2)
		expect(state.hitAt).toBe(10)
	end)

	it("won't swing on a clock that has gone back", function()
		local state = Mining.new(1)
		Mining.swing(state, 50)
		expect(Mining.swing(state, 49)).toBe(false)
	end)
end)

describe("room", function()
	it("is the whole bag when it is empty", function()
		local state = Mining.new(1)
		expect(Mining.room(state, levels(1, 1))).toBe(Upgrades.slots(levels(1, 1)))
	end)

	it("counts every item in the bag", function()
		local state = Mining.new(1)
		state.bag = { sunstone_ore = 3, gem_rare = 2 }
		expect(Mining.room(state, levels(1, 1))).toBe(Upgrades.slots(levels(1, 1)) - 5)
	end)

	it("is 0 when the bag is full, and never less", function()
		local state = Mining.new(1)
		local slots = Upgrades.slots(levels(1, 1))
		state.bag = { sunstone_ore = slots }
		expect(Mining.room(state, levels(1, 1))).toBe(0)
		-- A gem from a prize goes in even when the bag is full.
		state.bag.gem_common = 4
		expect(Mining.room(state, levels(1, 1))).toBe(0)
	end)

	it("grows with Bigger Bag", function()
		local state = Mining.new(1)
		expect(Mining.room(state, levels(1, 3)) > Mining.room(state, levels(1, 2))).toBe(true)
	end)
end)

describe("give", function()
	it("puts it all in when it fits", function()
		local state = Mining.new(1)
		expect(Mining.give(state, "sunstone_ore", 3, levels(1, 1))).toEqual({
			kind = "Ore",
			item = "sunstone_ore",
			count = 3,
		})
		expect(state.bag.sunstone_ore).toBe(3)
	end)

	it("adds to what is there", function()
		local state = Mining.new(1)
		Mining.give(state, "sunstone_ore", 2, levels(1, 1))
		Mining.give(state, "sunstone_ore", 2, levels(1, 1))
		expect(state.bag.sunstone_ore).toBe(4)
	end)

	it("fills the last slot exactly", function()
		local state = Mining.new(1)
		local slots = Upgrades.slots(levels(1, 1))
		state.bag = { prism_ore = slots - 1 }
		expect(Mining.give(state, "sunstone_ore", 1, levels(1, 1)).kind).toBe("Ore")
		expect(Mining.room(state, levels(1, 1))).toBe(0)
	end)

	it("takes what fits, one past the room", function()
		local state = Mining.new(1)
		local slots = Upgrades.slots(levels(1, 1))
		state.bag = { prism_ore = slots - 2 }
		expect((Mining.give(state, "sunstone_ore", 3, levels(1, 1)) :: any).count).toBe(2)
	end)

	it("is BagFull with no room, and changes nothing", function()
		local state = Mining.new(1)
		local slots = Upgrades.slots(levels(1, 1))
		state.bag = { prism_ore = slots }
		expect(Mining.give(state, "sunstone_ore", 1, levels(1, 1))).toEqual({ kind = "BagFull" })
		expect(state.bag.sunstone_ore).toBe(nil)
	end)

	it("is BagFull for nothing at all", function()
		local state = Mining.new(1)
		expect(Mining.give(state, "sunstone_ore", 0, levels(1, 1)).kind).toBe("BagFull")
		expect(state.bag.sunstone_ore).toBe(nil)
	end)
end)

describe("gem", function()
	it("doesn't go in the bag unless asked", function()
		local state = Mining.new(7)
		local hit = Mining.gem(state)
		expect(hit.kind).toBe("Gem")
		expect((next(state.bag))).toBe(nil)
		expect(state.gems).toBe(1)
	end)

	it("goes in the bag when asked, even a full one", function()
		local state = Mining.new(7)
		local slots = Upgrades.slots(levels(1, 1))
		state.bag = { prism_ore = slots }
		local hit = Mining.gem(state, true) :: any
		expect(state.bag[hit.item]).toBe(1)
	end)

	it("doesn't follow the gems of geode nodes", function()
		local fromNode, fromPrize = Mining.new(3), Mining.new(3)
		local same = 0
		for _ = 1, 60 do
			local a = Mining.hit(fromNode, (fromNode.hitAt or 0) + 1, "geode", levels(1, 8)) :: any
			if a.kind == "Gem" then
				local b = Mining.gem(fromPrize) :: any
				if a.item == b.item then
					same += 1
				end
			end
		end
		-- Ten gems each: the two rolls aren't the same list.
		expect(same < 10).toBe(true)
	end)
end)

describe("stepVeins", function()
	it("does nothing before the first is due", function()
		local veins = Mining.newVeins(1, 0)
		expect(Mining.stepVeins(veins, veins.nextAt - 1, { 1 })).toBe(nil)
		expect(veins.count).toBe(0)
	end)

	it("starts one exactly when it is due", function()
		local veins = Mining.newVeins(1, 0)
		local event = Mining.stepVeins(veins, veins.nextAt, { 1 })
		expect(event and event.kind).toBe("VeinStarted")
	end)

	it("ends one exactly when its time is up, and not a second before", function()
		local veins = Mining.newVeins(1, 0)
		local start = veins.nextAt
		Mining.stepVeins(veins, start, { 1 })
		expect(Mining.stepVeins(veins, start + VEIN.durationSeconds - 1, { 1 })).toBe(nil)
		local event = Mining.stepVeins(veins, start + VEIN.durationSeconds, { 1 })
		expect(event and event.kind).toBe("VeinEnded")
		expect(veins.active).toBe(nil)
	end)

	it("waits with no floors at all, and tries again each step", function()
		local veins = Mining.newVeins(1, 0)
		expect(Mining.stepVeins(veins, veins.nextAt, {})).toBe(nil)
		expect(veins.count).toBe(0)
		local event = Mining.stepVeins(veins, veins.nextAt + 1, { 1 })
		expect(event and event.kind).toBe("VeinStarted")
	end)

	it("skips a floor that isn't in the game", function()
		local veins = Mining.newVeins(1, 0)
		expect(Mining.stepVeins(veins, veins.nextAt, { 0, #Content.floors + 1 })).toBe(nil)
		local event = Mining.stepVeins(veins, veins.nextAt, { #Content.floors + 1, 2 }) :: any
		expect(event.vein.floor).toBe(2)
	end)

	it("only ever picks an ore rock, never a geode one", function()
		for seed = 1, 40 do
			local veins = Mining.newVeins(seed, 0)
			local event = Mining.stepVeins(veins, veins.nextAt, { 2 }) :: any
			expect(event.vein.node.item ~= "geode").toBe(true)
		end
	end)

	it("keeps a busy wait from piling up: each one waits the same", function()
		local veins = Mining.newVeins(1, 0)
		local due = veins.nextAt
		Mining.stepVeins(veins, due, { 1 }, nil, true)
		expect(veins.nextAt).toBe(due + VEIN.waitSeconds)
		Mining.stepVeins(veins, veins.nextAt, { 1 }, nil, true)
		expect(veins.nextAt).toBe(due + 2 * VEIN.waitSeconds)
	end)
end)

describe("hitVein", function()
	it("overcharges on exactly the hit it takes, and on no other", function()
		local vein: Mining.Vein = { floor = 1, node = Content.floors[1].nodes[1], endsAt = 60, hits = 0 }
		local overcharged = {}
		for hit = 1, VEIN.hitsToOvercharge + 3 do
			if Mining.hitVein(vein) then
				table.insert(overcharged, hit)
			end
		end
		expect(overcharged).toEqual({ VEIN.hitsToOvercharge })
	end)
end)

describe("overcharge", function()
	it("boosts nothing on a floor with no drills or machines", function()
		local command = Mining.overcharge({
			{ id = 1, typeId = "belt", floor = 1, tier = 1 } :: any,
			{ id = 2, typeId = "drill", floor = 2, tier = 1 } :: any,
		}, 1, 0) :: any
		expect(command.buildingIds).toEqual({})
	end)

	it("lasts from the plot's tick", function()
		local command = Mining.overcharge({}, 1, 500) :: any
		expect(command.untilTick).toBe(500 + VEIN.overchargeSeconds * 10)
	end)
end)
