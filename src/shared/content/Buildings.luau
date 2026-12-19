--!strict

local Types = require("../sim/Types")

local LANE_TIERS: { Types.TierDef } = { { speed = 24 }, { speed = 48 }, { speed = 96 } }
local DRILL_TIERS: { Types.TierDef } = { { period = 20 }, { period = 10 }, { period = 5 } }
local GENERATOR_TIERS: { Types.TierDef } = { { boostPermille = 50 }, { boostPermille = 100 }, { boostPermille = 150 } }
local MACHINE_TIERS: { Types.TierDef } = { { speed = 1 }, { speed = 2 }, { speed = 4 } }

-- Quests.luau says what unlocks each one. A cost of 0 is free. A machine takes only what its recipes use, and a
-- generator only fuel: anything else waits on its belt.
local Buildings: { Types.BuildingDef } = {
	{ id = "belt", kind = "belt", width = 1, depth = 1, tiers = LANE_TIERS, cost = 0 },
	{
		id = "drill",
		kind = "drill",
		width = 2,
		depth = 2,
		tiers = DRILL_TIERS,
		costByLayer = { 10, 1_700, 6_700, 36_000, 300_000, 2_700_000 },
	},
	{
		id = "forge",
		kind = "machine",
		width = 2,
		depth = 2,
		tiers = MACHINE_TIERS,
		costByLayer = { 40, 850, 3_000, 15_000, 120_000, 1_080_000 },
	},
	{ id = "bridge", kind = "bridge", width = 1, depth = 1, tiers = LANE_TIERS, tiersWith = "belt", cost = 0 },
	{ id = "splitter", kind = "splitter", width = 1, depth = 1, tiers = LANE_TIERS, tiersWith = "belt", cost = 0 },
	{
		id = "cracker",
		kind = "machine",
		width = 2,
		depth = 2,
		tiers = MACHINE_TIERS,
		costByLayer = { 3_000, 3_000, 6_700, 18_000, 180_000, 1_200_000 },
	},
	{ id = "cash_portal", kind = "seller", width = 2, depth = 2, tiers = { {} }, cost = 3_000 },
	{ id = "lift", kind = "lift", width = 1, depth = 1, tiers = LANE_TIERS, tiersWith = "belt", cost = 1_700 },
	{
		id = "assembler",
		kind = "machine",
		width = 3,
		depth = 3,
		tiers = MACHINE_TIERS,
		costByLayer = { 21_700, 21_700, 21_700, 30_000, 360_000, 2_400_000 },
	},

	{ id = "generator", kind = "generator", width = 2, depth = 2, tiers = GENERATOR_TIERS, cost = 30_000 },
	{ id = "sorter", kind = "sorter", width = 1, depth = 1, tiers = LANE_TIERS, tiersWith = "belt", cost = 0 },
	{
		id = "tube_in",
		kind = "tube_in",
		width = 1,
		depth = 1,
		tiers = LANE_TIERS,
		tiersWith = "belt",
		cost = 300_000,
	},
	{
		id = "tube_out",
		kind = "tube_out",
		width = 1,
		depth = 1,
		tiers = LANE_TIERS,
		tiersWith = "belt",
		cost = 300_000,
	},
}

return Buildings
