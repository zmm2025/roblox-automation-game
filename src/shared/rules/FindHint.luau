--!strict
-- How to find an item the player hasn't found yet, for the Codex: a key into Strings.codex.hints, worked out from the
-- content tables. An ore is mined from its rocks, a Geode is drilled from the dark rocks, a gem is cracked out of a Geode,
-- a machine's product is made in that machine, and anything else only comes from events.

local Content = require("../content/Content")
local Lookup = require("./Lookup")

local FindHint = {}

export type Key = "ore" | "geode" | "gem" | "made" | "event"

-- Whether a floor's node gives the item.
local function dug(itemId: string): boolean
	for _, floor in Content.floors do
		for _, node in floor.nodes do
			if node.item == itemId or (node.cycle ~= nil and table.find(node.cycle, itemId) ~= nil) then
				return true
			end
		end
	end
	return false
end

-- The machine whose plain recipe makes the item, if one does.
local function machineOf(itemId: string): string?
	for _, recipe in Content.recipes do
		if not recipe.boosted then
			for _, output in recipe.outputs or {} :: { { item: string, count: number } } do
				if output.item == itemId then
					return recipe.machine
				end
			end
			for _, output in recipe.weighted or {} :: { { item: string, weight: number } } do
				if output.item == itemId then
					return recipe.machine
				end
			end
		end
	end
	return nil
end

-- The hint's key, and for a machine's product, the machine's id.
function FindHint.of(itemId: string): (Key, string?)
	local item = Lookup.items[itemId]
	if item and item.kind == "gem" then
		return "gem", machineOf(itemId)
	elseif item and item.kind == "geode" and dug(itemId) then
		return "geode", nil
	elseif dug(itemId) then
		return "ore", nil
	end
	local machine = machineOf(itemId)
	if machine then
		return "made", machine
	end
	return "event", nil
end

return FindHint
