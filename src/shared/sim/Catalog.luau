--!strict
-- Content in the form the simulation uses: ids become their position in the content lists, and lookups are ready made.

local Grid = require("./Grid")
local Types = require("./Types")

-- An item and its variant as one number. A lane's items add the side they came in from, times SIDE.
local VARIANT = 1024
local SIDE = 16384

export type Recipe = {
	index: number,
	id: string,
	inputs: { { item: number, count: number } },
	-- Amount needed, by item.
	need: { [number]: number },
	-- The items made, one entry each. Empty when rolled.
	outputs: { number },
	outputCount: number,
	-- Rolled outputs: the first one whose `below` is over the roll.
	rolls: { { item: number, below: number } }?,
	rollTotal: number,
	-- Work to finish one craft.
	goal: number,
	-- The most its machine's output buffer ever holds: room for what it makes and one item passing through.
	room: number,
	boosted: boolean,
}

export type Building = {
	index: number,
	id: string,
	kind: Types.BuildingKind,
	width: number,
	depth: number,
	tiers: { Types.TierDef },
	recipes: { Recipe },
	-- Any recipe is rolled.
	rolled: boolean,
	-- Generators: burn time in ticks, by item.
	fuels: { [number]: number },
	-- Whether it sends on what it can't use. Only machines and generators can.
	passThrough: boolean,
}

export type Node = { x: number, z: number, item: number, cycle: { number }?, rich: boolean }

export type Floor = {
	-- By cell key.
	nodes: { [number]: Node },
	blocked: { [number]: boolean },
}

export type Catalog = {
	content: Types.Content,
	itemIndex: { [string]: number },
	variantIndex: { [string]: number },
	buildings: { Building },
	byId: { [string]: Building },
	core: Building,
	recipes: { Recipe },
	recipeById: { [string]: Recipe },
	floors: { Floor },
	-- Cash by item + variant * VARIANT.
	values: { [number]: number },
}

local Catalog = {
	VARIANT = VARIANT,
	SIDE = SIDE,
	-- What a sorter's config holds to match every item with a variant.
	ANY_VARIANT = 0x8000,
	ANY_VARIANT_FILTER = "any_variant",
	-- What a machine's output buffer holds, unless its recipe needs more.
	OUTPUT_CAPACITY = 2,
}

