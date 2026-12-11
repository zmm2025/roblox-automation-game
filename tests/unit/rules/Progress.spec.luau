--!strict

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local Progress = require("../../../src/shared/rules/Progress")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function kinds(events: { Progress.Event }): { string }
	local list = {}
	for _, event in events do
		table.insert(list, event.kind)
	end
	return list
end

-- Sells some of what the active quest asks for.
local function sell(state: Progress.State, count: number): { Progress.Event }
	local active = assert(Progress.active(state), "there is no quest")
	local item = if active.goal.kind == "sell" then active.goal.item else "gem_common"
	return Progress.applySales(state, { [item] = { none = count } })
end

-- Completes quests until this one is active.
local function reach(layer: number, number: number): Progress.State
	local state = Progress.new()
	for _ = 1, 100 do
		local active = Progress.active(state)
		if active == nil or active.layer == layer and active.number == number then
			return state
		end
		sell(state, active.goal.count)
	end
	error("never got there")
end

describe("a new player", function()
	it("has the first quest and nothing unlocked", function()
		local state = Progress.new()
		local active = assert(Progress.active(state))
		expect(active.layer).toBe(1)
		expect(active.number).toBe(1)
		expect(active.sold).toBe(0)
		expect(Progress.isUnlocked(state, "drill")).toBe(false)
		expect(Progress.isUnlocked(state, "nonsense")).toBe(false)
		expect(Progress.coreCharge(state)).toBe(0)
	end)
end)

