--!strict

local Types = require("../sim/Types")

local GEM = { "gem" }

local Items: { Types.ItemDef } = {
	{ id = "sunstone_ore", layer = 1, kind = "ore", value = 2 },
	{ id = "sunstone_bar", layer = 1, kind = "part", value = 8 },
	{ id = "sporeglass_ore", layer = 2, kind = "ore", value = 3 },
	{ id = "glowglass", layer = 2, kind = "part", value = 11 },
	{ id = "geode", layer = 2, kind = "geode", value = 2 },
	{ id = "gem_common", layer = 2, kind = "gem", rarity = "common", tags = GEM, value = 7 },
	{ id = "gem_uncommon", layer = 2, kind = "gem", rarity = "uncommon", tags = GEM, value = 17 },
	{ id = "gem_rare", layer = 2, kind = "gem", rarity = "rare", tags = GEM, value = 50 },
	{ id = "prism_ore", layer = 3, kind = "ore", value = 5 },
	{ id = "prism_lens", layer = 3, kind = "part", value = 13 },
	{ id = "sun_prism", layer = 3, kind = "product", value = 40 },
	{ id = "glow_lantern", layer = 3, kind = "product", value = 57 },
	-- The rarer gems, which Geodes hold once a layer 3 quest unlocks them.
	{ id = "gem_epic", layer = 3, kind = "gem", rarity = "epic", tags = GEM, value = 170 },
	{ id = "gem_legendary", layer = 3, kind = "gem", rarity = "legendary", tags = GEM, value = 1_000 },
	{ id = "gem_mythic", layer = 3, kind = "gem", rarity = "mythic", tags = GEM, value = 7_000 },
	{ id = "gem_secret", layer = 3, kind = "gem", rarity = "secret", tags = GEM, value = 80_000 },
	{ id = "ember_ore", layer = 4, kind = "ore", value = 20 },
	{ id = "ember_ingot", layer = 4, kind = "part", value = 50 },
	{ id = "magma_cell", layer = 4, kind = "fuel", value = 80 },
	{ id = "heat_engine", layer = 4, kind = "product", value = 375 },
	{ id = "voltite_ore", layer = 5, kind = "ore", value = 60 },
	{ id = "bolt_crystal", layer = 5, kind = "fuel", value = 85 },
	{ id = "volt_coil", layer = 5, kind = "part", value = 150 },
	{ id = "storm_battery", layer = 5, kind = "product", value = 1_500 },
	{ id = "stardust", layer = 6, kind = "ore", value = 200 },
	{ id = "starsteel", layer = 6, kind = "part", value = 500 },
	{ id = "pocket_star", layer = 6, kind = "product", value = 6_250 },
}

return Items
