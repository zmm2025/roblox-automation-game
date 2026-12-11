--!strict

local Types = require("../sim/Types")

local LANE_TIERS: { Types.TierDef } = { { speed = 24 }, { speed = 48 }, { speed = 96 } }
local DRILL_TIERS: { Types.TierDef } = { { period = 20 }, { period = 10 }, { period = 5 } }
local MACHINE_TIERS: { Types.TierDef } = { { speed = 1 }, { speed = 2 }, { speed = 4 } }

-- Orders.luau says what unlocks each one. A cost of 0 is free.
local Buildings: { Types.BuildingDef } = {
	{ id = "belt", kind = "belt", width = 1, depth = 1, tiers = LANE_TIERS, cost = 0 },
	{
		id = "drill",
		kind = "drill",
		width = 2,
		depth = 2,
		output = { x = 0, z = 0 },
		tiers = DRILL_TIERS,
		costByLayer = { 10, 150, 2_000 },
	},
	{
		id = "forge",
		kind = "machine",
		width = 2,
		depth = 2,
		output = { x = 0, z = 0 },
		tiers = MACHINE_TIERS,
		cost = 60,
	},
	{ id = "bridge", kind = "bridge", width = 1, depth = 1, tiers = LANE_TIERS, cost = 0 },
	{ id = "splitter", kind = "splitter", width = 1, depth = 1, tiers = LANE_TIERS, cost = 0 },
	{
		id = "cracker",
		kind = "machine",
		width = 2,
		depth = 2,
		output = { x = 0, z = 0 },
		tiers = MACHINE_TIERS,
		cost = 400,
	},
	{ id = "cash_portal", kind = "seller", width = 2, depth = 2, tiers = { {} }, cost = 250 },
	{ id = "lift", kind = "lift", width = 1, depth = 1, tiers = LANE_TIERS, cost = 500 },
	{
		id = "assembler",
		kind = "machine",
		width = 3,
		depth = 3,
		output = { x = 1, z = 0 },
		tiers = MACHINE_TIERS,
		cost = 3_000,
	},

	-- Layers 4 and 5. Nothing unlocks these yet.
	{ id = "generator", kind = "generator", width = 2, depth = 2, tiers = { {} }, outline = true },
	{ id = "sorter", kind = "sorter", width = 1, depth = 1, tiers = LANE_TIERS, cost = 0, outline = true },
}

return Buildings
