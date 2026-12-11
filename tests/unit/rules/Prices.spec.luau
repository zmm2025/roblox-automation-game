--!strict

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function forSale(): { { id: string, tiers: number } }
	local list = {}
	for _, def in Content.buildings do
		if not def.outline then
			table.insert(list, { id = def.id, tiers = #def.tiers })
		end
	end
	return list
end

describe("place", function()
	it("costs 15% more for each drill already on the floor, rounded down", function()
		local prices = {}
		for owned = 0, 5 do
			table.insert(prices, Prices.place("drill", 1, owned))
		end
		expect(prices).toEqual({ 10, 11, 13, 15, 17, 20 })
		expect(Prices.place("drill", 2, 0)).toBe(3_400)
		expect(Prices.place("drill", 3, 7)).toBe(53_200)
	end)

	it("costs the same for every machine on a floor", function()
		expect(Prices.place("forge", 1, 0)).toBe(80)
		expect(Prices.place("forge", 1, 40)).toBe(80)
		expect(Prices.place("forge", 3, 40)).toBe(9_000)
		expect(Prices.place("cash_portal", 1, 4)).toBe(Prices.place("cash_portal", 3, 0))
	end)

	it("costs nothing for logistics", function()
		for _, id in { "belt", "bridge", "splitter", "sorter" } do
			expect(Prices.place(id, 2, 500)).toBe(0)
			expect(Prices.upgrade(id, 2, 2)).toBe(0)
		end
	end)

	it("refuses what isn't for sale", function()
		expect(function()
			Prices.place("drill", 7, 0)
		end).toThrow("no price on layer 7")
		expect(function()
			Prices.place("nonsense", 1, 0)
		end).toThrow("no building")
	end)
end)

describe("upgrade", function()
	it("costs 3 times the base price for Mk 2, and 12 times for Mk 3", function()
		expect(Prices.upgrade("drill", 1, 2)).toBe(30)
		expect(Prices.upgrade("drill", 1, 3)).toBe(120)
		expect(Prices.upgrade("drill", 3, 2)).toBe(60_000)
		expect(Prices.upgrade("forge", 2, 3)).toBe(20_400)
		expect(Prices.upgrades("forge", 2, 3)).toBe(25_500)
		expect(Prices.upgrades("forge", 2, 1)).toBe(0)
	end)

	it("costs nothing for a lane, as Belt Speed pays for it", function()
		for _, id in { "belt", "lift", "tube_in", "tube_out" } do
			expect(Prices.upgrades(id, 2, 3)).toBe(0)
			expect(Prices.refund(id, 2, 1, 3)).toBe(Prices.place(id, 2, 0))
		end
	end)

	it("refuses a tier there isn't", function()
		for _, tier in { 1, 4 } do
			expect(function()
				Prices.upgrade("drill", 1, tier)
			end).toThrow("can't be upgraded")
		end
	end)
end)

describe("refund", function()
	it("pays what placing the building again costs, for every type, floor, count and tier", function()
		for _, def in forSale() do
			for floor = 1, #Content.floors do
				for owned = 1, 30 do
					for tier = 1, def.tiers do
						local refund = Prices.refund(def.id, floor, owned, tier)
						local rebuy = Prices.place(def.id, floor, owned - 1) + Prices.upgrades(def.id, floor, tier)
						expect(refund).toBe(rebuy)
					end
				end
			end
		end
	end)

	it("pays all of a batch's price back", function()
		local owned: Prices.Owned = { drill = { [1] = 2, [2] = 1 }, forge = { [1] = 1 } }
		local batch: { Prices.Building } = {
			{ typeId = "drill", floor = 1 },
			{ typeId = "belt", floor = 1 },
			{ typeId = "drill", floor = 1, tier = 2 },
			{ typeId = "drill", floor = 2 },
			{ typeId = "forge", floor = 1 },
		}
		local paid = Prices.placeAll(batch, owned)
		expect(paid).toBe(13 + (15 + 30) + 3_910 + 80)
		for _, building in batch do
			Prices.adjust(owned, building, 1)
		end
		expect(Prices.refundAll(batch, owned)).toBe(paid)
	end)
end)

describe("placeAll", function()
	it("doesn't change the counts it is given", function()
		local owned: Prices.Owned = { drill = { [1] = 1 } }
		Prices.placeAll({ { typeId = "drill", floor = 1 }, { typeId = "forge", floor = 1 } }, owned)
		expect(owned).toEqual({ drill = { [1] = 1 } })
	end)

	it("costs nothing for nothing", function()
		expect(Prices.placeAll({}, {})).toBe(0)
		expect(Prices.refundAll({}, {})).toBe(0)
	end)
end)

describe("move", function()
	it("is free on the same floor", function()
		expect(Prices.move({ typeId = "drill", floor = 1 }, 1, { drill = { [1] = 3 } })).toBe(0)
	end)

	it("charges the difference between floors", function()
		local owned: Prices.Owned = { drill = { [1] = 1, [3] = 2 } }
		local drill: Prices.Building = { typeId = "drill", floor = 1, tier = 2 }
		local there = Prices.move(drill, 3, owned)
		expect(there).toBe(26_450 + 60_000 - 10 - 30)
		Prices.adjust(owned, drill, -1)
		Prices.adjust(owned, { typeId = "drill", floor = 3 }, 1)
		expect(Prices.move({ typeId = "drill", floor = 3, tier = 2 }, 1, owned)).toBe(-there)
	end)
end)

describe("count", function()
	it("counts by type and floor", function()
		local owned = Prices.count({
			{ typeId = "drill", floor = 1 },
			{ typeId = "drill", floor = 1 },
			{ typeId = "drill", floor = 2 },
			{ typeId = "forge", floor = 2 },
		})
		expect(owned).toEqual({ drill = { [1] = 2, [2] = 1 }, forge = { [2] = 1 } })
		expect(Prices.owned(owned, "drill", 1)).toBe(2)
		expect(Prices.owned(owned, "drill", 3)).toBe(0)
		expect(Prices.owned(owned, "cracker", 1)).toBe(0)
	end)
end)

describe("canAfford", function()
	it("takes exactly enough", function()
		expect(Prices.canAfford(10, 10)).toBe(true)
		expect(Prices.canAfford(9, 10)).toBe(false)
		expect(Prices.canAfford(0, 0)).toBe(true)
	end)
end)
