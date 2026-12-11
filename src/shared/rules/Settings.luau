--!strict
-- What a building can be set to: a Sorter's filter, a Cargo Tube's colour channel, and an Item Lift's direction.

local Catalog = require("../sim/Catalog")
local Content = require("../content/Content")
local Lookup = require("./Lookup")

type Choice = { id: string, layer: number, gem: boolean, index: number }

local Settings = {
	-- How many colour channels Cargo Tubes have.
	CHANNELS = 8,
	-- A Sorter's config for "any rare variant", and for no filter.
	ANY_VARIANT = Catalog.ANY_VARIANT,
	NO_FILTER = 0,
}

-- Whether a building of this type may have this config. Tubes take 0 as channel 1.
function Settings.isValid(typeId: string, config: number): boolean
	local def = Lookup.buildings[typeId]
	if def == nil or type(config) ~= "number" or config % 1 ~= 0 then
		return false
	end
	local kind = def.kind
	if kind == "tube_in" or kind == "tube_out" then
		return config >= 0 and config <= Settings.CHANNELS
	elseif kind == "sorter" then
		return config == Settings.NO_FILTER or config == Settings.ANY_VARIANT or Content.items[config] ~= nil
	elseif kind == "lift" then
		return config == 0 or config == 1
	end
	return config == 0
end

-- Whether players can change a building's setting once it's placed.
function Settings.isConfigurable(typeId: string): boolean
	local def = Lookup.buildings[typeId]
	local kind = def and def.kind
	return kind == "sorter" or kind == "tube_in" or kind == "tube_out"
end

-- A tube's channel, from 1 to CHANNELS.
function Settings.channel(config: number): number
	return if config >= 1 and config <= Settings.CHANNELS then config else 1
end

-- What a Sorter filters, as the id a saved layout uses, or nil for nothing.
function Settings.filterId(config: number): string?
	if config == Settings.ANY_VARIANT then
		return Catalog.ANY_VARIANT_FILTER
	end
	local item = Content.items[config]
	return if item then item.id else nil
end

-- A Sorter's config for an item id or "any_variant". Nil for one that isn't in the game.
function Settings.filterConfig(filter: string): number?
	if filter == Catalog.ANY_VARIANT_FILTER then
		return Settings.ANY_VARIANT
	end
	for index, item in Content.items do
		if item.id == filter then
			return index
		end
	end
	return nil
end

-- The items a Sorter can be set to by a player who has reached `deepest`: the newest layer's first, and gems last.
function Settings.filterChoices(deepest: number): { string }
	local list: { Choice } = {}
	for index, item in Content.items do
		if item.layer <= deepest then
			table.insert(list, { id = item.id, layer = item.layer, gem = item.kind == "gem", index = index })
		end
	end
	table.sort(list, function(a, b)
		if a.gem ~= b.gem then
			return not a.gem
		elseif a.layer ~= b.layer then
			return a.layer > b.layer
		end
		return a.index < b.index
	end)
	local ids: { string } = {}
	for _, entry in list do
		table.insert(ids, entry.id)
	end
	return ids
end

return Settings
