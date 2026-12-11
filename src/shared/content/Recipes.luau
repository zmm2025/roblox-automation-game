--!strict

local Types = require("../sim/Types")

-- A machine starts the first of its recipes that it has everything for.
local Recipes: { Types.RecipeDef } = {
	{
		id = "forge_sunstone_bar",
		machine = "forge",
		inputs = { { item = "sunstone_ore", count = 1 } },
		outputs = { { item = "sunstone_bar", count = 1 } },
		ticks = 20,
	},
	{
		id = "forge_glowglass",
		machine = "forge",
		inputs = { { item = "sporeglass_ore", count = 1 } },
		outputs = { { item = "glowglass", count = 1 } },
		ticks = 20,
	},
	{
		id = "forge_prism_lens",
		machine = "forge",
		inputs = { { item = "prism_ore", count = 1 } },
		outputs = { { item = "prism_lens", count = 1 } },
		ticks = 20,
	},
	{
		id = "crack_geode",
		machine = "cracker",
		inputs = { { item = "geode", count = 1 } },
		weighted = {
			{ item = "gem_common", weight = 6_000 },
			{ item = "gem_uncommon", weight = 2_500 },
			{ item = "gem_rare", weight = 1_000 },
			{ item = "gem_epic", weight = 400 },
			{ item = "gem_legendary", weight = 90 },
			{ item = "gem_mythic", weight = 9 },
			{ item = "gem_secret", weight = 1 },
		},
		ticks = 20,
	},
	{
		id = "assemble_sun_prism",
		machine = "assembler",
		inputs = { { item = "prism_lens", count = 1 }, { item = "sunstone_bar", count = 2 } },
		outputs = { { item = "sun_prism", count = 1 } },
		ticks = 20,
	},
	{
		id = "assemble_glow_lantern",
		machine = "assembler",
		inputs = { { item = "prism_lens", count = 1 }, { item = "glowglass", count = 1 } },
		outputs = { { item = "glow_lantern", count = 1 } },
		ticks = 20,
	},
}

return Recipes