describe("applySales", function()
	it("counts what the quest asks for", function()
		local state = Progress.new()
		local events = Progress.applySales(state, { sunstone_ore = { none = 2, shiny = 1 }, geode = { none = 9 } })
		expect(events).toEqual({ { kind = "QuestProgress", layer = 1, quest = 1, sold = 3, count = 5 } })
	end)

	it("says nothing when nothing counts", function()
		local state = Progress.new()
		expect(Progress.applySales(state, { sunstone_bar = { none = 50 } })).toEqual({})
		expect(Progress.applySales(state, {})).toEqual({})
	end)

	it("completes a quest, unlocking what it says", function()
		local state = Progress.new()
		local events = sell(state, 5)
		local expected: { any } = {
			{ kind = "QuestProgress", layer = 1, quest = 1, sold = 5, count = 5 },
			{
				kind = "QuestComplete",
				layer = 1,
				quest = 1,
				sparks = 3,
				unlocks = Content.quests[1][1].unlocks,
			},
		}
		expect(events).toEqual(expected)
		expect(Progress.isUnlocked(state, "drill")).toBe(true)
		expect(Progress.isUnlocked(state, "belt")).toBe(true)
		expect(Progress.isUnlocked(state, "forge")).toBe(false)
	end)

	it("carries nothing into the next quest", function()
		-- The next quest wants the same item.
		local state = Progress.new()
		sell(state, 5_000)
		local active = assert(Progress.active(state))
		expect(active.number).toBe(2)
		expect(active.sold).toBe(0)
	end)

	it("counts any item with the quest's tag", function()
		local state = reach(2, 3)
		Progress.applySales(state, { gem_common = { none = 3 }, gem_secret = { golden = 1 }, geode = { none = 4 } })
		expect(assert(Progress.active(state)).sold).toBe(4)
	end)

	it("breaks through at the end of a layer", function()
		local state = reach(1, 7)
		local events = sell(state, 10_000)
		expect(kinds(events)).toEqual({ "QuestProgress", "QuestComplete", "Breakthrough" })
		expect((events[2] :: any).sparks).toBe(10)
		expect(events[3]).toEqual({ kind = "Breakthrough", layer = 2, cash = Content.tuning.breakthroughCash[2] })
		expect(state.deepest).toBe(2)
		expect(assert(Progress.active(state)).number).toBe(1)
	end)

	it("pays nothing for a layer there is nothing to buy on", function()
		local events = sell(reach(3, 7), 10_000)
		expect(events[3]).toEqual({ kind = "Breakthrough", layer = 4, cash = 0 })
	end)

	it("only counts towards the deepest layer", function()
		local state = reach(2, 1)
		expect(Progress.applySales(state, { sunstone_bar = { none = 100 } })).toEqual({})
	end)

	it("stops after the last quest there is", function()
		local state = reach(99, 1)
		expect(state.deepest).toBe(#Content.quests + 1)
		expect(Progress.active(state)).toBe(nil)
		expect(Progress.applySales(state, { glow_lantern = { none = 100 } })).toEqual({})
		expect(Progress.coreCharge(state)).toBe(0)
	end)

	it("unlocks everything that isn't an outline by then", function()
		local state = reach(99, 1)
		for _, def in Content.buildings do
			expect(Progress.isUnlocked(state, def.id)).toBe(not def.outline)
		end
		expect(state.codexLuck).toBe(true)
	end)
end)

describe("the first Shiny", function()
	it("comes once, when enough of its quest is sold", function()
		local state = reach(1, 3)
		expect(Progress.variantsOpen(state)).toBe(false)
		expect(kinds(sell(state, 4))).toEqual({ "QuestProgress" })
		local events = sell(state, 1)
		expect(kinds(events)).toEqual({ "QuestProgress", "ForceVariant" })
		expect((events[2] :: any).variant).toBe("shiny")
		expect(Progress.variantsOpen(state)).toBe(true)
		expect(kinds(sell(state, 1))).toEqual({ "QuestProgress" })
	end)

	it("comes even if one sale finishes the quest", function()
		expect(kinds(sell(reach(1, 3), 1_000))).toEqual({ "QuestProgress", "ForceVariant", "QuestComplete" })
	end)

	it("doesn't come for other quests", function()
		expect(kinds(sell(reach(1, 2), 6))).toEqual({ "QuestProgress" })
	end)
end)

describe("isUnlocked", function()
	it("needs the building and the tier", function()
		local state = reach(1, 6)
		expect(Progress.isUnlocked(state, "drill", 1)).toBe(true)
		expect(Progress.isUnlocked(state, "drill", 2)).toBe(false)
		sell(state, 1_000)
		expect(Progress.isUnlocked(state, "drill", 2)).toBe(true)
		expect(Progress.isUnlocked(state, "drill", 3)).toBe(false)
	end)

	it("gives everything that goes with belts their tier", function()
		local state = reach(99, 1)
		state.tiers.belt = 2
		for _, id in { "belt", "bridge", "splitter", "lift" } do
			expect(Progress.isUnlocked(state, id, 2)).toBe(true)
			expect(Progress.isUnlocked(state, id, 3)).toBe(false)
		end
		expect(Progress.isUnlocked(state, "sorter", 1)).toBe(false)
	end)

	it("doesn't give a tier of a building that is still locked", function()
		local state = Progress.new()
		state.tiers.belt = 2
		expect(Progress.isUnlocked(state, "belt", 2)).toBe(false)
	end)
end)

describe("isOnSale", function()
	it("goes by what quests have put on sale", function()
		local state = reach(2, 5)
		expect(Progress.isOnSale(state, "core_boost", 2)).toBe(true)
		expect(Progress.isOnSale(state, "core_boost", 16)).toBe(true)
		expect(Progress.isOnSale(state, "belt_speed", 2)).toBe(false)
		sell(state, 10_000)
		expect(Progress.isOnSale(state, "belt_speed", 2)).toBe(true)
		expect(Progress.isOnSale(state, "belt_speed", 3)).toBe(false)
	end)

	it("is true for what no quest puts on sale", function()
		expect(Progress.isOnSale(Progress.new(), "offline_vault", 2)).toBe(true)
		expect(Progress.isOnSale(Progress.new(), "bigger_bag", 3)).toBe(true)
	end)
end)

describe("breakthrough cash", function()
	it("buys two drills and a forge on the new layer", function()
		for layer = 2, #Content.floors do
			local kit: { Prices.Building } = {
				{ typeId = "drill", floor = layer },
				{ typeId = "drill", floor = layer },
				{ typeId = "forge", floor = layer },
			}
			expect((Content.tuning.breakthroughCash :: any)[layer] >= Prices.placeAll(kit, {})).toBe(true)
		end
	end)
end)

describe("coreCharge", function()
	it("fills by the same amount for each quest", function()
		local state = Progress.new()
		local quests = #Content.quests[1]
		for number, quest in Content.quests[1] do
			expect(Progress.coreCharge(state)).toBeCloseTo((number - 1) / quests)
			if number == quests then
				sell(state, quest.goal.count - 1)
				expect(Progress.coreCharge(state) < 1).toBe(true)
			end
			sell(state, quest.goal.count)
		end
		-- It starts again on the next layer.
		expect(Progress.coreCharge(state)).toBe(0)
	end)

	it("fills as the quest under way goes", function()
		local state = Progress.new()
		local goal = Content.quests[1][1].goal.count
		sell(state, 2)
		expect(Progress.coreCharge(state)).toBeCloseTo(2 / goal / #Content.quests[1])
	end)
end)

describe("rewards", function()
	it("pay the Sparks in the content", function()
		expect(Progress.claimSparks("none")).toBe(5)
		expect(Progress.claimSparks("shiny")).toBe(5)
		expect(Progress.claimSparks("voidheart")).toBe(250)
		for _, variant in Content.variants do
			expect(Progress.claimSparks(variant.id) > 0).toBe(true)
		end
	end)

	it("pay a minute's income for a Rush Quest", function()
		expect(Progress.rushReward(12.55)).toEqual({ cash = 753, sparks = 3 })
		expect(Progress.rushReward(0)).toEqual({ cash = 0, sparks = 3 })
	end)
end)
