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

-- Core Boost: what each level adds, and the prices. Each layer's quests put a lot on sale. Layers 5 and 6 have many
-- cheap levels, so that there is always something to buy while the next goal is a long way off. Each lot climbs faster
-- at its end, so that a lucky find doesn't buy it out.
local BOOST_PERMILLE = 100
-- stylua: ignore
local BOOST_PRICES = {
	-- Layers 1 to 3.
	100, 170, 260, 400, 600, 900, 1_300, 1_800, 2_600, 4_000,
	5_500, 7_500, 10_000, 13_000, 17_000, 22_000, 30_000, 40_000, 55_000, 75_000,
	-- Layer 4.
	100_000, 112_500, 125_000, 140_000, 157_500, 175_000, 200_000, 225_000, 250_000, 275_000,
	300_000, 350_000, 400_000, 450_000, 500_000, 550_000, 625_000, 700_000, 775_000, 875_000,
	-- Layer 5.
	1_000_000, 1_025_000, 1_075_000, 1_100_000, 1_125_000, 1_175_000, 1_225_000, 1_250_000, 1_300_000, 1_325_000,
	1_375_000, 1_425_000, 1_475_000, 1_525_000, 1_575_000, 1_625_000, 1_675_000, 1_725_000, 1_775_000, 1_850_000,
	1_900_000, 1_975_000, 2_025_000, 2_100_000, 2_150_000, 2_225_000, 2_300_000, 2_375_000, 2_450_000, 2_550_000,
	2_625_000, 2_700_000, 2_800_000, 2_875_000, 2_975_000, 3_075_000, 3_175_000, 3_275_000, 3_400_000, 3_500_000,
	3_750_000, 3_925_000, 4_100_000, 4_275_000, 4_475_000, 4_675_000, 4_900_000, 5_125_000, 5_350_000, 5_600_000,
	5_850_000, 6_125_000, 6_400_000, 6_700_000, 7_000_000, 7_325_000, 7_650_000, 8_000_000, 8_375_000, 8_750_000,
	9_000_000, 9_325_000, 9_675_000, 10_050_000, 10_425_000, 10_800_000, 11_200_000, 11_625_000, 12_050_000, 12_500_000,
	-- Layer 6. Layer 5's third quest puts the first ten on sale.
	12_525_000, 12_600_000, 12_725_000, 12_825_000, 12_950_000, 13_050_000, 13_175_000, 13_300_000, 13_400_000, 13_525_000,
	13_650_000, 13_775_000, 13_875_000, 14_000_000, 14_125_000, 14_250_000, 14_375_000, 14_500_000, 14_625_000, 14_775_000,
	14_900_000, 15_025_000, 15_150_000, 15_300_000, 15_425_000, 15_575_000, 15_700_000, 15_850_000, 15_975_000, 16_125_000,
	16_250_000, 16_400_000, 16_550_000, 16_700_000, 16_850_000, 17_000_000, 17_150_000, 17_300_000, 17_450_000, 17_600_000,
	17_750_000, 17_900_000, 18_075_000, 18_225_000, 18_375_000, 18_550_000, 18_700_000, 18_875_000, 19_050_000, 19_200_000,
	19_375_000, 19_550_000, 19_725_000, 19_900_000, 20_075_000, 20_250_000, 20_425_000, 20_600_000, 20_775_000, 20_975_000,
	21_150_000, 21_325_000, 21_525_000, 21_725_000, 21_900_000, 22_100_000, 22_300_000, 22_500_000, 22_700_000, 22_900_000,
	23_100_000, 23_300_000, 23_500_000, 23_700_000, 23_925_000, 24_125_000, 24_325_000, 24_550_000, 24_775_000, 24_975_000,
	25_200_000, 25_425_000, 25_650_000, 25_875_000, 26_100_000, 26_325_000, 26_575_000, 26_800_000, 27_025_000, 27_275_000,
	27_525_000, 27_750_000, 28_000_000, 28_250_000, 28_500_000, 28_750_000, 29_000_000, 29_250_000, 29_500_000, 29_775_000,
	30_025_000, 30_300_000, 30_575_000, 30_825_000, 31_100_000, 31_375_000, 31_650_000, 31_925_000, 32_225_000, 32_500_000,
	35_000_000, 35_850_000, 36_700_000, 37_600_000, 38_500_000, 39_425_000, 40_375_000, 41_350_000, 42_325_000, 43_350_000,
	44_400_000, 45_475_000, 46_575_000, 47_675_000, 48_825_000, 50_000_000, 51_200_000, 52_450_000, 53_700_000, 55_000_000,
	62_500_000, 75_000_000, 87_500_000, 100_000_000, 125_000_000, 150_000_000, 175_000_000, 200_000_000, 225_000_000, 250_000_000,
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
		{ orePerHit = 16, locked = true, price = { currency = "cash", amount = 3_000 } },
		{ orePerHit = 24, locked = true, price = { currency = "cash", amount = 125_000 } },
		{ orePerHit = 32, locked = true, price = { currency = "cash", amount = 2_500_000 } },
		{ orePerHit = 36, locked = true, price = { currency = "cash", amount = 25_000_000 } },
	},
	bigger_bag = {
		{ slots = 10 },
		{ slots = 20 },
		{ slots = 40, price = { currency = "cash", amount = 200 } },
		{ slots = 80, price = { currency = "cash", amount = 1_500 } },
		{ slots = 160, price = { currency = "cash", amount = 5_000 } },
		{ slots = 320, price = { currency = "cash", amount = 40_000 } },
		{ slots = 640, locked = true, price = { currency = "cash", amount = 250_000 } },
		{ slots = 1_280, locked = true, price = { currency = "cash", amount = 2_500_000 } },
	},
	belt_speed = {
		{ beltTier = 1 },
		{ beltTier = 2, locked = true, price = { currency = "cash", amount = 4_000 } },
		{ beltTier = 3, locked = true, price = { currency = "cash", amount = 33_000 } },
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
