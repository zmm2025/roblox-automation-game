--!strict
-- Content in the form the simulation uses: ids become their position in the content lists, and lookups are ready made.

local Grid = require("./Grid")
local Types = require("./Types")

-- An item and its variant as one number. A lane's items add the side they came in from, times SIDE.
local VARIANT = 1024
local SIDE = 16384

export type Recipe = {
	index: number,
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
	fuels: { [number]: number },
	-- Whether it sends on what it can't use. Only machines and generators can.
	passThrough: boolean,
	power: number,
	powerDraw: number,
}

export type Node = { x: number, z: number, item: number, rich: boolean }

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
		inputs = {},
		need = {},
		outputs = {},
		outputCount = 0,
		rolls = nil,
		rollTotal = 0,
		goal = def.ticks * 1000,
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
	return recipe
end

local function compileBuilding(def: Types.BuildingDef, index: number, itemIndex: { [string]: number }): Building
	local fuels = {}
	for id, ticks in def.fuels or {} :: { [string]: number } do
		fuels[find(itemIndex, id, "item")] = ticks
	end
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
		power = def.power or 0,
		powerDraw = def.powerDraw or 0,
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
		local node: Node = {
			x = nodeDef.x,
			z = nodeDef.z,
			item = find(itemIndex, nodeDef.item, "item"),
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
	assert(#content.recipes <= 255, "at most 255 recipes are supported")
	assert(#content.floors <= 15, "at most 15 floors are supported")

	local buildings: { Building } = {}
	local byId = {}
	for index, def in content.buildings do
		local building = compileBuilding(def, index, itemIndex)
		buildings[index] = building
		byId[def.id] = building
	end

	local recipes = {}
	for index, def in content.recipes do
		local recipe = compileRecipe(def, index, itemIndex)
		recipes[index] = recipe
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
	}, 0, itemIndex)

	return {
		content = content,
		itemIndex = itemIndex,
		variantIndex = variantIndex,
		buildings = buildings,
		byId = byId,
		core = core,
		recipes = recipes,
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
