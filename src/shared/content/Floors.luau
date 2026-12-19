--!strict

local Types = require("../sim/Types")

-- Where the players' lift stands.
local LIFT_PAD: Types.Rect = { x = 0, z = 22, width = 2, depth = 2 }

-- What a mixed vein on layer 5 gives, over and over.
local STORM_VEIN = { "voltite_ore", "voltite_ore", "voltite_ore", "bolt_crystal" }

-- One per layer, from the top. Each layer's nodes have an arrangement of their own; the floor dressing keeps clear of
-- them.
local Floors: { Types.FloorDef } = {
	-- Sunstone Caves: an open fan.
	{
		nodes = {
			-- The tutorial's, in front of the Core.
			{ x = 11, z = 17, item = "sunstone_ore" },
			{ x = 6, z = 16, item = "sunstone_ore" },
			{ x = 16, z = 16, item = "sunstone_ore" },
			{ x = 3, z = 10, item = "sunstone_ore" },
			{ x = 19, z = 7, item = "sunstone_ore" },
			{ x = 12, z = 4, item = "sunstone_ore", rich = true },
			{ x = 1, z = 3, item = "sunstone_ore" },
			{ x = 21, z = 3, item = "sunstone_ore" },
		},
		blocked = { LIFT_PAD },
	},
	-- Glowcap Hollow: a grove on the left, another at the back right, and the geodes in an arc.
	{
		nodes = {
			{ x = 8, z = 12, item = "sporeglass_ore" },
			{ x = 5, z = 11, item = "sporeglass_ore" },
			{ x = 16, z = 8, item = "sporeglass_ore" },
			{ x = 2, z = 7, item = "sporeglass_ore" },
			{ x = 19, z = 4, item = "sporeglass_ore" },
			{ x = 13, z = 5, item = "sporeglass_ore", rich = true },
			{ x = 6, z = 3, item = "geode" },
			{ x = 16, z = 1, item = "geode" },
			{ x = 0, z = 13, item = "sporeglass_ore" },
			{ x = 21, z = 10, item = "sporeglass_ore" },
			{ x = 10, z = 1, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
	-- Prism Rift: a jagged rift down each wall.
	{
		nodes = {
			{ x = 11, z = 14, item = "prism_ore" },
			{ x = 4, z = 13, item = "prism_ore" },
			{ x = 18, z = 12, item = "prism_ore" },
			{ x = 4, z = 5, item = "prism_ore" },
			{ x = 17, z = 4, item = "prism_ore" },
			{ x = 9, z = 1, item = "prism_ore", rich = true },
			{ x = 1, z = 10, item = "geode" },
			{ x = 21, z = 10, item = "geode" },
			{ x = 1, z = 17, item = "prism_ore" },
			{ x = 21, z = 17, item = "prism_ore" },
			{ x = 0, z = 2, item = "prism_ore" },
			{ x = 20, z = 1, item = "prism_ore" },
		},
		blocked = { LIFT_PAD },
	},
	-- Magma Falls: a cascade down the left wall and a column down the right.
	{
		nodes = {
			{ x = 11, z = 11, item = "ember_ore" },
			{ x = 12, z = 7, item = "ember_ore", rich = true },
			{ x = 3, z = 12, item = "ember_ore" },
			{ x = 19, z = 14, item = "ember_ore" },
			{ x = 7, z = 6, item = "ember_ore" },
			{ x = 16, z = 6, item = "ember_ore" },
			{ x = 0, z = 14, item = "ember_ore" },
			{ x = 21, z = 16, item = "ember_ore" },
			{ x = 2, z = 5, item = "ember_ore" },
			{ x = 21, z = 5, item = "ember_ore" },
			{ x = 0, z = 8, item = "geode" },
			{ x = 21, z = 12, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
	-- Storm Vault: a ring round the rich vein.
	{
		nodes = {
			{ x = 11, z = 13, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 11, z = 7, item = "voltite_ore", cycle = STORM_VEIN, rich = true },
			{ x = 3, z = 10, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 19, z = 10, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 6, z = 4, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 16, z = 4, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 2, z = 15, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 20, z = 15, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 0, z = 6, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 22, z = 6, item = "voltite_ore", cycle = STORM_VEIN },
			{ x = 9, z = 1, item = "geode" },
			{ x = 13, z = 1, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
	-- Star Core: a scattered constellation.
	{
		nodes = {
			{ x = 13, z = 9, item = "stardust" },
			{ x = 8, z = 5, item = "stardust", rich = true },
			{ x = 2, z = 6, item = "stardust" },
			{ x = 21, z = 7, item = "stardust" },
			{ x = 3, z = 11, item = "stardust" },
			{ x = 19, z = 12, item = "stardust" },
			{ x = 6, z = 1, item = "stardust" },
			{ x = 16, z = 1, item = "stardust" },
			{ x = 1, z = 17, item = "stardust" },
			{ x = 22, z = 18, item = "stardust" },
			{ x = 0, z = 2, item = "geode" },
			{ x = 19, z = 1, item = "geode" },
		},
		blocked = { LIFT_PAD },
	},
}

return Floors
