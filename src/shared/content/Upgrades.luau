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
	144_000, 162_000, 180_000, 201_600, 226_800, 252_000, 288_000, 324_000, 360_000, 396_000,
	432_000, 504_000, 576_000, 648_000, 720_000, 792_000, 900_000, 1_008_000, 1_116_000, 1_260_000,
	-- Layer 5.
	1_440_000, 1_476_000, 1_548_000, 1_584_000, 1_620_000, 1_692_000, 1_764_000, 1_800_000, 1_872_000, 1_908_000,
	1_980_000, 2_052_000, 2_124_000, 2_196_000, 2_268_000, 2_340_000, 2_412_000, 2_484_000, 2_556_000, 2_664_000,
	2_736_000, 2_844_000, 2_916_000, 3_024_000, 3_096_000, 3_204_000, 3_312_000, 3_420_000, 3_528_000, 3_672_000,
	3_780_000, 3_888_000, 4_032_000, 4_140_000, 4_284_000, 4_428_000, 4_572_000, 4_716_000, 4_896_000, 5_040_000,
	5_400_000, 5_652_000, 5_904_000, 6_156_000, 6_444_000, 6_732_000, 7_056_000, 7_380_000, 7_704_000, 8_064_000,
	8_424_000, 8_820_000, 9_216_000, 9_648_000, 10_080_000, 10_548_000, 11_016_000, 11_520_000, 12_060_000, 12_600_000,
	12_960_000, 13_428_000, 13_932_000, 14_472_000, 15_012_000, 15_552_000, 16_128_000, 16_740_000, 17_352_000, 18_000_000,
	-- Layer 6. Layer 5's third quest puts the first ten on sale.
	18_036_000, 18_144_000, 18_324_000, 18_468_000, 18_648_000, 18_792_000, 18_972_000, 19_152_000, 19_296_000, 19_476_000,
	19_656_000, 19_836_000, 19_980_000, 20_160_000, 20_340_000, 20_520_000, 20_700_000, 20_880_000, 21_060_000, 21_276_000,
	21_456_000, 21_636_000, 21_816_000, 22_032_000, 22_212_000, 22_428_000, 22_608_000, 22_824_000, 23_004_000, 23_220_000,
	23_400_000, 23_616_000, 23_832_000, 24_048_000, 24_264_000, 24_480_000, 24_696_000, 24_912_000, 25_128_000, 25_344_000,
	25_560_000, 25_776_000, 26_028_000, 26_244_000, 26_460_000, 26_712_000, 26_928_000, 27_180_000, 27_432_000, 27_648_000,
	27_900_000, 28_152_000, 28_404_000, 28_656_000, 28_908_000, 29_160_000, 29_412_000, 29_664_000, 29_916_000, 30_204_000,
	30_456_000, 30_708_000, 30_996_000, 31_284_000, 31_536_000, 31_824_000, 32_112_000, 32_400_000, 32_688_000, 32_976_000,
	33_264_000, 33_552_000, 33_840_000, 34_128_000, 34_452_000, 34_740_000, 35_028_000, 35_352_000, 35_676_000, 35_964_000,
	36_288_000, 36_612_000, 36_936_000, 37_260_000, 37_584_000, 37_908_000, 38_268_000, 38_592_000, 38_916_000, 39_276_000,
	39_636_000, 39_960_000, 40_320_000, 40_680_000, 41_040_000, 41_400_000, 41_760_000, 42_120_000, 42_480_000, 42_876_000,
	43_236_000, 43_632_000, 44_028_000, 44_388_000, 44_784_000, 45_180_000, 45_576_000, 45_972_000, 46_404_000, 46_800_000,
	50_400_000, 51_624_000, 52_848_000, 54_144_000, 55_440_000, 56_772_000, 58_140_000, 59_544_000, 60_948_000, 62_424_000,
	63_936_000, 65_484_000, 67_068_000, 68_652_000, 70_308_000, 72_000_000, 73_728_000, 75_528_000, 77_328_000, 79_200_000,
	90_000_000, 108_000_000, 126_000_000, 144_000_000, 180_000_000, 216_000_000, 252_000_000, 288_000_000, 324_000_000, 360_000_000,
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
