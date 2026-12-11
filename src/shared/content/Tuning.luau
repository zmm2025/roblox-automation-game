--!strict

local Tuning = {
	startingCash = 0,
	-- The most buildings on one floor.
	buildingsPerFloor = 500,
	friendBoostPermille = 100,
	friendBoostMaxPermille = 300,
	-- Variant luck for each friend in the server.
	friendLuckPermille = 100,
	friendLuckMaxPermille = 300,
	eventIntervalSeconds = 600,
	-- Each drill already owned on a layer multiplies the price of its next one by this.
	drillCostGrowth = 1.15,
	-- What going up to each Mk costs, times the building's base price.
	tierCostMultipliers = { [2] = 3, [3] = 12 },
	-- Cash for opening each layer. Enough for its first two drills and a forge.
	breakthroughCash = { [2] = 9_100, [3] = 53_000 },
	-- The most that power can add to a factory's speed.
	powerBoostMaxPermille = 500,
	-- What each Core Shard adds to sales.
	shardBonusPermille = 50,
	recore = {
		-- It opens once this layer's quests are done.
		layer = 4,
		-- Core Shards are `shards` times the cube root of all the cash ever earned over `cash`. `cash` is set so the first
		-- Recore pays about 15.
		shards = 10,
		cash = 2_500_000,
	},
	-- A plot's first Shiny comes when this many of a quest's items are sold.
	firstShiny = { layer = 1, quest = 3, sold = 5, variant = "shiny" },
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
