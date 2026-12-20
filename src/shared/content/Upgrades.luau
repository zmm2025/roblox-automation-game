--!strict

local Round = require("../util/Round")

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
	132_000, 149_000, 165_000, 185_000, 208_000, 231_000, 264_000, 297_000, 330_000, 363_000,
	396_000, 462_000, 528_000, 594_000, 660_000, 726_000, 825_000, 924_000, 1_023_000, 1_155_000,
	-- Layer 5.
	1_200_000, 1_230_000, 1_290_000, 1_320_000, 1_350_000, 1_410_000, 1_470_000, 1_500_000, 1_560_000, 1_590_000,
	1_650_000, 1_710_000, 1_770_000, 1_830_000, 1_890_000, 1_950_000, 2_010_000, 2_070_000, 2_130_000, 2_220_000,
	2_280_000, 2_370_000, 2_430_000, 2_520_000, 2_580_000, 2_670_000, 2_760_000, 2_850_000, 2_940_000, 3_060_000,
	3_150_000, 3_240_000, 3_360_000, 3_450_000, 3_570_000, 3_690_000, 3_810_000, 3_930_000, 4_080_000, 4_200_000,
	4_500_000, 4_710_000, 4_920_000, 5_130_000, 5_370_000, 5_610_000, 5_880_000, 6_150_000, 6_420_000, 6_720_000,
	7_020_000, 7_350_000, 7_680_000, 8_040_000, 8_400_000, 8_790_000, 9_180_000, 9_600_000, 10_050_000, 10_500_000,
	10_800_000, 11_190_000, 11_610_000, 12_060_000, 12_510_000, 12_960_000, 13_440_000, 13_950_000, 14_460_000, 15_000_000,
	-- Layer 6. Layer 5's third quest puts the first ten on sale.
	15_030_000, 15_120_000, 15_270_000, 15_390_000, 15_540_000, 15_660_000, 15_810_000, 15_960_000, 16_080_000, 16_230_000,
	16_380_000, 16_530_000, 16_650_000, 16_800_000, 16_950_000, 17_100_000, 17_250_000, 17_400_000, 17_550_000, 17_730_000,
	17_880_000, 18_030_000, 18_180_000, 18_360_000, 18_510_000, 18_690_000, 18_840_000, 19_020_000, 19_170_000, 19_350_000,
	19_500_000, 19_680_000, 19_860_000, 20_040_000, 20_220_000, 20_400_000, 20_580_000, 20_760_000, 20_940_000, 21_120_000,
	21_300_000, 21_480_000, 21_690_000, 21_870_000, 22_050_000, 22_260_000, 22_440_000, 22_650_000, 22_860_000, 23_040_000,
	23_250_000, 23_460_000, 23_670_000, 23_880_000, 24_090_000, 24_300_000, 24_510_000, 24_720_000, 24_930_000, 25_170_000,
	25_380_000, 25_590_000, 25_830_000, 26_070_000, 26_280_000, 26_520_000, 26_760_000, 27_000_000, 27_240_000, 27_480_000,
	27_720_000, 27_960_000, 28_200_000, 28_440_000, 28_710_000, 28_950_000, 29_190_000, 29_460_000, 29_730_000, 29_970_000,
	30_240_000, 30_510_000, 30_780_000, 31_050_000, 31_320_000, 31_590_000, 31_890_000, 32_160_000, 32_430_000, 32_730_000,
	33_030_000, 33_300_000, 33_600_000, 33_900_000, 34_200_000, 34_500_000, 34_800_000, 35_100_000, 35_400_000, 35_730_000,
	36_030_000, 36_360_000, 36_690_000, 36_990_000, 37_320_000, 37_650_000, 37_980_000, 38_310_000, 38_670_000, 39_000_000,
	42_000_000, 43_020_000, 44_040_000, 45_120_000, 46_200_000, 47_310_000, 48_450_000, 49_620_000, 50_790_000, 52_020_000,
	53_280_000, 54_570_000, 55_890_000, 57_210_000, 58_590_000, 60_000_000, 61_440_000, 62_940_000, 64_440_000, 66_000_000,
	75_000_000, 90_000_000, 105_000_000, 120_000_000, 150_000_000, 180_000_000, 210_000_000, 240_000_000, 270_000_000, 300_000_000,
}

local function coreBoost(): { Level }
	local levels: { Level } = { { salePermille = 1_000 } }
	for bought, price in BOOST_PRICES do
		table.insert(levels, {
			salePermille = 1_000 + bought * BOOST_PERMILLE,
			-- Two significant figures, as every price of 1,000 or more is.
			price = { currency = "cash", amount = Round.price(price) },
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
		{ orePerHit = 24, locked = true, price = { currency = "cash", amount = 150_000 } },
		{ orePerHit = 32, locked = true, price = { currency = "cash", amount = 3_000_000 } },
		{ orePerHit = 36, locked = true, price = { currency = "cash", amount = 30_000_000 } },
	},
	bigger_bag = {
		{ slots = 10 },
		{ slots = 20 },
		{ slots = 40, price = { currency = "cash", amount = 200 } },
		{ slots = 80, price = { currency = "cash", amount = 1_500 } },
		{ slots = 160, price = { currency = "cash", amount = 5_000 } },
		{ slots = 320, price = { currency = "cash", amount = 40_000 } },
		{ slots = 640, locked = true, price = { currency = "cash", amount = 300_000 } },
		{ slots = 1_280, locked = true, price = { currency = "cash", amount = 3_000_000 } },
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
