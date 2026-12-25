--!strict
-- Finds mistakes in the content tables.

local Grid = require("../sim/Grid")
local Quests = require("./Quests")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")

type Report = (message: string) -> ()
type Index<T> = { [string]: T }
type Items = Index<Types.ItemDef>
type Buildings = Index<Types.BuildingDef>

local LANE_KINDS: { [string]: boolean } = {
	belt = true,
	splitter = true,
	sorter = true,
	bridge = true,
	lift = true,
	tube_in = true,
	tube_out = true,
}

-- A list that may be left out.
local function each<T>(list: { T }?): { T }
	return list or {}
end

local function isWhole(value: unknown, least: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= least
end

-- Builds a lookup by id, reporting ids that are malformed or used twice.
local function byId<T>(list: { T }, what: string, report: Report): Index<T>
	local index: Index<T> = {}
	for _, entry in list do
		local id: string = (entry :: any).id
		if type(id) ~= "string" or string.match(id, "^[a-z][a-z0-9_]*$") == nil then
			report(`{what} id {id} isn't in lower_snake_case`)
		elseif index[id] ~= nil then
			report(`two {what}s are called {id}`)
		else
			index[id] = entry
		end
	end
	return index
end

local function checkVariants(variants: { Types.VariantDef }, report: Report)
	byId(variants, "variant", report)
	if variants[1] == nil or variants[1].multiplier ~= 1 then
		report("the first variant isn't plain")
	end
	for i = 2, #variants do
		if not isWhole(variants[i].multiplier, 1) or variants[i].multiplier <= variants[i - 1].multiplier then
			report(`{variants[i].id} isn't worth more than {variants[i - 1].id}`)
		end
	end
end

local function checkTiers(def: Types.BuildingDef, report: Report)
	if #def.tiers < 1 or #def.tiers > 4 then
		report(`{def.id}: it doesn't have 1 to 4 tiers`)
	end
	for tier, stats in def.tiers do
		local speed = stats.speed or 0
		if LANE_KINDS[def.kind] then
			if not isWhole(speed, 1) or speed > Grid.SPACING then
				report(`{def.id}: tier {tier} isn't a speed of 1 to {Grid.SPACING}`)
			end
		elseif def.kind == "drill" and not isWhole(stats.period, 1) then
			report(`{def.id}: tier {tier} has no period`)
		elseif def.kind == "machine" and not isWhole(speed, 1) then
			report(`{def.id}: tier {tier} has no speed`)
		elseif def.kind == "generator" and not isWhole(stats.boostPermille, 1) then
			report(`{def.id}: tier {tier} adds no speed`)
		end
	end
end

local function checkBuilding(def: Types.BuildingDef, content: Types.Content, buildings: Buildings, report: Report)
	if not (isWhole(def.width, 1) and isWhole(def.depth, 1)) then
		report(`{def.id}: the footprint isn't a whole number of cells`)
	elseif LANE_KINDS[def.kind] and (def.width ~= 1 or def.depth ~= 1) then
		report(`{def.id}: a lane must be one cell`)
	elseif def.kind == "drill" and (def.width ~= content.nodeSize or def.depth ~= content.nodeSize) then
		report(`{def.id}: it doesn't cover a node`)
	elseif def.width > 7 or def.depth > 7 then
		report(`{def.id}: it is more than 7 cells wide`)
	end
	checkTiers(def, report)
	if def.tiersWith then
		local other = buildings[def.tiersWith]
		if other == nil or #other.tiers ~= #def.tiers then
			report(`{def.id}: its tiers don't match those of {def.tiersWith}`)
		end
	end
	if not def.outline and def.cost == nil and def.costByLayer == nil then
		report(`{def.id}: it has no cost`)
	end
end

local function checkRecipe(recipe: Types.RecipeDef, items: Items, buildings: Buildings, report: Report)
	local function checkItem(id: string, count: number)
		if items[id] == nil then
			report(`{recipe.id}: no item is called {id}`)
		elseif not isWhole(count, 1) then
			report(`{recipe.id}: {id} needs a whole number of at least 1`)
		end
	end

	local machine = buildings[recipe.machine]
	if machine == nil or machine.kind ~= "machine" then
		report(`{recipe.id}: no machine is called {recipe.machine}`)
	end
	if not isWhole(recipe.ticks, 1) then
		report(`{recipe.id}: it takes no time`)
	end
	if #recipe.inputs == 0 then
		report(`{recipe.id}: it has no inputs`)
	end
	local seen: { [string]: boolean } = {}
	for _, input in recipe.inputs do
		checkItem(input.item, input.count)
		if seen[input.item] then
			report(`{recipe.id}: {input.item} is listed twice`)
		end
		seen[input.item] = true
	end
	if (recipe.outputs == nil) == (recipe.weighted == nil) then
		report(`{recipe.id}: it needs either outputs or weighted outputs`)
	end
	for _, output in each(recipe.outputs) do
		checkItem(output.item, output.count)
	end
	for _, output in each(recipe.weighted) do
		checkItem(output.item, output.weight)
	end
end

local function checkFloor(number: number, floor: Types.FloorDef, content: Types.Content, items: Items, report: Report)
	-- What covers each cell.
	local covered: { [number]: string } = {}
	local function cover(rect: Types.Rect, what: string)
		for x = rect.x, rect.x + rect.width - 1 do
			for z = rect.z, rect.z + rect.depth - 1 do
				if not (isWhole(x, 0) and isWhole(z, 0) and Grid.inBounds(x, z)) then
					report(`floor {number}: {what} is out of bounds`)
					return
				end
				local other = covered[Grid.cell(x, z)]
				if other then
					report(`floor {number}: {what} overlaps {other}`)
					return
				end
				covered[Grid.cell(x, z)] = what
			end
		end
	end

	cover(content.core, "the Core")
	for _, rect in floor.blocked do
		cover(rect, "a blocked area")
	end
	for _, node in floor.nodes do
		local rect: Types.Rect = { x = node.x, z = node.z, width = content.nodeSize, depth = content.nodeSize }
		cover(rect, `the node at {node.x}, {node.z}`)
		if items[node.item] == nil then
			report(`floor {number}: no item is called {node.item}`)
		end
		if node.cycle then
			if not table.find(node.cycle, node.item) then
				report(`floor {number}: the cycle at {node.x}, {node.z} has no {node.item}`)
			end
			for _, id in node.cycle do
				if items[id] == nil then
					report(`floor {number}: no item is called {id}`)
				end
			end
		end
	end
end

-- Every item must be dug up or made, and every machine must make something.
local function checkSources(content: Types.Content, report: Report)
	local sources: { [string]: boolean } = {}
	local busy: { [string]: boolean } = {}
	for _, floor in content.floors do
		for _, node in floor.nodes do
			sources[node.item] = true
			for _, id in each(node.cycle) do
				sources[id] = true
			end
		end
	end
	for _, recipe in content.recipes do
		busy[recipe.machine] = true
		for _, output in each(recipe.outputs) do
			sources[output.item] = true
		end
		for _, output in each(recipe.weighted) do
			sources[output.item] = true
		end
	end
	for _, item in content.items do
		if not sources[item.id] then
			report(`{item.id}: nothing makes it`)
		end
	end
	for _, def in content.buildings do
		if def.kind == "machine" and not busy[def.id] then
			report(`{def.id}: it has no recipes`)
		end
	end
end

-- Fuel must be something that exists, and there must be something to burn it in.
local function checkFuels(content: Types.Content, items: Items, report: Report)
	for id, ticks in content.fuels do
		if items[id] == nil then
			report(`fuels: no item is called {id}`)
		elseif not isWhole(ticks, 1) then
			report(`fuels: {id} burns for no time`)
		end
	end
	if not isWhole(content.powerBoostMaxPermille, 0) then
		report("the most that power can add isn't a whole number")
	end
end

-- Every level of an upgrade that starts locked must be put on sale by a quest, and each quest must add some.
local function checkTracks(quests: { { Quests.Quest } }, report: Report)
	local reached: { [string]: number } = {}
	for layer, list in quests do
		for number, quest in list do
			for _, unlock in quest.unlocks do
				if unlock.kind == "track" and Upgrades[unlock.id] then
					if unlock.level <= (reached[unlock.id] or 1) then
						report(`layer {layer} quest {number}: {unlock.id} is already on sale to level {unlock.level}`)
					end
					reached[unlock.id] = unlock.level
				end
			end
		end
	end
	for id, levels in Upgrades do
		for level, stats in levels do
			if stats.locked and level > (reached[id] or 1) then
				report(`{id}: no quest puts level {level} on sale`)
			end
		end
	end
end

-- The steps that the guide knows how to show.
local STEPS: { [string]: boolean } = {
	mine = true,
	drill = true,
	join = true,
	belt = true,
	forge = true,
	watch = true,
	upgrade = true,
	cracker = true,
	crafter = true,
	lift = true,
	generator = true,
	floor = true,
}

local function checkQuests(
	quests: { { Quests.Quest } },
	content: Types.Content,
	items: Items,
	buildings: Buildings,
	report: Report
)
	local tags: { [string]: boolean } = {}
	for _, item in content.items do
		for _, tag in each(item.tags) do
			tags[tag] = true
		end
	end
	local boosted: { [string]: boolean } = {}
	for _, recipe in content.recipes do
		if recipe.boosted then
			boosted[recipe.id] = true
		end
	end
	local unlocked: { [string]: boolean } = {}
	-- The highest tier of each building unlocked by the quests so far.
	local tiers: { [string]: number } = {}
	local before: string? = nil
	for layer, list in quests do
		for number, quest in list do
			local function problem(message: string)
				report(`layer {layer} quest {number}: {message}`)
			end
			local goal = quest.goal
			if (quest :: any).more ~= nil then
				problem("it has more than one goal")
			end
			if not isWhole(goal.count, 1) then
				problem("it asks for nothing")
			end
			local asks: string
			if goal.kind == "sell" then
				asks = if goal.by then `{goal.item} by {goal.by}` else goal.item
				if items[goal.item] == nil then
					problem(`no item is called {goal.item}`)
				end
				if goal.by ~= nil and goal.by ~= "belt" then
					problem(`nothing is sold by {goal.by}`)
				end
			elseif goal.kind == "sellTag" then
				asks = goal.tag
				if not tags[goal.tag] then
					problem(`no item is tagged {goal.tag}`)
				end
			else
				asks = `{goal.id} {goal.tier or 1}`
				local def = buildings[goal.id]
				if def == nil then
					problem(`no building is called {goal.id}`)
				elseif not unlocked[goal.id] then
					problem(`{goal.id} isn't unlocked yet`)
				elseif (goal.tier or 1) > (tiers[goal.id] or 1) then
					problem(`{goal.id} tier {goal.tier} isn't unlocked yet`)
				end
			end
			if asks == before and not quest.again then
				problem(`it asks for {asks} again`)
			elseif asks ~= before and quest.again then
				problem("it says it asks for the same as the quest before, but doesn't")
			end
			before = asks
			for _, step in each(quest.steps) do
				if not STEPS[step] then
					problem(`no step is called {step}`)
				end
			end
			for _, unlock in quest.unlocks do
				if unlock.kind == "building" then
					if buildings[unlock.id] == nil then
						problem(`no building is called {unlock.id}`)
					end
					unlocked[unlock.id] = true
				elseif unlock.kind == "tier" then
					local def = buildings[unlock.id]
					if def == nil or def.tiers[unlock.tier] == nil then
						problem(`{unlock.id} has no tier {unlock.tier}`)
					end
					tiers[unlock.id] = math.max(tiers[unlock.id] or 1, unlock.tier)
				elseif unlock.kind == "upgrade" then
					local levels = Upgrades[unlock.id]
					if levels == nil or levels[unlock.level] == nil then
						problem(`{unlock.id} has no level {unlock.level}`)
					end
				elseif unlock.kind == "track" then
					local levels = Upgrades[unlock.id]
					if levels == nil then
						problem(`no upgrade is called {unlock.id}`)
					elseif levels[unlock.level] == nil then
						problem(`{unlock.id} has no level {unlock.level}`)
					end
				elseif unlock.kind == "recipe" then
					if not boosted[unlock.id] then
						problem(`no boosted recipe is called {unlock.id}`)
					end
					unlocked[unlock.id] = true
				elseif unlock.kind == "hyperVein" then
					if unlock.rate <= 1 then
						problem("it makes Hyper Veins no likelier")
					end
				elseif unlock.kind == "finale" and (layer ~= #quests or number ~= #list) then
					problem("it isn't the last quest")
				elseif unlock.kind == "breakthrough" and (number ~= #list or unlock.layer ~= layer + 1) then
					problem(`it opens layer {unlock.layer}`)
				end
			end
		end
	end
	for _, def in content.buildings do
		if not def.outline and not unlocked[def.id] then
			report(`{def.id}: no quest unlocks it`)
		end
	end
	for id in boosted do
		if not unlocked[id] then
			report(`{id}: no quest unlocks it`)
		end
	end
	checkTracks(quests, report)
end

-- Returns what is wrong, as readable messages. Empty when nothing is.
local function validate(content: Types.Content, quests: { { Quests.Quest } }?): { string }
	local problems: { string } = {}
	local function report(message: string)
		table.insert(problems, message)
	end

	local items: Items = byId(content.items, "item", report)
	for _, item in content.items do
		if not isWhole(item.value, 1) then
			report(`{item.id}: its value isn't a whole number of at least 1`)
		end
	end
	checkVariants(content.variants, report)
	local buildings: Buildings = byId(content.buildings, "building", report)
	for _, def in content.buildings do
		checkBuilding(def, content, buildings, report)
	end
	byId(content.recipes, "recipe", report)
	for _, recipe in content.recipes do
		checkRecipe(recipe, items, buildings, report)
	end
	if #content.floors == 0 then
		report("there are no floors")
	end
	for number, floor in content.floors do
		checkFloor(number, floor, content, items, report)
	end
	checkSources(content, report)
	checkFuels(content, items, report)
	if quests then
		checkQuests(quests, content, items, buildings, report)
	end
	return problems
end

return validate
