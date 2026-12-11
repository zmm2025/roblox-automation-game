--!strict

local Types = require("../sim/Types")

local GEM = { "gem" }

local Items: { Types.ItemDef } = {
	{ id = "sunstone_ore", layer = 1, kind = "ore", value = 2 },
	{ id = "sunstone_bar", layer = 1, kind = "part", value = 8 },
	{ id = "sporeglass_ore", layer = 2, kind = "ore", value = 8 },
	{ id = "glowglass", layer = 2, kind = "part", value = 32 },
	{ id = "geode", layer = 2, kind = "geode", value = 5 },
	{ id = "gem_common", layer = 2, kind = "gem", rarity = "common", tags = GEM, value = 20 },
	{ id = "gem_uncommon", layer = 2, kind = "gem", rarity = "uncommon", tags = GEM, value = 50 },
	{ id = "gem_rare", layer = 2, kind = "gem", rarity = "rare", tags = GEM, value = 150 },
	{ id = "gem_epic", layer = 2, kind = "gem", rarity = "epic", tags = GEM, value = 500 },
	{ id = "gem_legendary", layer = 2, kind = "gem", rarity = "legendary", tags = GEM, value = 3_000 },
	{ id = "gem_mythic", layer = 2, kind = "gem", rarity = "mythic", tags = GEM, value = 20_000 },
	{ id = "gem_secret", layer = 2, kind = "gem", rarity = "secret", tags = GEM, value = 250_000 },
	{ id = "prism_ore", layer = 3, kind = "ore", value = 24 },
	{ id = "prism_lens", layer = 3, kind = "part", value = 64 },
	{ id = "sun_prism", layer = 3, kind = "product", value = 180 },
	{ id = "glow_lantern", layer = 3, kind = "product", value = 260 },
	{ id = "ember_ore", layer = 4, kind = "ore", value = 80 },
	{ id = "ember_ingot", layer = 4, kind = "part", value = 200 },
	{ id = "magma_cell", layer = 4, kind = "fuel", value = 320 },
	{ id = "heat_engine", layer = 4, kind = "product", value = 1_500 },
	{ id = "voltite_ore", layer = 5, kind = "ore", value = 250 },
	{ id = "bolt_crystal", layer = 5, kind = "fuel", value = 350 },
	{ id = "volt_coil", layer = 5, kind = "part", value = 600 },
	{ id = "storm_battery", layer = 5, kind = "product", value = 6_000 },
	{ id = "stardust", layer = 6, kind = "ore", value = 800 },
	{ id = "starsteel", layer = 6, kind = "part", value = 2_000 },
	{ id = "pocket_star", layer = 6, kind = "product", value = 25_000 },
}

return Items
