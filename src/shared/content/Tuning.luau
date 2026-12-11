--!strict

local Tuning = {
	startingCash = 0,
	friendBoostPermille = 100,
	friendBoostMaxPermille = 300,
	eventIntervalSeconds = 600,
	-- Each drill already owned on a layer multiplies the price of its next one by this.
	drillCostGrowth = 1.15,
	-- What a building's next Mk costs, times its base price.
	tierCostMultiplier = 8,
	-- The most that power can add to a factory's speed.
	powerBoostMaxPermille = 500,
	-- The recore shard constant K is set so the first recore pays about this many.
	firstRecoreShards = 15,
	-- A plot's first Shiny comes when this many of a quest's items are sold.
	firstShiny = { layer = 1, quest = 3, sold = 5 },
	-- Every `entries` claimed in the Codex add this much variant luck.
	codexLuck = { entries = 10, permille = 10 },

	-- Sparks paid for each of these. The first two are for each item, when it is claimed in the Codex.
	sparks = {
		firstOfItem = 5,
		firstOfVariant = { shiny = 5, golden = 15, prismatic = 50, voidheart = 250 },
		quest = 3,
		lastQuestOfLayer = 10,
		rushQuest = 3,
		serverEvent = 5,
	},
	-- A Rush Quest also pays this much time's worth of the plot's income, in cash.
	rushQuestIncomeSeconds = 60,
}

return Tuning
