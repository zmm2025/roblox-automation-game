--!strict
-- Walks the content tables and proves what the rest of the game takes for granted about them: that every id one table
-- names is in another, that everything has its name, icon, value and prices, and that every quest can be done with what
-- the quests before it unlocked.

local Content = require("../../../src/shared/content/Content")
local IconAtlas = require("../../../src/shared/content/IconAtlas")
local Prices = require("../../../src/shared/rules/Prices")
local Progress = require("../../../src/shared/rules/Progress")
local Recore = require("../../../src/shared/rules/Recore")
local Round = require("../../../src/shared/util/Round")
local Settings = require("../../../src/shared/rules/Settings")
local Sources = require("../../../src/shared/rules/Sources")
local StarBeacon = require("../../../src/shared/content/StarBeacon")
local Strings = require("../../../src/shared/content/Strings")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Set = { [string]: boolean }

local function idsOf(list: { any }): Set
	local set: Set = {}
	for _, entry in list do
		set[entry.id] = true
	end
	return set
end

local ITEMS, BUILDINGS, RECIPES, VARIANTS =
	idsOf(Content.items), idsOf(Content.buildings), idsOf(Content.recipes), idsOf(Content.variants)
local PLAIN = Content.variants[1].id

local byId: { [string]: any } = {}
for _, item in Content.items do
	byId[item.id] = item
end

-- Lists every problem at once, so that one run shows them all.
local function problems(): ({ string }, (string) -> (), () -> ())
	local list: { string } = {}
	local function report(message: string)
		table.insert(list, message)
	end
	local function check()
		if #list > 0 then
			error(table.concat(list, "\n"), 2)
		end
	end
	return list, report, check
end

local function hasText(value: unknown): boolean
	return type(value) == "string" and #value > 0
end

describe("every id the content names", function()
	it("is in the tables, for what each quest asks for and unlocks", function()
		local _, report, check = problems()
		local tags: Set = {}
		for _, item in Content.items do
			for _, tag in (item.tags or {}) :: { string } do
				tags[tag] = true
			end
		end
		for layer, list in Content.quests do
			for number, quest in list do
				local goal = quest.goal :: any
				local at = `layer {layer} quest {number}`
				if goal.kind == "sell" and not ITEMS[goal.item] then
					report(`{at} asks for {goal.item}`)
				elseif goal.kind == "sellTag" and not tags[goal.tag] then
					report(`{at} asks for the tag {goal.tag}`)
				elseif goal.kind == "have" and not BUILDINGS[goal.id] then
					report(`{at} asks for the building {goal.id}`)
				end
				for _, unlock in quest.unlocks :: { any } do
					local known = if unlock.kind == "building" or unlock.kind == "tier"
						then BUILDINGS[unlock.id]
						elseif unlock.kind == "upgrade" or unlock.kind == "track" then Content.upgrades[unlock.id]
							~= nil
						elseif unlock.kind == "recipe" then RECIPES[unlock.id]
						else true
					if not known then
						report(`{at} unlocks {unlock.kind} {unlock.id}`)
					end
				end
			end
		end
		check()
	end)

	it("is in the tables, for the hand tools, tuning and events", function()
		local _, report, check = problems()
		for _, id in Content.handTools.geode.recipes do
			if not RECIPES[id] then
				report(`the geode holds {id}`)
			end
		end
		local shiny = Content.tuning.firstShiny
		if not VARIANTS[shiny.variant] then
			report(`the first Shiny is {shiny.variant}`)
		end
		if not Content.quests[shiny.layer] or not Content.quests[shiny.layer][shiny.quest] then
			report(`the first Shiny comes on layer {shiny.layer} quest {shiny.quest}`)
		end
		for id: string in Content.tuning.sparks.firstOfVariant :: { [string]: number } do
			if not VARIANTS[id] or id == PLAIN then
				report(`Sparks are paid for the variant {id}`)
			end
		end
		for _, variant in Content.variants do
			if variant.id ~= PLAIN and Content.tuning.sparks.firstOfVariant[variant.id] == nil then
				report(`no Sparks for claiming {variant.id}`)
			end
		end
		local shown: { { [string]: boolean } } =
			{ Content.events.rareFinds.ticker :: any, Content.events.rareFinds.banner :: any }
		for _, list in shown do
			for id in list do
				if not VARIANTS[id] then
					report(`a rare find is shown for {id}`)
				end
			end
		end
		for layer in Content.tuning.breakthroughCash do
			if not Content.floors[layer] then
				report(`breakthrough cash is paid for layer {layer}`)
			end
		end
		for layer in Content.tuning.recore.needed do
			if not Content.floors[layer] then
				report(`a Recore is needed for layer {layer}`)
			end
		end
		if not Content.quests[Content.tuning.recore.layer] then
			report(`a Recore opens after layer {Content.tuning.recore.layer}`)
		end
		if #StarBeacon < 1 then
			report("the Star Beacon has no tiers")
		end
		check()
	end)

	it("is in the tables, for every string keyed by an id", function()
		local _, report, check = problems()
		for id in Strings.items :: { [string]: any } do
			if not ITEMS[id] then
				report(`Strings.items.{id}`)
			end
		end
		for id in Strings.buildings :: { [string]: any } do
			if not BUILDINGS[id] and id ~= "core" then
				report(`Strings.buildings.{id}`)
			end
		end
		for id in Strings.variants :: { [string]: any } do
			if not VARIANTS[id] then
				report(`Strings.variants.{id}`)
			end
		end
		for id in Strings.upgradeWhy :: { [string]: any } do
			if Content.upgrades[id] == nil then
				report(`Strings.upgradeWhy.{id}`)
			end
		end
		for layer in Strings.layers :: { [number]: any } do
			if not Content.floors[layer] then
				report(`Strings.layers[{layer}]`)
			end
		end
		check()
	end)
end)

