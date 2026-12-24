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
	-- A machine put down or joined to a line this recently doesn't yet say it needs anything, while its first items are on
	-- their way. Saying its output is jammed or that it can't use something is not held back. It waits until the first
	-- item could have got there along its line, and this much more, but never less than the first number or more than
	-- the second.
	newMachineQuietSeconds = 10,
	newMachineMostQuietSeconds = 60,
	firstTripMarginSeconds = 1,
	-- Each drill already owned on a layer multiplies the price of its next one by this.
	drillCostGrowth = 1.15,
	-- What going up to each Mk costs, times the building's base price.
	tierCostMultipliers = { [2] = 3, [3] = 10 },
	-- Cash for opening each layer. Enough for its first two drills and a forge.
	breakthroughCash = { [2] = 4_550, [3] = 34_000, [4] = 111_000, [5] = 780_000, [6] = 8_000_000 },
	-- The most that power can add to a factory's speed.
	powerBoostMaxPermille = 1_000,
	-- What generators burn, and for how many ticks.
	fuels = { magma_cell = 200, bolt_crystal = 400 },
	-- Away for less than this, the Offline Vault stays empty.
	vault = {
		leastSeconds = 60,
		-- The offline rate is the mean of the last ten minutes, or of the last two if that is more, so that a factory just
		-- made better counts. But it is never more than this many times the ten minutes, in permille: a player could let
		-- belts fill up, sell it all just before leaving, and be paid for the burst the whole time they are away. At less
		-- than this, new players who come for a few minutes at a time are paid too little, as their income grows so fast.
		mostOfLongPermille = 3_000,
	},
	-- How long after an overcharge or an event has run a factory fast the offline rate still leaves out what it earns:
	-- the extra goods are on the belts by then, and sell in this time.
	boostTailSeconds = 30,
	-- What each Core Shard adds to sales.
	shardBonusPermille = 50,
	recore = {
		-- It opens once this layer's quests are done.
		layer = 4,
		-- The Recores it takes to open each layer. The others take none.
		needed = { [5] = 1, [6] = 1 } :: { [number]: number },
		-- Core Shards are `shards` times the cube root of all the cash ever earned over `cash`. The first Recore pays about
		-- 14.
		shards = 10,
		cash = 5_800_000,
		-- What's left of each quest's goals on the layers cleared before it.
		questPermille = 300,
	},
	-- A plot's first Shiny comes when this many of a quest's items are sold.
	firstShiny = { layer = 1, quest = 3, sold = 5, variant = "shiny" },
	-- Every `entries` found in the Codex, claimed or not, add this much variant luck.
	codexLuck = { entries = 10, permille = 10 },

	-- Sparks paid for each of these. The first two are for each item, when it is claimed in the Codex.
	sparks = {
		firstOfItem = 5,
		firstOfVariant = { shiny = 5, golden = 15, prismatic = 50, voidheart = 250 },
		quest = 3,
		lastQuestOfLayer = 10,
		-- Every goal but the last of a quest that has several.
		goal = 1,
		-- The first time only.
		finale = 500,
		rushQuest = 3,
		serverEvent = 5,
	},
	-- A Rush Quest also pays this much time's worth of the plot's income, in cash.
	rushQuestIncomeSeconds = 150,
}

return Tuning
