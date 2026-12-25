--!strict

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local Progress = require("../../../src/shared/rules/Progress")
local Upgrades = require("../../../src/shared/content/Upgrades")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function kinds(events: { Progress.Event }): { string }
	local list = {}
	for _, event in events do
		table.insert(list, event.kind)
	end
	return list
end

-- Sells some of what the active quest asks for, or for a `have` goal, builds that many more of what it asks for.
local function sell(state: Progress.State, count: number): { Progress.Event }
	local active = assert(Progress.active(state), "there is no quest")
	if active.goal.kind == "have" then
		return Progress.applyHave(state, math.min(active.sold + count, active.goal.count))
	end
	local item = if active.goal.kind == "sell" then active.goal.item else "gem_common"
	return Progress.applySales(state, { [item] = { none = count } })
end

-- The number of the last quest on a layer.
local function lastOf(layer: number): number
	return #Content.quests[layer]
end

-- A quest's number on a layer, found by what its goal asks for.
local function numberOf(layer: number, find: (goal: any) -> boolean): number
	for number, quest in Content.quests[layer] do
		if find(quest.goal) then
			return number
		end
	end
	error("no such quest")
end

-- Sells what is left of the active quest, claims it, and breaks through if that opened a layer: what a player does.
-- Returns everything that happened.
local function finish(state: Progress.State): { Progress.Event }
	local events: { Progress.Event } = {}
	local function add(more: { Progress.Event })
		table.move(more, 1, #more, #events + 1, events)
	end
	add(sell(state, 100_000))
	add(Progress.claim(state))
	add(Progress.breakThrough(state))
	return events
end

-- Completes quests until this one is active. Every layer is open, as if there had been a Recore.
local function reach(layer: number, number: number, recores: number?): Progress.State
	local state = Progress.new()
	state.recores = recores or 1
	for _ = 1, 200 do
		local active = Progress.active(state)
		if active == nil or active.layer == layer and active.number == number then
			return state
		end
		finish(state)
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

	it("meets a quest's target, and waits for a claim", function()
		local state = Progress.new()
		local events = sell(state, 5)
		expect(events).toEqual({
			{ kind = "QuestProgress", layer = 1, quest = 1, sold = 5, count = 5 },
			{ kind = "QuestMet", layer = 1, quest = 1 },
		} :: { any })
		local active = assert(Progress.active(state))
		expect(active.number).toBe(1)
		expect(active.met).toBe(true)
		expect(Progress.isUnlocked(state, "drill")).toBe(false)
	end)

	it("counts nothing more until the quest is claimed", function()
		local state = Progress.new()
		sell(state, 5)
		expect(sell(state, 50)).toEqual({})
		expect(assert(Progress.active(state)).sold).toBe(5)
	end)

	it("completes a quest when it is claimed, unlocking what it says", function()
		local state = Progress.new()
		sell(state, 5)
		local events = Progress.claim(state)
		local expected: { any } = {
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
		local active = assert(Progress.active(state))
		expect(active.number).toBe(2)
		expect(active.met).toBe(false)
	end)

	it("refuses a claim before the target is met, and a second claim", function()
		local state = Progress.new()
		expect(Progress.claim(state)).toEqual({})
		sell(state, 4)
		expect(Progress.claim(state)).toEqual({})
		expect(assert(Progress.active(state)).number).toBe(1)
		expect(Progress.isUnlocked(state, "drill")).toBe(false)
		sell(state, 1)
		expect(#Progress.claim(state)).toBe(1)
		expect(Progress.claim(state)).toEqual({})
		expect(assert(Progress.active(state)).number).toBe(2)
	end)

	it("doesn't count what the player carries to the Core for a goal that wants it from a belt", function()
		local state = reach(1, 2)
		local goal = assert(Progress.active(state)).goal :: any
		expect(goal.by).toBe("belt")
		expect(Progress.applySales(state, { [goal.item] = { none = 5 } }, true)).toEqual({})
		expect(Progress.counts(goal, goal.item, true)).toBe(false)
		expect(Progress.counts(goal, goal.item, false)).toBe(true)
		local events = Progress.applySales(state, { [goal.item] = { none = 5 } }, false)
		expect(events).toEqual({ { kind = "QuestProgress", layer = 1, quest = 2, sold = 5, count = goal.count } })
	end)

	it("counts what the player carries for it after a Recore", function()
		local state = reach(1, 2)
		state.cleared = 4
		local goal = assert(Progress.active(state)).goal :: any
		expect(goal.by).toBe(nil)
		expect(#Progress.applySales(state, { [goal.item] = { none = 1 } }, true)).toBe(1)
	end)

	it("counts what the player carries for any other goal", function()
		local state = Progress.new()
		expect(#Progress.applySales(state, { sunstone_ore = { none = 2 } }, true)).toBe(1)
		expect(assert(Progress.active(state)).sold).toBe(2)
	end)

	it("carries nothing into the next quest", function()
		-- The next quest wants the same item.
		local state = Progress.new()
		sell(state, 5_000)
		Progress.claim(state)
		local active = assert(Progress.active(state))
		expect(active.number).toBe(2)
		expect(active.sold).toBe(0)
	end)

	it("starts the next quest counting at the claim", function()
		local state = Progress.new()
		sell(state, 5)
		-- Sold while the quest waited to be claimed: it doesn't count for the next.
		sell(state, 6)
		Progress.claim(state)
		expect(assert(Progress.active(state)).sold).toBe(0)
		sell(state, 2)
		expect(assert(Progress.active(state)).sold).toBe(2)
	end)

	it("counts any item with the quest's tag", function()
		local state = reach(
			2,
			numberOf(2, function(goal)
				return goal.kind == "sellTag"
			end)
		)
		Progress.applySales(state, { gem_common = { none = 3 }, gem_secret = { golden = 1 }, geode = { none = 4 } })
		expect(assert(Progress.active(state)).sold).toBe(4)
	end)

	it("makes the next layer ready at the end of a layer, without going there", function()
		local state = reach(1, lastOf(1))
		expect(kinds(sell(state, 10_000))).toEqual({ "QuestProgress", "QuestMet" })
		expect(Progress.readyLayer(state)).toBe(nil)
		local events = Progress.claim(state)
		expect(kinds(events)).toEqual({ "QuestComplete", "BreakthroughReady" })
		expect((events[1] :: any).sparks).toBe(10)
		expect(events[2]).toEqual({ kind = "BreakthroughReady", layer = 2 })
		expect(state.deepest).toBe(1)
		expect(Progress.readyLayer(state)).toBe(2)
		expect(Progress.active(state)).toBe(nil)
		expect(Progress.coreCharge(state)).toBe(1)
		-- Selling more changes nothing while it waits.
		expect(Progress.applySales(state, { sunstone_bar = { none = 100 } })).toEqual({})
		expect(state.deepest).toBe(1)
	end)

	it("breaks through when the player chooses to", function()
		local state = reach(1, lastOf(1))
		sell(state, 10_000)
		Progress.claim(state)
		local events = Progress.breakThrough(state)
		expect(events).toEqual({
			{ kind = "Breakthrough", layer = 2, cash = Content.tuning.breakthroughCash[2] },
		} :: { any })
		expect(state.deepest).toBe(2)
		expect(Progress.readyLayer(state)).toBe(nil)
		expect(assert(Progress.active(state)).number).toBe(1)
		expect(Progress.breakThrough(state)).toEqual({})
		expect(state.deepest).toBe(2)
	end)

	it("refuses to break through while no layer is ready", function()
		local state = Progress.new()
		expect(Progress.breakThrough(state)).toEqual({})
		state = reach(1, lastOf(1))
		expect(Progress.breakThrough(state)).toEqual({})
		sell(state, 10_000)
		-- Met, but not claimed.
		expect(Progress.breakThrough(state)).toEqual({})
		expect(state.deepest).toBe(1)
	end)

	it("offers a Recore in place of a layer that needs one", function()
		local state = reach(4, lastOf(4), 0)
		expect((assert(Progress.active(state)).unlocks :: any)[1].kind).toBe("recore")
		local events = finish(state)
		local last = events[#events] :: any
		expect(events[#events - 1].kind).toBe("QuestMet")
		expect(last.kind).toBe("QuestComplete")
		expect(last.unlocks).toEqual({ { kind = "recore" } })
		expect(Progress.readyLayer(state)).toBe(nil)
		expect(state.deepest).toBe(4)
		expect(Progress.isLayerDone(state, 4)).toBe(true)
		expect(Progress.coreCharge(state)).toBe(1)
	end)

	it("opens that layer after one", function()
		local state = reach(4, lastOf(4), 1)
		expect((assert(Progress.active(state)).unlocks :: any)[1].kind).toBe("breakthrough")
		sell(state, 100_000)
		Progress.claim(state)
		expect(state.deepest).toBe(4)
		expect(Progress.readyLayer(state)).toBe(5)
		Progress.breakThrough(state)
		expect(state.deepest).toBe(5)
	end)

	it("asks for less on the layers cleared before a Recore", function()
		local state = reach(1, 2)
		state.cleared = 4
		local full = Content.quests[1][2].goal.count
		local permille = Content.tuning.recore.questPermille
		expect(assert(Progress.active(state)).goal.count).toBe(math.ceil(full * permille / 1000))
		-- The content isn't changed.
		expect(Content.quests[1][2].goal.count).toBe(full)
		state = reach(5, 1)
		state.cleared = 4
		expect(assert(Progress.active(state)).goal).toEqual(Content.quests[5][1].goal)
	end)

	it("ends with the finale", function()
		local state = reach(6, lastOf(6))
		expect(state.beacon).toBe(0)
		local events = finish(state)
		local count = #events
		expect(events[count - 1].kind).toBe("QuestComplete")
		expect(events[count]).toEqual({ kind = "Finale", sparks = Content.tuning.sparks.finale, beacon = 1 })
		expect(state.beacon).toBe(1)
		expect(Progress.readyLayer(state)).toBe(nil)

		-- Doing it again pays nothing more, and leaves the Beacon as it was.
		for beacon = 1, 3 do
			state.beacon = beacon
			state.layers[6] = { quest = lastOf(6), sold = 0 }
			events = finish(state)
			expect(events[#events]).toEqual({ kind = "Finale", sparks = 0, beacon = beacon })
		end
	end)

	it("lets the Collection add to luck once layer 2 says so, and not before", function()
		local quest = 0
		for number, one in Content.quests[2] do
			for _, entry in one.unlocks do
				if entry.kind == "codexLuck" then
					quest = number
				end
			end
		end
		expect(quest > 0).toBe(true)
		expect(Progress.new().codexLuck).toBe(false)
		expect(reach(2, quest).codexLuck).toBe(false)
		expect(reach(2, quest + 1).codexLuck).toBe(true)
	end)

	it("unlocks recipes and more Hyper Veins", function()
		local state = reach(5, 3)
		expect(state.recipes).toEqual({ boost_sun_prism = true, crack_geode_rare = true, boost_volt_coil = true })
		local commands = Progress.recipeCommands(state)
		expect(#commands).toBe(3)
		expect(reach(3, 5).recipes).toEqual({})
		expect(reach(3, 6).recipes).toEqual({ boost_sun_prism = true })
		expect(reach(3, 7).recipes).toEqual({ boost_sun_prism = true, crack_geode_rare = true })
		expect(state.veinRate).toBe(1)
		expect(reach(6, 5).veinRate).toBe(2)
	end)

	it("only counts towards the deepest layer", function()
		local state = reach(2, 1)
		expect(Progress.applySales(state, { sunstone_bar = { none = 100 } })).toEqual({})
	end)

	it("stops after the last quest there is", function()
		local state = reach(99, 1)
		expect(state.deepest).toBe(#Content.quests)
		expect(Progress.active(state)).toBe(nil)
		expect(Progress.applySales(state, { glow_lantern = { none = 100 } })).toEqual({})
		expect(Progress.coreCharge(state)).toBe(1)
	end)

	it("unlocks everything by then", function()
		local state = reach(99, 1)
		for _, def in Content.buildings do
			local top = if def.tiersWith then 1 else #def.tiers
			expect(Progress.isUnlocked(state, def.id, if def.kind == "belt" then 1 else top)).toBe(true)
		end
		for id, levels in Upgrades do
			expect(Progress.isOnSale(state, id, #levels)).toBe(true)
		end
		expect(state.codexLuck).toBe(true)
	end)
end)

describe("a have goal", function()
	local function haveQuest(): (Progress.State, any)
		local number = numberOf(1, function(goal)
			return goal.kind == "have" and goal.tier == nil
		end)
		local state = reach(1, number)
		return state, assert(Progress.active(state)).goal
	end

	it("counts the buildings of its kind, at its tier or higher", function()
		local goal = { kind = "have", id = "forge", count = 2, tier = 2 } :: any
		local standing = {
			{ typeId = "forge", tier = 1 },
			{ typeId = "forge", tier = 2 },
			{ typeId = "forge", tier = 3 },
			{ typeId = "drill", tier = 3 },
		}
		expect(Progress.countHave(goal, standing)).toBe(2)
		expect(Progress.countHave({ kind = "have", id = "forge", count = 2 } :: any, standing)).toBe(3)
		expect(Progress.countHave({ kind = "sell", item = "forge", count = 2 } :: any, standing)).toBe(0)
	end)

	it("goes by what stands now, up and down, until it is met", function()
		local state, goal = haveQuest()
		expect(Progress.haveGoal(state)).toEqual(goal)
		expect(Progress.applySales(state, { sunstone_bar = { none = 999 } })).toEqual({})
		expect(Progress.applyHave(state, 1)).toEqual({
			{ kind = "QuestProgress", layer = 1, quest = state.layers[1].quest, sold = 1, count = goal.count },
		})
		-- Nothing changed, so nothing is said.
		expect(Progress.applyHave(state, 1)).toEqual({})
		Progress.applyHave(state, 0)
		expect(assert(Progress.active(state)).sold).toBe(0)
		expect(kinds(Progress.applyHave(state, goal.count + 3))).toEqual({ "QuestProgress", "QuestMet" })
		expect(assert(Progress.active(state)).sold).toBe(goal.count)
	end)

	it("is no longer met when a building goes before the claim", function()
		local state, goal = haveQuest()
		Progress.applyHave(state, goal.count)
		expect(assert(Progress.active(state)).met).toBe(true)
		Progress.applyHave(state, goal.count - 1)
		expect(assert(Progress.active(state)).met).toBe(false)
		expect(Progress.claim(state)).toEqual({})
		Progress.applyHave(state, goal.count)
		expect(#Progress.claim(state)).toBe(1)
	end)

	it("does nothing for any other goal", function()
		local state = Progress.new()
		expect(Progress.haveGoal(state)).toBe(nil)
		expect(Progress.applyHave(state, 5)).toEqual({})
	end)

	it("asks for as many after a Recore", function()
		local state, goal = haveQuest()
		state.cleared = 4
		expect(assert(Progress.active(state)).goal.count).toBe(goal.count)
	end)
end)

describe("refit", function()
	it("keeps the player on the same quest number, started again", function()
		local state = reach(1, 4)
		local saved: any = state.layers[1]
		saved.sold, saved.part = 30, 2
		expect(Progress.refit(state, { 7 })).toEqual({})
		expect(state.layers[1].quest).toBe(4)
		expect(state.layers[1].sold).toBe(0)
		expect((state.layers[1] :: any).part).toBe(nil)
	end)

	it("leaves a player on their first quest there", function()
		local state = Progress.new()
		expect(Progress.refit(state, { 7 })).toEqual({})
		expect(state.layers[1].quest).toBe(1)
		expect(state.buildings).toEqual({})
	end)

	it("doesn't light the Star Beacon by itself, or change one that is lit", function()
		for _, beacon in { 0, 4 } do
			local state = reach(6, 1)
			state.beacon = beacon
			state.layers[6] = { quest = lastOf(6) + 1, sold = 0 }
			Progress.refit(state, { 1, 1, 1, 1, 1, lastOf(6) })
			expect(Progress.isLayerDone(state, 6)).toBe(true)
			expect(state.beacon).toBe(beacon)
		end
	end)

	it("keeps a layer that was done, done", function()
		local state = Progress.new()
		state.layers[1] = { quest = 8, sold = 0 }
		Progress.refit(state, { 7 })
		expect(state.layers[1].quest).toBe(lastOf(1) + 1)
		expect(Progress.isLayerDone(state, 1)).toBe(true)
		expect(Progress.readyLayer(state)).toBe(2)
	end)

	it("stops a quest number at the end of a layer that has fewer quests now", function()
		local state = reach(2, 1)
		state.layers[2] = { quest = 20, sold = 4, met = true }
		Progress.refit(state, { 7, 30 })
		expect(state.layers[2].quest).toBe(lastOf(2))
		expect(state.layers[2].met).toBe(nil)
	end)

	it("gives what the quests before the player's unlock now, and takes nothing away", function()
		local state = Progress.new()
		state.buildings.bridge = true
		state.layers[1] = { quest = 6, sold = 0 }
		local upgrades = Progress.refit(state, { 7 })
		expect(upgrades).toEqual({})
		for number = 1, 5 do
			for _, entry in Content.quests[1][number].unlocks do
				if entry.kind == "building" then
					expect(state.buildings[entry.id]).toBe(true)
				end
			end
		end
		expect(state.buildings.bridge).toBe(true)
		state.layers[1] = { quest = 7, sold = 0 }
		expect(#Progress.refit(state, { 7 })).toBe(1)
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

	it("comes even if one sale meets the quest's target", function()
		expect(kinds(sell(reach(1, 3), 1_000))).toEqual({ "QuestProgress", "ForceVariant", "QuestMet" })
	end)

	it("doesn't come for other quests", function()
		expect(kinds(sell(reach(1, 2), 6))).toEqual({ "QuestProgress" })
	end)
end)

describe("isUnlocked", function()
	it("needs the building and the tier", function()
		local state = reach(1, 7)
		expect(Progress.isUnlocked(state, "forge", 1)).toBe(true)
		expect(Progress.isUnlocked(state, "forge", 2)).toBe(false)
		finish(state)
		expect(Progress.isUnlocked(state, "forge", 2)).toBe(true)
		expect(Progress.isUnlocked(state, "forge", 3)).toBe(false)
	end)

	it("gives everything that goes with belts their tier", function()
		local state = reach(99, 1)
		state.tiers.belt = 2
		for _, id in { "belt", "bridge", "splitter", "lift", "sorter", "tube_in", "tube_out" } do
			expect(Progress.isUnlocked(state, id, 2)).toBe(true)
			expect(Progress.isUnlocked(state, id, 3)).toBe(false)
		end
		expect(Progress.isUnlocked(reach(2, 1), "sorter", 1)).toBe(false)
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
		finish(state)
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
			-- A quest that is met fills its share before it is claimed.
			expect(Progress.coreCharge(state)).toBeCloseTo(number / quests)
			Progress.claim(state)
		end
		expect(Progress.coreCharge(state)).toBe(1)
		-- It starts again on the next layer.
		Progress.breakThrough(state)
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

	it("pay 150 seconds' income for a Rush Quest, rounded down to two figures", function()
		expect(Progress.rushReward(12.55)).toEqual({ cash = 1800, sparks = 3 })
		expect(Progress.rushReward(540_667)).toEqual({ cash = 81_000_000, sparks = 3 })
		expect(Progress.rushReward(5)).toEqual({ cash = 750, sparks = 3 })
		expect(Progress.rushReward(0)).toEqual({ cash = 0, sparks = 3 })
	end)
end)

describe("what a quest unlocks that is new", function()
	local function had(changes: { [string]: any }?): any
		local all: { [string]: any } = {
			buildings = {},
			tiers = {},
			tracks = {},
			recipes = {},
			upgrades = {},
			codexLuck = false,
			veinRate = 1,
			beacon = 0,
		}
		for name, value in changes or {} :: { [string]: any } do
			all[name] = value
		end
		return all
	end
	local function isNew(unlock: any, changes: { [string]: any }?): boolean
		return #Progress.newUnlocks({ goal = nil :: any, unlocks = { unlock } }, 1, had(changes)) == 1
	end

	it("is what the player doesn't have", function()
		-- Each unlock, with less than it, and with it.
		local cases: { { any } } = {
			{ { kind = "building", id = "forge" }, { buildings = { drill = true } }, { buildings = { forge = true } } },
			{ { kind = "tier", id = "forge", tier = 3 }, { tiers = { forge = 2 } }, { tiers = { forge = 3 } } },
			{
				{ kind = "track", id = "core_boost", level = 24 },
				{ tracks = { core_boost = 21 } },
				{ tracks = { core_boost = 31 } },
			},
			{
				{ kind = "upgrade", id = "bigger_bag", level = 2 },
				{ tracks = { bigger_bag = 8 } },
				{ upgrades = { bigger_bag = 4 } },
			},
			{ { kind = "recipe", id = "boost_starsteel" }, {}, { recipes = { boost_starsteel = true } } },
			{ { kind = "codexLuck" }, {}, { codexLuck = true } },
			{ { kind = "hyperVein", rate = 2 }, {}, { veinRate = 2 } },
			{ { kind = "finale" }, {}, { beacon = 1 } },
		}
		for _, case in cases do
			expect(isNew(case[1], case[2])).toBe(true)
			expect(isNew(case[1], case[3])).toBe(false)
		end
	end)

	it("is always the layer under, and the Recore while that stays shut", function()
		local last = Content.quests[4][#Content.quests[4]]
		expect(Progress.newUnlocks(last, 0, had())[1].kind).toBe("recore")
		expect(Progress.newUnlocks(last, 1, had())[1].kind).toBe("breakthrough")
	end)
end)
