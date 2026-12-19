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
	100, 170, 290, 490, 830, 1_400, 2_300, 3_700, 6_000, 10_000,
	15_000, 22_000, 32_000, 45_000, 65_000, 90_000, 130_000, 180_000, 250_000, 350_000,
	-- Layer 4.
	400_000, 450_000, 500_000, 560_000, 630_000, 700_000, 800_000, 900_000, 1_000_000, 1_100_000,
	1_200_000, 1_400_000, 1_600_000, 1_800_000, 2_000_000, 2_200_000, 2_500_000, 2_800_000, 3_100_000, 3_500_000,
	-- Layer 5.
	4_000_000, 4_100_000, 4_300_000, 4_400_000, 4_500_000, 4_700_000, 4_900_000, 5_000_000, 5_200_000, 5_300_000,
	5_500_000, 5_700_000, 5_900_000, 6_100_000, 6_300_000, 6_500_000, 6_700_000, 6_900_000, 7_100_000, 7_400_000,
	7_600_000, 7_900_000, 8_100_000, 8_400_000, 8_600_000, 8_900_000, 9_200_000, 9_500_000, 9_800_000, 10_200_000,
	10_500_000, 10_800_000, 11_200_000, 11_500_000, 11_900_000, 12_300_000, 12_700_000, 13_100_000, 13_600_000, 14_000_000,
	15_000_000, 15_700_000, 16_400_000, 17_100_000, 17_900_000, 18_700_000, 19_600_000, 20_500_000, 21_400_000, 22_400_000,
	23_400_000, 24_500_000, 25_600_000, 26_800_000, 28_000_000, 29_300_000, 30_600_000, 32_000_000, 33_500_000, 35_000_000,
	36_000_000, 37_300_000, 38_700_000, 40_200_000, 41_700_000, 43_200_000, 44_800_000, 46_500_000, 48_200_000, 50_000_000,
	-- Layer 6. Layer 5's third quest puts the first ten on sale.
	50_100_000, 50_400_000, 50_900_000, 51_300_000, 51_800_000, 52_200_000, 52_700_000, 53_200_000, 53_600_000, 54_100_000,
	54_600_000, 55_100_000, 55_500_000, 56_000_000, 56_500_000, 57_000_000, 57_500_000, 58_000_000, 58_500_000, 59_100_000,
	59_600_000, 60_100_000, 60_600_000, 61_200_000, 61_700_000, 62_300_000, 62_800_000, 63_400_000, 63_900_000, 64_500_000,
	65_000_000, 65_600_000, 66_200_000, 66_800_000, 67_400_000, 68_000_000, 68_600_000, 69_200_000, 69_800_000, 70_400_000,
	71_000_000, 71_600_000, 72_300_000, 72_900_000, 73_500_000, 74_200_000, 74_800_000, 75_500_000, 76_200_000, 76_800_000,
	77_500_000, 78_200_000, 78_900_000, 79_600_000, 80_300_000, 81_000_000, 81_700_000, 82_400_000, 83_100_000, 83_900_000,
	84_600_000, 85_300_000, 86_100_000, 86_900_000, 87_600_000, 88_400_000, 89_200_000, 90_000_000, 90_800_000, 91_600_000,
	92_400_000, 93_200_000, 94_000_000, 94_800_000, 95_700_000, 96_500_000, 97_300_000, 98_200_000, 99_100_000, 99_900_000,
	100_800_000, 101_700_000, 102_600_000, 103_500_000, 104_400_000, 105_300_000, 106_300_000, 107_200_000, 108_100_000, 109_100_000,
	110_100_000, 111_000_000, 112_000_000, 113_000_000, 114_000_000, 115_000_000, 116_000_000, 117_000_000, 118_000_000, 119_100_000,
	120_100_000, 121_200_000, 122_300_000, 123_300_000, 124_400_000, 125_500_000, 126_600_000, 127_700_000, 128_900_000, 130_000_000,
	140_000_000, 143_400_000, 146_800_000, 150_400_000, 154_000_000, 157_700_000, 161_500_000, 165_400_000, 169_300_000, 173_400_000,
	177_600_000, 181_900_000, 186_300_000, 190_700_000, 195_300_000, 200_000_000, 204_800_000, 209_800_000, 214_800_000, 220_000_000,
	250_000_000, 300_000_000, 350_000_000, 400_000_000, 500_000_000, 600_000_000, 700_000_000, 800_000_000, 900_000_000, 1_000_000_000,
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