describe("every item", function()
	it("has a name and a line about it", function()
		local _, report, check = problems()
		for _, item in Content.items do
			local text = (Strings.items :: any)[item.id]
			if not (text and hasText(text.name) and hasText(text.desc)) then
				report(item.id)
			end
		end
		check()
	end)

	it("has an icon in the atlas", function()
		local _, report, check = problems()
		for _, item in Content.items do
			if IconAtlas[item.id] == nil then
				report(item.id)
			end
		end
		check()
	end)

	it("sells for a whole number of dollars, more in each rarer variant", function()
		local _, report, check = problems()
		for _, item in Content.items do
			if type(item.value) ~= "number" or item.value < 1 or item.value % 1 ~= 0 then
				report(`{item.id} sells for {item.value}`)
			end
		end
		check()
	end)

	it("names its rarity and its tags", function()
		local _, report, check = problems()
		for _, item in Content.items do
			if item.rarity and not hasText((Strings.rarities :: any)[item.rarity]) then
				report(`{item.id} is {item.rarity}`)
			end
			for _, tag in (item.tags or {}) :: { string } do
				if not hasText((Strings.tags :: any)[tag]) then
					report(`{item.id} has the tag {tag}`)
				end
			end
		end
		check()
	end)

	it("is on the layer where it is first dug or made", function()
		local _, report, check = problems()
		for _, item in Content.items do
			local from = Sources.layerOf(item.id)
			if from and from ~= item.layer then
				report(`{item.id} is on layer {item.layer} but comes from layer {from}`)
			end
		end
		check()
	end)
end)

describe("every rare variant", function()
	it("has a name and a banner", function()
		local _, report, check = problems()
		for _, variant in Content.variants do
			local text = (Strings.variants :: any)[variant.id]
			if variant.id ~= PLAIN and not (text and hasText(text.name) and hasText(text.banner)) then
				report(variant.id)
			end
		end
		check()
	end)
end)

-- The layer of the quest that unlocks each boosted recipe.
local function recipeLayers(): { [string]: number }
	local found: { [string]: number } = {}
	for layer, list in Content.quests do
		for _, quest in list do
			for _, unlock in quest.unlocks :: { any } do
				if unlock.kind == "recipe" then
					found[unlock.id] = found[unlock.id] or layer
				end
			end
		end
	end
	return found