local function indexOf(list: { any }, what: string, most: number): { [string]: number }
	assert(#list <= most, `at most {most} {what}s are supported`)
	local index = {}
	for i, entry in list do
		assert(index[entry.id] == nil, `two {what}s are called {entry.id}`)
		index[entry.id] = i
	end
	return index
end

local function find(index: { [string]: number }, id: string, what: string): number
	local found = index[id]
	if found == nil then
		error(`no {what} is called {id}`)
	end
	return found
end

local function compileRecipe(def: Types.RecipeDef, index: number, itemIndex: { [string]: number }): Recipe
	local recipe: Recipe = {
		index = index,
		id = def.id,
		inputs = {},
		need = {},
		outputs = {},
		outputCount = 0,
		rolls = nil,
		rollTotal = 0,
		goal = def.ticks * 1000,
		room = 0,
		boosted = def.boosted == true,
	}
	for _, input in def.inputs do
		local item = find(itemIndex, input.item, "item")
		table.insert(recipe.inputs, { item = item, count = input.count })
		recipe.need[item] = input.count
	end
	if def.weighted then
		local rolls = {}
		for _, entry in def.weighted do
			recipe.rollTotal += entry.weight
			table.insert(rolls, { item = find(itemIndex, entry.item, "item"), below = recipe.rollTotal })
		end
		recipe.rolls = rolls
		recipe.outputCount = 1
	end
	if def.outputs then
		for _, output in def.outputs do
			local item = find(itemIndex, output.item, "item")
			for _ = 1, output.count do
				table.insert(recipe.outputs, item)
			end
			recipe.outputCount += output.count
		end
	end
	recipe.room = math.max(Catalog.OUTPUT_CAPACITY, recipe.outputCount + 1)
	return recipe
end

local function compileBuilding(def: Types.BuildingDef, index: number, fuels: { [number]: number }): Building
	assert(#def.tiers >= 1 and #def.tiers <= 4, `{def.id} needs 1 to 4 tiers`)
	return {
		index = index,
		id = def.id,
		kind = def.kind,
		width = def.width,
		depth = def.depth,
		tiers = def.tiers,
		recipes = {},
		rolled = false,
		fuels = fuels,
		passThrough = (def.kind == "machine" or def.kind == "generator") and def.passThrough ~= false,
	}
end

local function compileFloor(def: Types.FloorDef, nodeSize: number, itemIndex: { [string]: number }): Floor
	local floor: Floor = { nodes = {}, blocked = {} }
	for _, rect in def.blocked do
		for x = rect.x, rect.x + rect.width - 1 do
			for z = rect.z, rect.z + rect.depth - 1 do
				floor.blocked[Grid.cell(x, z)] = true
			end
		end
	end
	for _, nodeDef in def.nodes do
		local cycle: { number }? = nil
		if nodeDef.cycle then
			local items: { number } = {}
			for i, id in nodeDef.cycle do
				items[i] = find(itemIndex, id, "item")
			end
			assert(#items >= 1 and #items <= 255, "a node's cycle needs 1 to 255 items")
			cycle = items
		end
		local node: Node = {
			x = nodeDef.x,
			z = nodeDef.z,
			item = find(itemIndex, nodeDef.item, "item"),
			cycle = cycle,
			rich = nodeDef.rich == true,
		}
		for x = node.x, node.x + nodeSize - 1 do
			for z = node.z, node.z + nodeSize - 1 do
				floor.nodes[Grid.cell(x, z)] = node
			end
		end
	end
	return floor
end

local function compile(content: Types.Content): Catalog
	local itemIndex = indexOf(content.items, "item", VARIANT - 1)
	local variantIndex = indexOf(content.variants, "variant", SIDE // VARIANT - 1)
	local buildingIndex = indexOf(content.buildings, "building", 255)
	assert(#content.floors <= 15, "at most 15 floors are supported")

	local fuels: { [number]: number } = {}
	for id, ticks in content.fuels do
		fuels[find(itemIndex, id, "item")] = ticks
	end

	local buildings: { Building } = {}
	local byId = {}
	for index, def in content.buildings do
		local building = compileBuilding(def, index, fuels)
		buildings[index] = building
		byId[def.id] = building
	end

	indexOf(content.recipes, "recipe", 255)
	local recipes: { Recipe } = {}
	local recipeById: { [string]: Recipe } = {}
	for index, def in content.recipes do
		local recipe = compileRecipe(def, index, itemIndex)
		recipes[index] = recipe
		recipeById[def.id] = recipe
		local machine = buildings[find(buildingIndex, def.machine, "building")]
		table.insert(machine.recipes, recipe)
		machine.rolled = machine.rolled or recipe.rolls ~= nil
	end

	local floors = {}
	for index, def in content.floors do
		floors[index] = compileFloor(def, content.nodeSize, itemIndex)
	end

	local values = {}
	for item, itemDef in content.items do
		for variant, variantDef in content.variants do
			values[item + variant * VARIANT] = itemDef.value * variantDef.multiplier
		end
	end

	local core = compileBuilding({
		id = "core",
		kind = "seller",
		width = content.core.width,
		depth = content.core.depth,
		tiers = { {} },
	}, 0, fuels)

	return {
		content = content,
		itemIndex = itemIndex,
		variantIndex = variantIndex,
		buildings = buildings,
		byId = byId,
		core = core,
		recipes = recipes,
		recipeById = recipeById,
		floors = floors,
		values = values,
	}
end

local compiled: { [Types.Content]: Catalog } = setmetatable({}, { __mode = "k" }) :: any

-- Compiles content, once per table. Errors when the content is inconsistent.
function Catalog.of(content: Types.Content): Catalog
	local catalog = compiled[content]
	if catalog == nil then
		catalog = compile(content)
		compiled[content] = catalog
	end
	return catalog
end

return Catalog
