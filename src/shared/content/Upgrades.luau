--!strict

export type Price = { currency: "cash" | "sparks", amount: number }

export type Level = {
	-- A later level with no price comes from a quest.
	price: Price?,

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

-- Core Boost: what each level adds, and the prices. They climb faster at the end, so that a lucky find doesn't buy out
-- the lot.
local BOOST_PERMILLE = 100
local BOOST_PRICES =
	{ 100, 170, 290, 490, 830, 1_400, 2_300, 3_700, 6_000, 10_000, 20_000, 45_000, 120_000, 400_000, 1_500_000 }

local function coreBoost(): { Level }
	local levels: { Level } = { { salePermille = 1_000 } }
	for bought, price in BOOST_PRICES do
		table.insert(levels, {
			salePermille = 1_000 + bought * BOOST_PERMILLE,
			price = { currency = "cash", amount = price },
		})
	end
	return levels
end

-- The levels of each upgrade. Everyone starts with the first. Quests.luau says when the ones with a "track" unlock go on
-- sale.
local Upgrades: { [string]: { Level } } = {
	pickaxe_power = {
		{ orePerHit = 1 },
		{ orePerHit = 2, price = { currency = "cash", amount = 50 } },
		{ orePerHit = 4, price = { currency = "cash", amount = 250 } },
		{ orePerHit = 8, price = { currency = "cash", amount = 1_000 } },
		{ orePerHit = 16, price = { currency = "cash", amount = 5_500 } },
	},
	bigger_bag = {
		{ slots = 10 },
		{ slots = 20 },
		{ slots = 40, price = { currency = "cash", amount = 200 } },
		{ slots = 80, price = { currency = "cash", amount = 1_500 } },
		{ slots = 160, price = { currency = "cash", amount = 10_000 } },
		{ slots = 320, price = { currency = "cash", amount = 120_000 } },
	},
	belt_speed = {
		{ beltTier = 1 },
		{ beltTier = 2, price = { currency = "cash", amount = 8_000 } },
		{ beltTier = 3, price = { currency = "cash", amount = 100_000 } },
	},
	core_boost = coreBoost(),
	offline_vault = {
		{ offlineRatePermille = 500, offlineCapHours = 8 },
		{ offlineRatePermille = 600, offlineCapHours = 10, price = { currency = "sparks", amount = 50 } },
		{ offlineRatePermille = 750, offlineCapHours = 12, price = { currency = "sparks", amount = 200 } },
	},
}

return Upgrades
