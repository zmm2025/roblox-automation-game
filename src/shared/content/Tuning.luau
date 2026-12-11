--!strict

local Tuning = {
	offlineRatePermille = 500,
	offlineCapHours = 8,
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
	-- The order that brings a plot's first Shiny.
	firstShiny = { layer = 1, order = 3 },
}

return Tuning
