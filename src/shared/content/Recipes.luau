--!strict

local Types = require("../sim/Types")

-- A machine takes only what its recipes use, and starts one that it has everything for: a boosted one first, or else the
-- one that uses what has waited longest. All of them take half as long as a Drill takes for an ore, so a machine keeps
-- up with two Drills of its own Mk.
local Recipes: { Types.RecipeDef } = {
	{
		id = "forge_sunstone_bar",
		machine = "forge",
		inputs = { { item = "sunstone_ore", count = 1 } },
		outputs = { { item = "sunstone_bar", count = 1 } },
		ticks = 10,
	},
	{
		id = "forge_glowglass",
		machine = "forge",
		inputs = { { item = "sporeglass_ore", count = 1 } },
		outputs = { { item = "glowglass", count = 1 } },
		ticks = 10,
	},
	{
		id = "forge_prism_lens",
		machine = "forge",
		inputs = { { item = "prism_ore", count = 1 } },
		outputs = { { item = "prism_lens", count = 1 } },
		ticks = 10,
	},
	-- At first a Geode holds one of three gems. A layer 3 quest unlocks the rarer ones, below.
	{
		id = "crack_geode",
		machine = "cracker",
		inputs = { { item = "geode", count = 1 } },
		weighted = {
			{ item = "gem_common", weight = 6_300 },
			{ item = "gem_uncommon", weight = 2_650 },
			{ item = "gem_rare", weight = 1_050 },
		},
		ticks = 10,
	},
	{
		id = "crack_geode_rare",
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
		ticks = 10,
		boosted = true,
	},
	-- The first thing a Crafter makes takes two things from its own floor: half a Drill's ore, and the other half once a
	-- Forge has made it Prism Crystals. Bringing things from another floor comes after, with Prism Lanterns.
	{
		id = "assemble_sun_prism",
		machine = "assembler",
		inputs = { { item = "prism_lens", count = 1 }, { item = "prism_ore", count = 1 } },
		outputs = { { item = "sun_prism", count = 1 } },
		ticks = 10,
	},
	{
		id = "assemble_glow_lantern",
		machine = "assembler",
		inputs = { { item = "prism_lens", count = 1 }, { item = "glowglass", count = 1 } },
		outputs = { { item = "glow_lantern", count = 1 } },
		ticks = 10,
	},
	{
		id = "forge_ember_ingot",
		machine = "forge",
		inputs = { { item = "ember_ore", count = 1 } },
		outputs = { { item = "ember_ingot", count = 1 } },
		ticks = 10,
	},
	{
		id = "assemble_magma_cell",
		machine = "assembler",
		inputs = { { item = "ember_ore", count = 2 } },
		outputs = { { item = "magma_cell", count = 1 } },
		ticks = 10,
	},
	{
		id = "assemble_heat_engine",
		machine = "assembler",
		inputs = { { item = "ember_ingot", count = 2 }, { item = "glow_lantern", count = 1 } },
		outputs = { { item = "heat_engine", count = 1 } },
		ticks = 10,
	},
	{
		id = "forge_volt_coil",
		machine = "forge",
		inputs = { { item = "voltite_ore", count = 1 } },
		outputs = { { item = "volt_coil", count = 1 } },
		ticks = 10,
	},
	{
		id = "assemble_storm_battery",
		machine = "assembler",
		inputs = { { item = "volt_coil", count = 2 }, { item = "heat_engine", count = 1 } },
		outputs = { { item = "storm_battery", count = 1 } },
		ticks = 10,
	},
	{
		id = "forge_starsteel",
		machine = "forge",
		inputs = { { item = "stardust", count = 1 } },
		outputs = { { item = "starsteel", count = 1 } },
		ticks = 10,
	},
	{
		id = "assemble_pocket_star",
		machine = "assembler",
		inputs = { { item = "starsteel", count = 2 }, { item = "storm_battery", count = 1 } },
		outputs = { { item = "pocket_star", count = 1 } },
		ticks = 10,
	},

	-- Off until a quest unlocks them. A machine prefers these to the rest.
	-- Sun Bars from layer 1 make twice as many Solar Crowns as Prism Ore does, once layer 3's visit back there has grown
	-- the Sun Bar floor.
	{
		id = "boost_sun_prism",
		machine = "assembler",
		inputs = { { item = "prism_lens", count = 1 }, { item = "sunstone_bar", count = 1 } },
		outputs = { { item = "sun_prism", count = 2 } },
		ticks = 10,
		boosted = true,
	},
	{
		id = "boost_volt_coil",
		machine = "assembler",
		inputs = { { item = "voltite_ore", count = 1 }, { item = "bolt_crystal", count = 1 } },
		outputs = { { item = "volt_coil", count = 2 } },
		ticks = 10,
		boosted = true,
	},
	{
		id = "boost_magma_cell",
		machine = "assembler",
		inputs = { { item = "ember_ore", count = 1 }, { item = "bolt_crystal", count = 1 } },
		outputs = { { item = "magma_cell", count = 3 } },
		ticks = 10,
		boosted = true,
	},
	-- Sun Bars from layer 1 make twice as much Starsteel as a Forge does from Stardust, once layer 6's visit back there has
	-- grown the Sun Bar floor again.
	{
		id = "boost_starsteel",
		machine = "assembler",
		inputs = { { item = "stardust", count = 1 }, { item = "sunstone_bar", count = 1 } },
		outputs = { { item = "starsteel", count = 2 } },
		ticks = 10,
		boosted = true,
	},
}

return Recipes