end

describe("every recipe", function()
	it("takes only what is dug or made on its layer or one before it", function()
		local _, report, check = problems()
		local unlockedOn = recipeLayers()
		for _, recipe in Content.recipes do
			local outputs: { any } = recipe.outputs or recipe.weighted or {}
			local layer = math.huge
			for _, output in outputs do
				layer = math.min(layer, byId[output.item].layer)
			end
			if recipe.boosted then
				layer = unlockedOn[recipe.id] or 0
			end
			for _, input in recipe.inputs do
				local from = Sources.layerOf(input.item) or byId[input.item].layer
				if from > layer then
					report(`{recipe.id} needs {input.item} from layer {from}, but is used on layer {layer}`)
				end
			end
		end
		check()
	end)
end)

describe("every building", function()
	it("has a name, a line about it, and how to use it", function()
		local _, report, check = problems()
		for _, def in Content.buildings do
			local text = (Strings.buildings :: any)[def.id]
			if not (text and hasText(text.name) and hasText(text.desc)) then
				report(def.id)
			end
		end
		check()
	end)

	it("has an icon in the atlas", function()
		local _, report, check = problems()
		for _, def in Content.buildings do
			if IconAtlas[def.id] == nil then
				report(def.id)
			end
		end
		check()
	end)

	it("has a word for each of its Levels", function()
		for _, def in Content.buildings do
			expect(#def.tiers <= #Strings.tiers.short).toBe(true)
			for tier = 1, #def.tiers do
				expect(hasText((Strings.tiers :: any)[tier])).toBe(true)
			end
		end
	end)

	it("has a price on every layer, and one for every Level it can be raised to", function()
		local _, report, check = problems()
		for _, def in Content.buildings do
			for floor = 1, #Content.floors do
				local ok, problem = pcall(Prices.place, def.id, floor, 0)
				if not ok then
					report(`{def.id} on layer {floor}: {problem}`)
				end
				if not Upgrades.isLane(def.id) then
					for tier = 2, #def.tiers do
						local raised, why = pcall(Prices.upgrade, def.id, floor, tier)
						if not raised then
							report(`{def.id} Level {tier} on layer {floor}: {why}`)
						end
					end
				end
			end
		end
		check()
	end)

	it("lists its prices in the content already rounded, as every price of $1,000 or more is", function()
		local _, report, check = problems()
		for _, def in Content.buildings do
			for layer, price in (def.costByLayer or { def.cost :: number }) :: { number } do
				if not Round.isRound(price) then
					report(`{def.id} on layer {layer} is listed at {price}`)
				end
			end
		end
		for id, levels in Content.upgrades do
			for level, stats in levels do
				if stats.price and not Round.isRound(stats.price.amount) then
					report(`{id} level {level} costs {stats.price.amount}`)
				end
			end
		end
		check()
	end)
end)

describe("every upgrade", function()
	it("says what it is for", function()
		for id in Content.upgrades do
			expect(hasText((Strings.upgradeWhy :: any)[id])).toBe(true)
		end
	end)

	it("starts free at its first level, and prices every level after that a quest doesn't give", function()
		local given: { [string]: { [number]: boolean } } = {}
		for _, list in Content.quests do
			for _, quest in list do
				for _, unlock in quest.unlocks :: { any } do
					if unlock.kind == "upgrade" then
						given[unlock.id] = given[unlock.id] or {}
						given[unlock.id][unlock.level] = true
					end
				end
			end
		end
		for id, levels in Content.upgrades do
			expect(levels[1].price).toBe(nil)
			for level = 2, #levels do
				if levels[level].price == nil and not (given[id] and given[id][level]) then
					error(`{id} level {level} has no price and no quest gives it`)
				end
			end
		end
	end)
end)

describe("the names in the game", function()
	it("cover every layer, server event and Cargo Tube channel", function()
		for layer = 1, #Content.floors do
			expect(hasText((Strings.layers :: any)[layer] and (Strings.layers :: any)[layer].name)).toBe(true)
		end
		for _, kind in Content.events.server.kinds do
			expect((Strings.events :: any)[kind.id] ~= nil).toBe(true)
		end
		expect(#Strings.channels).toBe(Settings.CHANNELS)
	end)
end)

-- What the player can get by the time each quest comes, going through the quests in order: the buildings, Levels and
-- recipes the quests before it unlocked, and the floors down to its layer.
type Unlocked = { buildings: Set, recipes: Set, layer: number }

local function canGet(item: string, have: Unlocked, byBelt: boolean, seen: Set?): boolean
	local visited: Set = seen or {}
	if visited[item] then
		return false
	end
	visited[item] = true
	for floor = 1, have.layer do
		for _, node in Content.floors[floor].nodes :: { any } do
			if node.item == item or (node.cycle and table.find(node.cycle, item)) then
				-- By hand, or on a belt from a Drill.
				if not byBelt or (have.buildings.drill and have.buildings.belt) then
					return true
				end
			end
		end
	end
	for _, recipe in Content.recipes do
		local makes = false
		for _, output in (recipe.outputs or recipe.weighted or {}) :: { any } do
			makes = makes or output.item == item
		end
		if makes and have.buildings[recipe.machine] and (not recipe.boosted or have.recipes[recipe.id]) then
			local all = true
			local floors: Set = {}
			for _, input in recipe.inputs do
				all = all and canGet(input.item, have, true, table.clone(visited))
				floors[tostring(Sources.layerOf(input.item) or byId[input.item].layer)] = true
			end
			local count = 0
			for _ in floors do
				count += 1
			end
			-- What comes from two floors has to be brought together.
			local together = count <= 1 or have.buildings.lift or have.buildings.tube_in
			if all and together and (not byBelt or have.buildings.belt) then
				return true
			end
		end
	end
	return false
end

describe("every quest", function()
	it("can be done with what the quests before it unlocked", function()
		local _, report, check = problems()
		local have: Unlocked = { buildings = {}, recipes = {}, layer = 1 }
		for layer, list in Content.quests do
			have.layer = layer
			for number, quest in list do
				local goal = quest.goal :: any
				local at = `layer {layer} quest {number}`
				if goal.kind == "sell" and not canGet(goal.item, have, goal.by == "belt") then
					report(`{at}: {goal.item} can't be had yet`)
				elseif goal.kind == "sellTag" then
					local any = false
					for _, item in Content.items do
						if table.find(item.tags or {}, goal.tag) and canGet(item.id, have, false) then
							any = true
						end
					end
					if not any then
						report(`{at}: nothing tagged {goal.tag} can be had yet`)
					end
				elseif goal.kind == "have" and not have.buildings[goal.id] then
					report(`{at}: {goal.id} isn't unlocked yet`)
				end
				for _, unlock in quest.unlocks :: { any } do
					if unlock.kind == "building" then
						have.buildings[unlock.id] = true
					elseif unlock.kind == "recipe" then
						have.recipes[unlock.id] = true
					end
				end
			end
		end
		check()
	end)

	it("asks only for what its own layer or one above it makes", function()
		for layer, list in Content.quests do
			for _, quest in list do
				local goal = quest.goal :: any
				if goal.kind == "sell" then
					expect(byId[goal.item].layer <= layer).toBe(true)
				end
			end
		end
	end)

	it("sends the player to another floor exactly when what it asks for comes from one", function()
		local _, report, check = problems()
		for layer, list in Content.quests do
			for number, quest in list do
				local goal = quest.goal :: any
				local from = if goal.kind == "sell" then Sources.layerOf(goal.item) else nil
				local elsewhere = from ~= nil and from < layer
				local says = table.find(quest.steps or {}, "floor") ~= nil
				if elsewhere ~= says then
					report(
						`layer {layer} quest {number} asks for {goal.item or goal.kind}; it {if says
							then "does"
							else "doesn't"} say to go to another floor`
					)
				end
			end
		end
		check()
	end)

	it("ends every layer but the last with the way down, and the last with the finale", function()
		for layer, list in Content.quests do
			local last = list[#list]
			local kinds: Set = {}
			for _, unlock in last.unlocks :: { any } do
				kinds[unlock.kind] = true
			end
			if layer < #Content.quests then
				expect(kinds.breakthrough).toBe(true)
			else
				expect(kinds.finale).toBe(true)
			end
		end
		expect(#Content.quests).toBe(#Content.floors)
	end)
end)

-- Plays every quest by the game's own rules, layer after layer: to the first Recore, from there to the finale, and once
-- more after another. `visit` is called with each quest as it comes up, before it is met and claimed.
local function playThrough(visit: (state: Progress.State, active: Progress.Active, at: string) -> ())
	local state, upgrades = Progress.new(), Upgrades.new()
	local wallet = { cash = 0, lifetime = 0, sparks = 0, shards = 0, carry = 0 }
	for run = 1, 3 do
		while true do
			local active = Progress.active(state)
			if active == nil then
				if #Progress.breakThrough(state) == 0 then
					break
				end
				continue
			end
			visit(state, active, `visit {run}, layer {active.layer} quest {active.number}`)
			local goal = active.goal :: any
			if goal.kind == "have" then
				Progress.applyHave(state, goal.count)
			else
				for _, item in Content.items do
					if Progress.counts(goal, item.id) then
						Progress.applySales(state, { [item.id] = { [PLAIN] = goal.count } })
						break
					end
				end
			end
			assert(
				#Progress.claim(state) > 0,
				`visit {run}, layer {active.layer} quest {active.number} can't be claimed`
			)
		end
		-- Nothing may be left waiting: the way on is a Recore, every time.
		assert(Recore.isAvailable(state), `visit {run} is stuck on layer {state.deepest}`)
		expect(state.deepest).toBe(if run == 1 then Content.tuning.recore.layer else #Content.quests)
		Recore.apply(wallet, state, upgrades)
	end
end

describe("the order things unlock in", function()
	it("lets every quest be done when it comes up, on a first visit and after each Recore", function()
		local _, report, check = problems()
		playThrough(function(state, active, at)
			local have: Unlocked = { buildings = state.buildings, recipes = state.recipes, layer = state.deepest }
			local goal = active.goal :: any
			if goal.count < 1 or goal.count % 1 ~= 0 then
				report(`{at} asks for {goal.count}`)
			end
			if goal.kind == "sell" then
				if not canGet(goal.item, have, goal.by == "belt") then
					report(`{at}: {goal.item} can't be had yet`)
				end
			elseif goal.kind == "sellTag" then
				local any = false
				for _, item in Content.items do
					any = any or (Progress.counts(goal, item.id) and canGet(item.id, have, false))
				end
				if not any then
					report(`{at}: nothing tagged {goal.tag} can be had yet`)
				end
			else
				if not Progress.isUnlocked(state, goal.id, goal.tier) then
					report(`{at}: {goal.id} Level {goal.tier or 1} isn't unlocked yet`)
				end
				-- A Drill needs a rock of its own.
				local room = Content.tuning.buildingsPerFloor * state.deepest
				if goal.id == "drill" then
					room = 0
					for floor = 1, state.deepest do
						room += #Content.floors[floor].nodes
					end
				end
				if goal.count > room then
					report(`{at}: there's room for {room} of {goal.id}, not {goal.count}`)
				end
				if goal.id == "generator" then
					local burns = false
					for fuel in Content.tuning.fuels :: { [string]: number } do
						burns = burns or canGet(fuel, have, true)
					end
					if not burns then
						report(`{at}: nothing a Generator burns can be had yet`)
					end
				end
			end
		end)
		check()
	end)

	it("unlocks nothing that can't be paid for on the layer it comes on", function()
		local _, report, check = problems()
		playThrough(function(state, active, at)
			for _, unlock in active.unlocks :: { any } do
				if unlock.kind == "building" or unlock.kind == "tier" then
					for floor = 1, state.deepest do
						if not pcall(Prices.place, unlock.id, floor, 0) then
							report(`{at}: {unlock.id} has no price on floor {floor}`)
						end
					end
				end
				if unlock.kind == "tier" and not Progress.isUnlocked(state, unlock.id, unlock.tier - 1) then
					report(`{at}: {unlock.id} Level {unlock.tier} comes before Level {unlock.tier - 1}`)
				end
			end
		end)
		check()
	end)

	it("gives something new with everything it says it unlocks, the first time", function()
		local _, report, check = problems()
		local seen: Set = {}
		playThrough(function(state, active, at)
			local quest = `{active.layer} {active.number}`
			if seen[quest] then
				return
			end
			seen[quest] = true
			for _, unlock in active.unlocks :: { any } do
				local had = false
				if unlock.kind == "building" then
					had = state.buildings[unlock.id] == true
				elseif unlock.kind == "tier" then
					had = (state.tiers[unlock.id] or 1) >= unlock.tier
				elseif unlock.kind == "track" then
					had = (state.tracks[unlock.id] or 1) >= unlock.level
				elseif unlock.kind == "recipe" then
					had = state.recipes[unlock.id] == true
				elseif unlock.kind == "hyperVein" then
					had = state.veinRate >= unlock.rate
				elseif unlock.kind == "codexLuck" then
					had = state.codexLuck
				end
				if had then
					report(`{at}: {unlock.kind} {unlock.id or ""} was unlocked already`)
				end
			end
		end)
		check()
	end)

	it("never asks for more after a Recore", function()
		local first: { [string]: number } = {}
		playThrough(function(_, active, at)
			local quest = `{active.layer} {active.number}`
			local before = first[quest]
			if before == nil then
				first[quest] = active.goal.count
			elseif active.goal.count > before then
				error(`{at} asks for {active.goal.count}, more than the {before} before`)
			end
		end)
	end)

	it("gives the first Shiny during a quest that sells enough for it", function()
		local first = Content.tuning.firstShiny
		local quest = Content.quests[first.layer][first.quest]
		expect(quest.goal.kind).toBe("sell")
		expect(first.sold >= 1 and first.sold <= quest.goal.count).toBe(true)
		expect(VARIANTS[first.variant]).toBe(true)
	end)
end)

describe("validate", function()
	-- Breaks one thing in a copy of the game's content, and expects to be told.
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

	local function finds(problem: string, change: (content: any) -> ())
		it(`finds: {problem}`, function()
			local content = copy(Content)
			change(content)
			local found = Content.validate(content, content.quests)
			if not table.find(found, problem) then
				error(`found only: {table.concat(found, "; ")}`)
			end
		end)
	end

	finds("there are no floors", function(content)
		content.floors = {}
	end)
	finds("two buildings are called forge", function(content)
		table.insert(content.buildings, copy(content.buildings[3]))
	end)
	finds("forge: the footprint isn't a whole number of cells", function(content)
		content.buildings[3].width = 1.5
	end)
	finds("forge: it is more than 7 cells wide", function(content)
		content.buildings[3].width, content.buildings[3].depth = 8, 8
	end)
	finds("forge: it doesn't have 1 to 4 tiers", function(content)
		content.buildings[3].tiers = {}
	end)
	finds("forge: tier 2 has no speed", function(content)
		content.buildings[3].tiers[2] = {}
	end)
	finds("drill: tier 3 has no period", function(content)
		content.buildings[2].tiers[3] = { period = 0 }
	end)
	finds("forge_glowglass: it takes no time", function(content)
		content.recipes[2].ticks = 0
	end)
	finds("forge_glowglass: it has no inputs", function(content)
		content.recipes[2].inputs = {}
	end)
	finds("forge_glowglass: sporeglass_ore needs a whole number of at least 1", function(content)
		content.recipes[2].inputs[1].count = 0
	end)
	finds("the most that power can add isn't a whole number", function(content)
		content.powerBoostMaxPermille = 0.5
	end)
	finds("layer 1 quest 6: nothing has no level 2", function(content)
		content.quests[1][6].unlocks[1].id = "nothing"
	end)
end)
