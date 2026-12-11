--!strict

export type Price = { currency: "cash" | "sparks", amount: number }

export type Level = {
	-- A later level with no price comes from a quest.
	price: Price?,

	-- What it gives. Each upgrade sets its own.
	orePerHit: number?,
	slots: number?,
	offlineRatePermille: number?,
	offlineCapHours: number?,
}

-- The levels of each upgrade. Everyone starts with the first.
local Upgrades: { [string]: { Level } } = {
	pickaxe_power = {
		{ orePerHit = 1 },
		{ orePerHit = 3, price = { currency = "cash", amount = 500 } },
		{ orePerHit = 8, price = { currency = "cash", amount = 15_000 } },
	},
	bigger_bag = {
		{ slots = 10 },
		{ slots = 20 },
		{ slots = 40, price = { currency = "cash", amount = 1_400 } },
		{ slots = 80, price = { currency = "cash", amount = 18_000 } },
	},
	offline_vault = {
		{ offlineRatePermille = 500, offlineCapHours = 8 },
		{ offlineRatePermille = 600, offlineCapHours = 10, price = { currency = "sparks", amount = 50 } },
		{ offlineRatePermille = 750, offlineCapHours = 12, price = { currency = "sparks", amount = 200 } },
	},
}

return Upgrades
