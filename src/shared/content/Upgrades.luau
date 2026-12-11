--!strict

export type Price = { currency: "cash" | "sparks", amount: number }

export type Level = {
	-- A later level with no price comes from a quest.
	price: Price?,
	-- Not on sale until a quest's "track" unlock reaches it.
	locked: boolean?,

	-- What it gives. Each upgrade sets its own.
	orePerHit: number?,
	slots: number?,
	-- The Mk of every belt, and of everything that goes with them.
	beltTier: number?,
	-- What everything sells for, in permille.
	salePermille: number?,
	offlineRatePermille: number?,
	offlineCapHours: number?,
}

-- Core Boost: what each level adds, and the prices. They climb faster at the end of each lot, so that a lucky find
-- doesn't buy it out.
local BOOST_PERMILLE = 100
-- stylua: ignore
local BOOST_PRICES = {
	-- Layers 1 to 3.
	100, 170, 290, 490, 830, 1_400, 2_300, 3_700, 6_000, 10_000, 20_000, 45_000, 120_000, 400_000, 1_500_000,
	-- Layer 4.
	1_800_000, 2_200_000, 2_700_000, 3_300_000, 4_000_000, 5_000_000, 6_500_000, 9_000_000, 13_000_000, 20_000_000,
	-- Layer 5.
	25_000_000, 30_000_000, 35_000_000, 40_000_000, 45_000_000, 55_000_000, 65_000_000, 80_000_000, 100_000_000, 120_000_000,
	-- Layer 6.
	150_000_000, 165_000_000, 180_000_000, 195_000_000, 210_000_000, 225_000_000, 240_000_000, 260_000_000, 280_000_000, 300_000_000,
}

local function coreBoost(): { Level }
	local levels: { Level } = { { salePermille = 1_000 } }
	for bought, price in BOOST_PRICES do
		table.insert(levels, {
			salePermille = 1_000 + bought * BOOST_PERMILLE,
			price = { currency = "cash", amount = price },
			locked = true,
		})
	end
	return levels
end

-- The levels of each upgrade. Everyone starts with the first. Quests.luau says when the locked ones go on sale.
local Upgrades: { [string]: { Level } } = {
	pickaxe_power = {
		{ orePerHit = 1 },
		{ orePerHit = 2, locked = true, price = { currency = "cash", amount = 50 } },
		{ orePerHit = 4, locked = true, price = { currency = "cash", amount = 250 } },
		{ orePerHit = 8, locked = true, price = { currency = "cash", amount = 1_000 } },
		{ orePerHit = 16, locked = true, price = { currency = "cash", amount = 5_500 } },
		{ orePerHit = 24, locked = true, price = { currency = "cash", amount = 500_000 } },
		{ orePerHit = 32, locked = true, price = { currency = "cash", amount = 10_000_000 } },
		{ orePerHit = 36, locked = true, price = { currency = "cash", amount = 100_000_000 } },
	},
	bigger_bag = {
		{ slots = 10 },
		{ slots = 20 },
		{ slots = 40, price = { currency = "cash", amount = 200 } },
		{ slots = 80, price = { currency = "cash", amount = 1_500 } },
		{ slots = 160, price = { currency = "cash", amount = 10_000 } },
		{ slots = 320, price = { currency = "cash", amount = 120_000 } },
		{ slots = 640, locked = true, price = { currency = "cash", amount = 1_000_000 } },
		{ slots = 1_280, locked = true, price = { currency = "cash", amount = 10_000_000 } },
	},
	belt_speed = {
		{ beltTier = 1 },
		{ beltTier = 2, locked = true, price = { currency = "cash", amount = 8_000 } },
		{ beltTier = 3, locked = true, price = { currency = "cash", amount = 100_000 } },
	},
	core_boost = coreBoost(),
	offline_vault = {
		{ offlineRatePermille = 500, offlineCapHours = 8 },
		{ offlineRatePermille = 600, offlineCapHours = 10, price = { currency = "sparks", amount = 50 } },
		{ offlineRatePermille = 750, offlineCapHours = 12, price = { currency = "sparks", amount = 200 } },
		{
			offlineRatePermille = 850,
			offlineCapHours = 16,
			locked = true,
			price = { currency = "sparks", amount = 500 },
		},
		{
			offlineRatePermille = 1_000,
			offlineCapHours = 24,
			locked = true,
			price = { currency = "sparks", amount = 1_000 },
		},
	},
}

return Upgrades
