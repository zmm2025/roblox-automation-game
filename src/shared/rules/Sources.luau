--!strict
-- Where an item comes from: the layer whose floor makes it. For an ore, the first layer with a rock that gives it. For
-- something made, the deepest layer that one of what goes into it comes from, as that is where it can first be made.

local Content = require("../content/Content")

local Sources = {}

-- The items that Drills dig out of rocks. Nothing else makes them.
Sources.dug = {} :: { [string]: boolean }
for _, floor in Content.floors do
	for _, node in floor.nodes do
		Sources.dug[node.item] = true
		for _, item in (node :: any).cycle or {} do
			Sources.dug[item] = true
		end
	end
end

local memo: { [string]: number | false } = {}

-- The layer that makes an item. Nil for what no floor makes, such as gems, which come out of Geodes on several.
function Sources.layerOf(item: string): number?
	local known = memo[item]
	if known ~= nil then
		return if known == false then nil else known :: number
	end
	-- Stops a recipe that leads back to the same item going round for ever.
	memo[item] = false
	local found: number? = nil
	for number, floor in Content.floors do
		for _, node in floor.nodes :: { any } do
			if found == nil and (node.item == item or (node.cycle and table.find(node.cycle, item))) then
				found = number
			end
		end
	end
	if found == nil then
		for _, recipe: any in Content.recipes do
			if recipe.boosted then
				continue
			end
			for _, output in recipe.outputs or {} do
				if output.item == item then
					for _, input in recipe.inputs do
						local from = Sources.layerOf(input.item)
						if from and (found == nil or from > (found :: number)) then
							found = from
						end
					end
				end
			end
		end
	end
	memo[item] = found or false
	return found
end

-- What goes into an item that a layer above its own makes, so that it has to be brought down: Glowglass, for a Prism
-- Lantern. Nil when it is all made on one layer.
function Sources.fromAbove(item: string): string?
	local own = Sources.layerOf(item)
	for _, recipe: any in Content.recipes do
		for _, output in if recipe.boosted then {} else recipe.outputs or {} do
			if output.item == item then
				for _, input in recipe.inputs do
					local from = Sources.layerOf(input.item)
					if own and from and from < own then
						return input.item
					end
				end
			end
		end
	end
	return nil
end

return Sources
