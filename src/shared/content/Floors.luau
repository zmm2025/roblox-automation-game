--!strict

local Types = require("../sim/Types")

-- Where the players' lift stands.
local LIFT_PAD: Types.Rect = { x = 0, z = 22, width = 2, depth = 2 }

-- What a mixed vein on layer 5 gives, over and over.
local STORM_VEIN = { "voltite_ore", "voltite_ore", "voltite_ore", "bolt_crystal" }

-- One per layer, from the top.
local Floors: { Types.FloorDef } = {
	{
		nodes = {
			-- The tutorial's, in front of the Core.
			{ x = 11, z = 17, item = "sunstone_ore" },
			{ x = 6, z = 16, item = "sunstone_ore" },
			{ x = 16, z = 16, item = "sunstone_ore" },
			{ x = 4, z = 9, item = "sunstone_ore" },
			{ x = 18, z = 9, item = "sunstone_ore" },
			{ x = 11, z = 5, item = "sunstone_ore", rich = true },
			{ x = 2, z = 5, item = "sunstone_ore" },
			{ x = 20, z = 5, item = "sunstone_ore" },
		},
		blocked = { LIFT_PAD },
	},
	{
		nodes = {
			{ x = 11, z = 16, item = "sporeglass_ore" },
			{ x = 5, z = 14, item = "sporeglass_ore" },
			{ x = 17, z = 14, item = "sporeglass_ore" },
			{ x = 3, z = 6, item = "sporeglass_ore" },
			{ x = 19, z = 6, item = "sporeglass_ore" },
			{ x = 11, z = 9, item = "sporeglass_ore", rich = true },
			{ x = 7, z = 3, item = "geode" },
			{ x = 15, z = 3, item = "geode" },
			{ x = 1, z = 14, item = "sporeglass_ore" },
			{ x = 21, z = 14, item = "sporeglass_ore" },
			{ x = 11, z = 3, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
	{
		nodes = {
			{ x = 11, z = 16, item = "prism_ore" },
			{ x = 4, z = 15, item = "prism_ore" },
			{ x = 18, z = 15, item = "prism_ore" },
			{ x = 6, z = 6, item = "prism_ore" },
			{ x = 16, z = 6, item = "prism_ore" },
			{ x = 11, z = 3, item = "prism_ore", rich = true },
			{ x = 2, z = 10, item = "geode" },
			{ x = 20, z = 10, item = "geode" },
			{ x = 1, z = 17, item = "prism_ore" },
			{ x = 21, z = 17, item = "prism_ore" },
			{ x = 2, z = 3, item = "prism_ore" },
			{ x = 20, z = 3, item = "prism_ore" },
		},
		blocked = { LIFT_PAD },
	},
	{
		nodes = {
			{ x = 11, z = 14, item = "ember_ore" },
			{ x = 11, z = 8, item = "ember_ore", rich = true },
			{ x = 5, z = 14, item = "ember_ore" },
			{ x = 17, z = 14, item = "ember_ore" },
			{ x = 6, z = 6, item = "ember_ore" },
			{ x = 16, z = 6, item = "ember_ore" },
			{ x = 1, z = 16, item = "ember_ore" },
			{ x = 21, z = 16, item = "ember_ore" },
			{ x = 2, z = 5, item = "ember_ore" },
			{ x = 20, z = 5, item = "ember_ore" },
			{ x = 1, z = 12, item = "geode" },
			{ x = 21, z = 12, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
	{
		nodes = {
			{ x = 11, z = 15, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 11, z = 7, item = "voltite_ore", cycle = STORM_VEIN, rich = true },
			{ x = 3, z = 10, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 19, z = 10, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 6, z = 4, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 16, z = 4, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 2, z = 15, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 20, z = 15, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 2, z = 3, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 20, z = 3, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 9, z = 1, item = "geode" },
			{ x = 13, z = 1, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
	{
		nodes = {
			{ x = 11, z = 16, item = "stardust" },
			{ x = 11, z = 10, item = "stardust", rich = true },
			{ x = 3, z = 7, item = "stardust" },
			{ x = 19, z = 7, item = "stardust" },
			{ x = 3, z = 12, item = "stardust" },
			{ x = 19, z = 12, item = "stardust" },
			{ x = 6, z = 1, item = "stardust" },
			{ x = 16, z = 1, item = "stardust" },
			{ x = 1, z = 17, item = "stardust" },
			{ x = 21, z = 17, item = "stardust" },
			{ x = 1, z = 1, item = "geode" },
			{ x = 21, z = 1, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
}

return Floors
