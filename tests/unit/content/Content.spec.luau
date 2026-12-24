--!strict

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local Round = require("../../../src/shared/util/Round")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local Upgrades = require("../../../src/shared/content/Upgrades")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = copy(item)
	end
	return result
end

describe("the game's content", function()
	it("has nothing wrong with it", function()
		expect(Content.validate(Content, Content.quests)).toEqual({})
	end)

	-- A goal that comes back on a layer never comes back smaller.
	it("never asks for less of an item than an earlier quest on the layer did", function()
		for layer, quests in Content.quests do
			local most: { [string]: number } = {}
			for number, quest in quests do
				local goal = quest.goal :: any
				local sold = goal.item or goal.tag
				if sold then
					local before = most[sold] or 0
					if goal.count < before then
						error(`layer {layer} quest {number} asks for {goal.count} {sold}, after one for {before}`)
					end
					if number == #quests and goal.count == before then
						error(`layer {layer} ends on {goal.count} {sold}, which an earlier quest asked for too`)
					end
					most[sold] = goal.count
				end
			end
		end
	end)

	it("gives a new machine about ten seconds before it says it needs anything", function()
		local quiet = Content.tuning.newMachineQuietSeconds
		expect(quiet >= 8 and quiet <= 12).toBe(true)
	end)

	it("runs in the simulation", function()
		local world = Sim.new(Content)
		world:addPlot(1, 1)
		world:apply(1, { kind = "UnlockFloor", floor = #Content.floors })
		world:step()
		expect(world:floors(1)).toBe(6)
	end)

	it("lets a drill be placed on every node", function()
		local layout = {}
		for floor, def in Content.floors do
			for _, node in def.nodes do
				table.insert(layout, simkit.put("drill", node.x, node.z, 0, { floor = floor }))
			end
		end
		expect(#simkit.world(Content, layout):layout(1)).toBe(67)
	end)

	it("gives the Cracker's gems weights out of 10,000", function()
		for _, recipe in Content.recipes do
			if recipe.weighted then
				local total = 0
				for _, entry in recipe.weighted do
					total += entry.weight
				end
				expect(`{recipe.id} {total}`).toBe(`{recipe.id} 10000`)
			end
		end
	end)

	it("at least doubles in value at every step", function()
		local values: { [string]: number } = {}
		for _, item in Content.items do
			values[item.id] = item.value
		end
		for _, recipe in Content.recipes do
			local paid, made = 0, 0
			for _, input in recipe.inputs do
				paid += values[input.item] * input.count
			end
			if recipe.outputs then
				for _, output in recipe.outputs do
					made += values[output.item] * output.count
				end
				expect(made >= 2 * paid).toBe(true)
			end
		end
	end)
end)

describe("validate", function()
	-- Breaks one thing in the game's content, and expects to be told.
	local function finds(problem: string, change: (content: any) -> ())
		it(`finds: {problem}`, function()
			local content = copy(Content)
			change(content)
			local problems = Content.validate(content, content.quests)
			if not table.find(problems, problem) then
				error(`found only: {table.concat(problems, "; ")}`)
			end
		end)
	end

	finds("two items are called glowglass", function(content)
		table.insert(content.items, { id = "glowglass", layer = 1, kind = "part", value = 1 })
	end)
	finds("item id Bad Id isn't in lower_snake_case", function(content)
		table.insert(content.items, { id = "Bad Id", layer = 1, kind = "part", value = 1 })
	end)
	finds("geode: its value isn't a whole number of at least 1", function(content)
		content.items[5].value = 0.5
	end)
	finds("extra: nothing makes it", function(content)
		table.insert(content.items, { id = "extra", layer = 1, kind = "part", value = 1 })
	end)
	finds("golden isn't worth more than shiny", function(content)
		content.variants[3].multiplier = 10
	end)
	finds("the first variant isn't plain", function(content)
		table.remove(content.variants, 1)
	end)
	finds("drill: it doesn't cover a node", function(content)
		content.buildings[2].depth = 3
	end)
	finds("lift: its tiers don't match those of belt", function(content)
		content.buildings[1].tiers = { { speed = 24 } }
	end)
	finds("layer 1 quest 6: bigger_bag has no level 9", function(content)
		content.quests[1][6].unlocks[1].level = 9
	end)
	finds("layer 1 quest 4: no upgrade is called core_bost", function(content)
		content.quests[1][4].unlocks[1].id = "core_bost"
	end)
	finds("layer 2 quest 5: belt_speed has no level 4", function(content)
		content.quests[2][5].unlocks[2].level = 4
	end)
	finds("belt: a lane must be one cell", function(content)
		content.buildings[1].width = 2
	end)
	finds("belt: tier 2 isn't a speed of 1 to 120", function(content)
		content.buildings[1].tiers[2].speed = 121
	end)
	finds("belt: it has no cost", function(content)
		content.buildings[1].cost = nil
	end)
	finds("belt: no quest unlocks it", function(content)
		table.remove(content.quests[1][1].unlocks, 2)
	end)
	finds("forge_glowglass: no item is called sporeglas", function(content)
		content.recipes[2].inputs[1].item = "sporeglas"
	end)
	finds("forge_glowglass: no machine is called belt", function(content)
		content.recipes[2].machine = "belt"
	end)
	finds("forge_glowglass: it needs either outputs or weighted outputs", function(content)
		content.recipes[2].outputs = nil
	end)
	finds("assemble_sun_prism: prism_lens is listed twice", function(content)
		content.recipes[6].inputs[2].item = "prism_lens"
	end)
	finds("cracker: it has no recipes", function(content)
		table.remove(content.recipes, 4)
		table.remove(content.recipes, 4)
	end)
	finds("floor 1: the node at 12, 18 overlaps the node at 11, 17", function(content)
		table.insert(content.floors[1].nodes, { x = 12, z = 18, item = "sunstone_ore" })
	end)
	finds("floor 2: the node at 9, 21 overlaps the Core", function(content)
		content.floors[2].nodes[1] = { x = 9, z = 21, item = "sporeglass_ore" }
	end)
	finds("floor 3: the node at 1, 21 overlaps a blocked area", function(content)
		content.floors[3].nodes[1] = { x = 1, z = 21, item = "prism_ore" }
	end)
	finds("floor 3: the node at 23, 3 is out of bounds", function(content)
		content.floors[3].nodes[1] = { x = 23, z = 3, item = "prism_ore" }
	end)
	finds("layer 2 quest 3: no item is tagged gems", function(content)
		content.quests[2][3].goal.tag = "gems"
	end)
	finds("layer 1 quest 2: no building is called fordge", function(content)
		content.quests[1][2].unlocks[1].id = "fordge"
	end)
	finds("layer 1 quest 8: drill has no tier 4", function(content)
		content.quests[1][8].unlocks[1].tier = 4
	end)
	finds("layer 1 quest 9: it opens layer 3", function(content)
		content.quests[1][9].unlocks[1].layer = 3
	end)

	finds("floor 5: no item is called bolt", function(content)
		content.floors[5].nodes[1].cycle = { "voltite_ore", "bolt" }
	end)
	finds("floor 4: the cycle at 5, 6 has no ember_ore", function(content)
		content.floors[4].nodes[1] = { x = 5, z = 6, item = "ember_ore", cycle = { "prism_ore" } }
	end)
	finds("fuels: no item is called magma", function(content)
		content.fuels.magma = 10
	end)
	finds("fuels: bolt_crystal burns for no time", function(content)
		content.fuels.bolt_crystal = 0
	end)
	finds("generator: tier 2 adds no speed", function(content)
		for _, def in content.buildings do
			if def.id == "generator" then
				def.tiers[2].boostPermille = nil
			end
		end
	end)
	finds("layer 4 quest 1: no boosted recipe is called forge_glowglass", function(content)
		table.insert(content.quests[4][1].unlocks, { kind = "recipe", id = "forge_glowglass" })
	end)
	finds("extra: no quest unlocks it", function(content)
		local recipe = copy(content.recipes[1])
		recipe.id, recipe.boosted = "extra", true
		table.insert(content.recipes, recipe)
	end)
	finds("layer 4 quest 1: no item is tagged stone", function(content)
		content.quests[4][1].goal = { kind = "sellTag", tag = "stone", count = 5 }
	end)
	finds("layer 4 quest 1: it asks for nothing", function(content)
		content.quests[4][1].goal.count = 0
	end)
	finds("layer 4 quest 1: it has more than one goal", function(content)
		content.quests[4][1].more = { { kind = "sell", item = "ember_ore", count = 5 } }
	end)
	finds("layer 3 quest 2: it asks for prism_ore again", function(content)
		content.quests[3][2].goal = { kind = "sell", item = "prism_ore", count = 5 }
	end)
	finds("layer 2 quest 1: it asks for sunstone_bar again", function(content)
		content.quests[2][1].goal = { kind = "sell", item = "sunstone_bar", count = 5 }
	end)
	finds("layer 1 quest 7: it asks for sunstone_bar again", function(content)
		content.quests[1][6].goal = { kind = "sell", item = "sunstone_bar", count = 5 }
	end)
	finds("layer 1 quest 5: it says it asks for the same as the quest before, but doesn't", function(content)
		content.quests[1][5].again = true
	end)
	finds("layer 1 quest 2: nothing is sold by hand", function(content)
		content.quests[1][2].goal.by = "hand"
	end)
	finds("layer 1 quest 2: cracker isn't unlocked yet", function(content)
		content.quests[1][2].goal = { kind = "have", id = "cracker", count = 1 }
	end)
	finds("layer 1 quest 2: drill tier 2 isn't unlocked yet", function(content)
		content.quests[1][2].goal = { kind = "have", id = "drill", count = 1, tier = 2 }
	end)
	finds("layer 1 quest 2: no building is called drll", function(content)
		content.quests[1][2].goal = { kind = "have", id = "drll", count = 1 }
	end)
	finds("layer 1 quest 2: no step is called dance", function(content)
		content.quests[1][2].steps = { "drill", "dance" }
	end)
	finds("layer 5 quest 1: it isn't the last quest", function(content)
		table.insert(content.quests[5][1].unlocks, { kind = "finale" })
	end)
	finds("layer 6 quest 1: it makes Hyper Veins no likelier", function(content)
		table.insert(content.quests[6][1].unlocks, { kind = "hyperVein", rate = 1 })
	end)
	finds("layer 6 quest 1: core_boost is already on sale to level 2", function(content)
		table.insert(content.quests[6][1].unlocks, { kind = "track", id = "core_boost", level = 2 })
	end)

	it("never asks for the same thing two quests in a row, on any layer", function()
		local before: string? = nil
		for layer, list in Content.quests do
			for number, quest in list do
				local goal = quest.goal :: any
				local asks = `{goal.kind} {goal.item or goal.tag or goal.id} {goal.tier or 1} {goal.by}`
				-- Layer 1's fourth quest is the one that does, on purpose.
				if asks == before and not (layer == 1 and number == 4 and quest.again) then
					error(`layer {layer} quest {number} asks for {asks} again`)
				end
				before = asks
				expect((quest :: any).more).toBe(nil)
			end
		end
	end)

	it("rounds every price of 1,000 or more to two significant figures", function()
		local function check(what: string, amount: number)
			if not Round.isRound(amount) then
				error(`{what} costs {amount}`)
			end
		end
		for id, levels in Upgrades do
			for level, stats in levels do
				if stats.price then
					check(`{id} level {level}`, stats.price.amount)
				end
			end
		end
		for _, def in Content.buildings do
			for floor = 1, #Content.floors do
				local ok = pcall(Prices.place, def.id, floor, 0)
				if ok then
					for owned = 0, 30 do
						check(`{def.id} number {owned + 1} on floor {floor}`, Prices.place(def.id, floor, owned))
					end
					for tier = 2, #def.tiers do
						if not def.tiersWith and def.kind ~= "belt" then
							check(`{def.id} Level {tier} on floor {floor}`, Prices.upgrade(def.id, floor, tier))
						end
					end
				end
			end
		end
		expect(Round.price(65_100)).toBe(65_000)
		expect(Round.price(1_155_000)).toBe(1_200_000)
		expect(Round.price(999)).toBe(999)
		expect(Round.price(1_955)).toBe(2_000)
	end)

	it("wants every level of an upgrade put on sale", function()
		local content = copy(Content)
		for _, list in content.quests do
			for _, quest in list do
				for index = #quest.unlocks, 1, -1 do
					if quest.unlocks[index].id == "core_boost" then
						table.remove(quest.unlocks, index)
					end
				end
			end
		end
		local problems = Content.validate(content, content.quests)
		expect(table.find(problems, "core_boost: no quest puts level 46 on sale") ~= nil).toBe(true)
	end)

	it("accepts content without quests", function()
		local nodes: { Types.NodeDef } = {
			{ x = 4, z = 4, item = "ore", cycle = { "ore", "bolt" } },
			{ x = 8, z = 4, item = "coal" },
		}
		expect(Content.validate(simkit.content(nodes))).toEqual({ "geode: nothing makes it" })
	end)
end)
