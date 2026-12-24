--!strict
-- Which of the guide's tips come, and when.

local harness = require("../../harness")
local place = require("../../place")

local Advice = place.load("src/client/guide/Advice")

local describe, it, expect = harness.describe, harness.it, harness.expect

local QUIET = Advice.QUIET_SECONDS

-- A new player with two Drills and a Forge, who may take both to Level 2.
local function facts(changes: { [string]: any }): any
	local built = {}
	Advice.add(built, "drill", 1, 1)
	Advice.add(built, "drill", 1, 1)
	Advice.add(built, "forge", 1, 1)
	local made: { [string]: any } = {
		cash = 0,
		built = built,
		tiers = { drill = 2, forge = 2 },
		levels = { pickaxe_power = 1, core_boost = 1, belt_speed = 1, bigger_bag = 1 },
		tracks = {},
		deepest = 1,
	}
	for key, value in changes do
		made[key] = value
	end
	return made
end

local function keys(wants: { any }): { string }
	local list: { string } = {}
	for _, want in wants do
		table.insert(list, want.key)
	end
	return list
end

local function never(): boolean
	return false
end

describe("The guide's tips", function()
	it("are for what the player can pay for now", function()
		expect(keys(Advice.wants(facts({})))).toEqual({})
		expect(keys(Advice.wants(facts({ cash = 1e6 })))).toEqual({ "upgrade_part_drill", "upgrade_part_forge" })
		expect(keys(Advice.wants(facts({ cash = 1e6, tiers = {} })))).toEqual({})
		expect(keys(Advice.wants(facts({ cash = 100, tiers = {}, tracks = { core_boost = 10 } })))).toEqual({
			"shop_upgrade_core_boost",
		})
		expect(keys(Advice.wants(facts({ cash = 99, tiers = {}, tracks = { core_boost = 10 } })))).toEqual({})
	end)

	it("aren't for what the player has done already", function()
		local built = {}
		Advice.add(built, "drill", 1, 1)
		Advice.add(built, "drill", 1, 2)
		local wants, done = Advice.wants(facts({
			cash = 1e6,
			built = built,
			levels = { core_boost = 2 },
			tracks = { core_boost = 10 },
		}))
		expect(keys(wants)).toEqual({})
		expect(table.find(done, "upgrade_part_drill") ~= nil).toBe(true)
		expect(table.find(done, "shop_upgrade_core_boost") ~= nil).toBe(true)
	end)

	it("don't count the backpack a quest gives as bought", function()
		local _, done = Advice.wants(facts({ levels = { bigger_bag = 2 } }))
		expect(table.find(done, "shop_upgrade_bigger_bag")).toBe(nil)
	end)

	it("say how to go between layers once there are two", function()
		expect(keys(Advice.wants(facts({ deepest = 2 })))).toEqual({ "travel" })
	end)

	it("wait for a quiet moment, and stay up through what comes after", function()
		local state = Advice.new()
		local wants = { { words = "travel", key = "travel" } }
		expect(Advice.pick(state, 0, false, wants, never)).toBe(nil)
		expect(Advice.pick(state, 10, true, wants, never)).toBe(nil)
		expect(Advice.pick(state, 11, false, wants, never)).toBe(nil)
		expect(Advice.pick(state, 12, true, wants, never)).toBe(nil)
		expect(Advice.pick(state, 12 + QUIET, true, wants, never)).toBe(wants[1])
		expect(Advice.pick(state, 13 + QUIET, false, wants, never)).toBe(wants[1])
		expect(Advice.pick(state, 14 + QUIET, false, {}, never)).toBe(nil)
	end)

	it("go on to the next once one is over", function()
		local state = Advice.new()
		local over: { [string]: boolean } = {}
		local function isOver(key: string): boolean
			return over[key] == true
		end
		local wants = Advice.wants(facts({ cash = 1e6 }))
		Advice.pick(state, 0, true, wants, isOver)
		expect(Advice.pick(state, 5, true, wants, isOver).key).toBe("upgrade_part_drill")
		over.upgrade_part_drill = true
		expect(Advice.pick(state, 6, true, wants, isOver).key).toBe("upgrade_part_forge")
		over.upgrade_part_forge = true
		expect(Advice.pick(state, 7, true, wants, isOver)).toBe(nil)
	end)

	it("let a machine that holds a line up go first, at any time", function()
		local state = Advice.new()
		local held = { words = "bottleneck_more", key = "bottleneck_more_forge", name = "forge", anytime = true }
		expect(Advice.pick(state, 0, false, { held }, never)).toBe(held)
	end)
end)
