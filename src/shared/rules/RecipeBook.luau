--!strict
-- What the Collection shows of an item: every way to get it (dug from rocks, made in a machine, or cracked out of a
-- Geode), what each takes and gives, and what it goes into. Worked out from the content tables. Also which items show
-- their recipe and name before they are found, and which item a quest card opens on.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Mining = require("./Mining")
local Types = require("../sim/Types")

export type Ingredient = { item: string, count: number }

export type Way = {
	kind: "dig" | "make" | "crack",
	-- The buildings or tools that do it: a machine, or a Drill and the pickaxe.
	by: { string },
	-- The primary ore identifies the rock even for a secondary drop in its cycle.
	nodeItem: string?,
	inputs: { Ingredient },
	-- How many of the item one go gives.
	count: number,
	-- For a crack, the chance of this item from one Geode, in parts per million: fine enough for the rarest gem.
	chance: number?,
	-- A boosted recipe, and its id.
	boosted: boolean,
	recipe: string?,
	-- A boosted recipe that a quest has yet to unlock, and that quest: its layer and number.
	locked: boolean?,
	unlockLayer: number?,
	unlockQuest: number?,
}

export type Page = {
	item: string,
	value: number,
	ways: { Way },
	-- What it goes into, in the order of the content.
	uses: { string },
}

local RecipeBook = {}

-- The nodes' items, and whether the pickaxe gets them too: a Geode's rock gives the pickaxe a gem instead.
local function dug(itemId: string): string?
	for _, floor in Content.floors do
		for _, node in floor.nodes do
			if node.item == itemId or (node.cycle ~= nil and table.find(node.cycle, itemId) ~= nil) then
				return node.item
			end
		end
	end
	return nil
end

