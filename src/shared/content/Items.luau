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
}

return Items
