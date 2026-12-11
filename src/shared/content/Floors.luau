--!strict

local Types = require("../sim/Types")

-- Where the players' lift stands.
local LIFT_PAD: Types.Rect = { x = 0, z = 22, width = 2, depth = 2 }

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
}

return Floors
