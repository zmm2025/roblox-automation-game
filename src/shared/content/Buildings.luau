--!strict

local Types = require("../sim/Types")

local LANE_TIERS: { Types.TierDef } = { { speed = 24 }, { speed = 48 }, { speed = 96 } }
local DRILL_TIERS: { Types.TierDef } = { { period = 20 }, { period = 10 }, { period = 5 } }
local MACHINE_TIERS: { Types.TierDef } = { { speed = 1 }, { speed = 2 }, { speed = 4 } }

-- Quests.luau says what unlocks each one. A cost of 0 is free. Machines and generators pass through what they can't use,
-- unless `passThrough` is false.
local Buildings: { Types.BuildingDef } = {
	{ id = "belt", kind = "belt", width = 1, depth = 1, tiers = LANE_TIERS, cost = 0 },
	{
		id = "drill",
		kind = "drill",
		width = 2,
		depth = 2,
		tiers = DRILL_TIERS,
		costByLayer = { 10, 3_400, 20_000 },
	},
	{
		id = "forge",
		kind = "machine",
		width = 2,
		depth = 2,
		tiers = MACHINE_TIERS,
		costByLayer = { 80, 1_700, 9_000 },
	},
	{ id = "bridge", kind = "bridge", width = 1, depth = 1, tiers = LANE_TIERS, tiersWith = "belt", cost = 0 },
	{ id = "splitter", kind = "splitter", width = 1, depth = 1, tiers = LANE_TIERS, tiersWith = "belt", cost = 0 },
	{
		id = "cracker",
		kind = "machine",
		width = 2,
		depth = 2,
		tiers = MACHINE_TIERS,
		cost = 12_000,
	},
	{ id = "cash_portal", kind = "seller", width = 2, depth = 2, tiers = { {} }, cost = 6_000 },
	{ id = "lift", kind = "lift", width = 1, depth = 1, tiers = LANE_TIERS, tiersWith = "belt", cost = 5_000 },
	{
		id = "assembler",
		kind = "machine",
		width = 3,
		depth = 3,
		tiers = MACHINE_TIERS,
		cost = 65_000,
	},

	-- Layers 4 and 5. Nothing unlocks these yet.
	{ id = "generator", kind = "generator", width = 2, depth = 2, tiers = { {} }, outline = true },
	{
		id = "sorter",
		kind = "sorter",
		width = 1,
		depth = 1,
		tiers = LANE_TIERS,
		tiersWith = "belt",
		cost = 0,
		outline = true,
	},
}

return Buildings
