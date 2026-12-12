--!strict
-- What the Recipes screen shows of an item: every way to get it (dug from rocks, made in a machine, or cracked out of a
-- Geode), what each takes and gives, and what it goes into. Worked out from the content tables.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Types = require("../sim/Types")

export type Ingredient = { item: string, count: number }

export type Way = {
	kind: "dig" | "make" | "crack",
	-- The buildings or tools that do it: a machine, or a Drill and the pickaxe.
	by: { string },
	inputs: { Ingredient },
	-- How many of the item one go gives.
	count: number,
	-- For a crack, the chance of this item from one Geode, in permille.
	chance: number?,
	-- A boosted recipe, and its id.
	boosted: boolean,
	recipe: string?,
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
local function dug(itemId: string): (boolean, boolean)
	local isDug, byHand = false, false
	for _, floor in Content.floors do
		for _, node in floor.nodes do
			if node.item == itemId or (node.cycle ~= nil and table.find(node.cycle, itemId) ~= nil) then
				isDug = true
				byHand = byHand or Lookup.items[itemId].kind ~= "geode"
			end
		end
	end
	return isDug, byHand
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
			return 1, math.max(mine * 1000 // total, 1)
		end
	end
	return 0, nil
end

-- Every way to get an item. Boosted recipes are left out until `unlocked` has them.
function RecipeBook.page(itemId: string, unlocked: { [string]: boolean }?): Page
	local ways: { Way } = {}
	local isDug, byHand = dug(itemId)
	if isDug then
		table.insert(ways, {
			kind = "dig",
			by = if byHand then { "drill", "pickaxe" } else { "drill" },
			inputs = {},
			count = 1,
			boosted = false,
		})
	end
	for _, recipe in Content.recipes do
		if recipe.boosted and not (unlocked and unlocked[recipe.id]) then
			continue
		end
		local count, chance = makes(recipe, itemId)
		if count > 0 then
			table.insert(ways, {
				kind = if chance then "crack" else "make",
				-- A gem also comes out of a Geode's rock, by hand.
				by = if chance then { recipe.machine, "pickaxe" } else { recipe.machine },
				inputs = recipe.inputs,
				count = count,
				chance = chance,
				boosted = recipe.boosted == true,
				recipe = recipe.id,
			})
		end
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

-- The item the screen opens on: the one asked for, else what the current quest asks for (the first gem for any Gem),
-- else the first item.
function RecipeBook.opening(focus: string?, order: { itemId: string, [string]: any }?): string
	if focus and Lookup.items[focus] then
		return focus
	end
	if order then
		if Lookup.items[order.itemId] then
			return order.itemId
		end
		for _, item in Content.items do
			if table.find(item.tags or {}, order.itemId) or item.kind == order.itemId then
				return item.id
			end
		end
	end
	return Content.items[1].id
end

return RecipeBook
