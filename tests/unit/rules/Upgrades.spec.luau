--!strict

local Tracks = require("../../../src/shared/content/Upgrades")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("a new player", function()
	it("has the first level of everything", function()
		local levels = Upgrades.new()
		expect(Upgrades.orePerHit(levels)).toBe(1)
		expect(Upgrades.slots(levels)).toBe(10)
		local permille, hours = Upgrades.vault(levels)
		expect(permille).toBe(500)
		expect(hours).toBe(8)
	end)

	it("has the first level of one that was added after they last played", function()
		expect(Upgrades.slots({})).toBe(10)
		expect(Upgrades.price({}, "pickaxe_power")).toEqual({ currency = "cash", amount = 500 })
	end)
end)

describe("buying", function()
	it("goes up one level at a time, to the top", function()
		for id, track in Tracks do
			local levels = Upgrades.new()
			for level = 2, #track do
				expect(Upgrades.price(levels, id)).toEqual(track[level].price)
				Upgrades.raise(levels, id)
				expect(Upgrades.current(levels, id)).toBe(track[level])
			end
			expect(Upgrades.next(levels, id)).toBe(nil)
			expect(Upgrades.price(levels, id)).toBe(nil)
			expect(Upgrades.canBuy(levels, id, { cash = 1e9, sparks = 1e9 })).toBe(false)
			expect(function()
				Upgrades.raise(levels, id)
			end).toThrow("no next level")
		end
	end)

	it("needs enough of the right currency", function()
		local levels = Upgrades.new()
		expect(Upgrades.canBuy(levels, "pickaxe_power", { cash = 499, sparks = 1_000 })).toBe(false)
		expect(Upgrades.canBuy(levels, "pickaxe_power", { cash = 500, sparks = 0 })).toBe(true)
		expect(Upgrades.canBuy(levels, "offline_vault", { cash = 1e9, sparks = 49 })).toBe(false)
		expect(Upgrades.canBuy(levels, "offline_vault", { cash = 0, sparks = 50 })).toBe(true)
		expect(Upgrades.canBuy(levels, "nonsense", { cash = 1e9, sparks = 1e9 })).toBe(false)
	end)

	it("isn't possible for a level that a quest gives", function()
		expect(Upgrades.canBuy(Upgrades.new(), "bigger_bag", { cash = 1e9, sparks = 1e9 })).toBe(false)
	end)
end)

describe("grant", function()
	it("gives what a quest unlocks", function()
		local levels = Upgrades.new()
		Upgrades.grant(levels, { kind = "upgrade", id = "bigger_bag", level = 2 })
		expect(Upgrades.slots(levels)).toBe(20)
	end)

	it("never lowers a level, and ignores everything else", function()
		local levels = Upgrades.new()
		levels.bigger_bag = 3
		Upgrades.grant(levels, { kind = "upgrade", id = "bigger_bag", level = 2 })
		Upgrades.grant(levels, { kind = "building", id = "drill" })
		expect(levels.bigger_bag).toBe(3)
	end)
end)

describe("resets", function()
	it("is true for what cash buys", function()
		expect(Upgrades.resets("pickaxe_power")).toBe(true)
		expect(Upgrades.resets("bigger_bag")).toBe(true)
		expect(Upgrades.resets("offline_vault")).toBe(false)
	end)
end)
