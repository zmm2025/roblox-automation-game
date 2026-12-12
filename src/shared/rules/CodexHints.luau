--!strict
-- What an undiscovered Codex entry says about where to find it, when the game knows: crack Geodes for a gem, dig a
-- node for an ore, make it in a machine for a part. Pure, so that it can be tested.
--   CodexHints.of("gem_rare")        --> "crackGeodes", {}
--   CodexHints.text("sunstone_bar")  --> "Make it in a Forge!"

local Codex = require("./Codex")
local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Strings = require("../content/Strings")
local Text = require("../util/Text")

local CodexHints = {}

-- The key in Strings.codex.hints for an item, with what goes in its placeholders.
function CodexHints.of(itemId: string): (string, { [string]: string | number })
	local item = Lookup.items[itemId]
	if item == nil then
		return "unknown", {}
	end
	local maker = Codex.maker(itemId)
	local by = maker.by
	if item.kind == "geode" then
		return "drillGeode", { layer = item.layer }
	elseif table.find(by, "drill") then
		return "mineOre", { layer = item.layer }
	end
	local machine = by[1]
	if machine == nil or machine == "pickaxe" then
		return "unknown", {}
	end
	for _, recipe in Content.recipes do
		if recipe.machine == machine and recipe.weighted then
			for _, entry in recipe.weighted do
				if entry.item == itemId then
					return "crackGeodes", {}
				end
			end
		end
	end
	local name = (Strings.buildings :: any)[machine]
	return "makeIn", { machine = if name then name.name else machine }
end

-- What to say, filled in.
function CodexHints.text(itemId: string): string
	local key, values = CodexHints.of(itemId)
	return Text.fill((Strings.codex.hints :: any)[key], values)
end

return CodexHints