local function makes(recipe: Types.RecipeDef, itemId: string): (number, number?)
	for _, output in recipe.outputs or {} :: { Ingredient } do
		if output.item == itemId then
			return output.count, nil
		end
	end
	local weighted = recipe.weighted
	if weighted then
		local total, mine = 0, 0
		for _, output in weighted do
			total += output.weight
			if output.item == itemId then
				mine += output.weight
			end
		end
		if mine > 0 then
			return 1, math.max(mine * 1_000_000 // total, 1)
		end
	end
	return 0, nil
end

-- The Geode Cracker's recipe that shows an item's chance: the one geodes crack by now, or for a gem they can't hold
-- yet, the first that has it, as a quest will unlock it.
local function crackRecipe(itemId: string, unlocked: { [string]: boolean }?): string?
	local now = Mining.geodeRecipe(unlocked)
	if (makes(Lookup.recipes[now], itemId)) > 0 then
		return now
	end
	for _, id in Content.handTools.geode.recipes do
		if (makes(Lookup.recipes[id], itemId)) > 0 then
			return id
		end
	end
	return nil
end

-- The quest that unlocks a boosted recipe: its layer and number. Nil when none does.
function RecipeBook.unlockedBy(recipeId: string): (number?, number?)
	for layer, quests in Content.quests do
		for number, quest in quests do
			for _, unlock: any in quest.unlocks do
				if unlock.kind == "recipe" and unlock.id == recipeId then
					return layer, number
				end
			end
		end
	end
	return nil, nil
end

-- Every way to get an item. A boosted recipe that `unlocked` doesn't have yet is listed last of all, marked locked with
-- the quest that unlocks it, and counts for nothing it goes into. Of the Geode Cracker's, only one shows: see
-- crackRecipe.
function RecipeBook.page(itemId: string, unlocked: { [string]: boolean }?): Page
	local ways: { Way } = {}
	local cracks = crackRecipe(itemId, unlocked)
	local nodeItem = dug(itemId)
	if nodeItem then
		local byHand = Lookup.items[itemId].kind ~= "geode"
		table.insert(ways, {
			kind = "dig",
			nodeItem = nodeItem,
			by = if byHand then { "drill", "pickaxe" } else { "drill" },
			inputs = {},
			count = 1,
			boosted = false,
		})
	end
	local later: { Way } = {}
	for _, recipe in Content.recipes do
		local locked = false
		if recipe.weighted then
			if recipe.id ~= cracks then
				continue
			end
		elseif recipe.boosted and not (unlocked and unlocked[recipe.id]) then
			locked = true
		end
		local count, chance = makes(recipe, itemId)
		if count > 0 then
			local layer, number = nil, nil
			if locked then
				layer, number = RecipeBook.unlockedBy(recipe.id)
			end
			table.insert(if locked then later else ways, {
				kind = if chance then "crack" else "make",
				-- A gem also comes out of a Geode's rock, by hand.
				by = if chance then { recipe.machine, "pickaxe" } else { recipe.machine },
				inputs = recipe.inputs,
				count = count,
				chance = chance,
				boosted = recipe.boosted == true and not recipe.weighted,
				recipe = recipe.id,
				locked = if locked then true else nil,
				unlockLayer = layer,
				unlockQuest = number,
			})
		end
	end
	for _, way in later do
		table.insert(ways, way)
	end
	local uses: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, recipe in Content.recipes do
		if recipe.boosted and not (unlocked and unlocked[recipe.id]) then
			continue
		end
		local takes = false
		for _, input in recipe.inputs do
			takes = takes or input.item == itemId
		end
		if takes then
			for _, output in recipe.outputs or {} :: { Ingredient } do
				seen[output.item] = true
			end
			for _, output in recipe.weighted or {} :: { { item: string, weight: number } } do
				seen[output.item] = true
			end
		end
	end
	for _, item in Content.items do
		if seen[item.id] then
			table.insert(uses, item.id)
		end
	end
	local def = Lookup.items[itemId]
	return { item = itemId, value = if def then def.value else 0, ways = ways, uses = uses }
end

-- A boosted recipe in pictures, for the tip when a quest unlocks it: what goes in, and what comes out and how many.
export type Line = { recipe: string, inputs: { string }, output: string, count: number }

-- The boosted recipes in `now` that weren't in `before`, as lines, in the order of `now`. None on `first`, the message on
-- joining, as those were unlocked before. None for one that only changes chances, such as the rarer gems.
function RecipeBook.newLines(before: { [string]: boolean }, now: { string }, first: boolean): { Line }
	local lines: { Line } = {}
	if first then
		return lines
	end
	for _, id in now do
		local recipe = Lookup.recipes[id]
		local made = if recipe and recipe.outputs then recipe.outputs[1] else nil
		if not before[id] and made then
			local inputs = {}
			for _, input in recipe.inputs do
				table.insert(inputs, input.item)
			end
			table.insert(lines, { recipe = id, inputs = inputs, output = made.item, count = made.count })
		end
	end
	return lines
end

-- What the player may see of an item in the Collection.
export type Seen = {
	-- Its picture in colour: only once it has been found, so finding it is still a moment.
	found: boolean,
	-- Its name, under a dark shape until it is found.
	named: boolean,
	-- How to get it, with the real pictures and names of what goes in.
	recipe: boolean,
}

-- What the player knows: the items found, the deepest layer reached, and what the current Core Quest and Rush Quest
-- ask for by name.
export type Knowledge = { found: { [string]: boolean }, reached: number, asked: { [string]: boolean } }

-- Recipes are never a secret. An item shows how to get it once it has been found, when its layer has been reached, or
-- when a quest asks for it, whatever layer it is on. Only a gem keeps its name a secret until it is found, as finding
-- one is the surprise; how to get one (crack Geodes) still shows.
function RecipeBook.seen(itemId: string, knowledge: Knowledge): Seen
	local def = Lookup.items[itemId]
	local found = knowledge.found[itemId] == true
	local asked = knowledge.asked[itemId] == true
	local reached = def ~= nil and def.layer <= knowledge.reached
	return {
		found = found,
		named = found or asked or (reached and def.kind ~= "gem"),
		recipe = found or asked or reached,
	}
end

-- The item something asks for: itself, or the first item with a tag ("gem" is the first gem). Nil when there is none.
function RecipeBook.itemFor(itemOrTag: string): string?
	if Lookup.items[itemOrTag] then
		return itemOrTag
	end
	for _, item in Content.items do
		if table.find(item.tags or {}, itemOrTag) or item.kind == itemOrTag then
			return item.id
		end
	end
	return nil
end

-- What the current quests ask for by name, for RecipeBook.seen. A quest for any of a kind, such as any Gem, names none.
function RecipeBook.asked(goals: { string? }): { [string]: boolean }
	local asked: { [string]: boolean } = {}
	for _, goal in goals do
		if goal and Lookup.items[goal] then
			asked[goal] = true
		end
	end
	return asked
end

-- Which item tapping a quest's card opens the Collection on: how to make what it asks for. Nil once the quest is done,
-- as its card then does something else.
function RecipeBook.questTarget(quest: { itemId: string, ready: boolean?, [string]: any }?): string?
	if quest == nil or quest.ready then
		return nil
	end
	return RecipeBook.itemFor(quest.itemId)
end

-- The layer an ingredient comes from, when that isn't the layer of what it goes into, such as the Sun Bars from Layer 1
-- in a Solar Crown on Layer 3. Nil when it's the same layer.
function RecipeBook.fromLayer(ingredient: string, into: string): number?
	local from, to = Lookup.items[ingredient], Lookup.items[into]
	if from == nil or to == nil or from.layer == to.layer then
		return nil
	end
	return from.layer
end

-- The item the screen opens on: the one asked for, else what the current quest asks for (the first gem for any Gem),
-- else the first item.
function RecipeBook.opening(focus: string?, order: { itemId: string, [string]: any }?): string
	if focus and Lookup.items[focus] then
		return focus
	end
	local asked = if order then RecipeBook.itemFor(order.itemId) else nil
	return asked or Content.items[1].id
end

return RecipeBook
