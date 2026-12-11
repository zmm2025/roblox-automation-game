--!strict

-- Upgrades.luau has the ore per hit and the slots in the backpack.
local HandTools = {
	pickaxe = {
		cooldownSeconds = 0.4,
		-- How early a hit may arrive, as the network doesn't deliver them evenly.
		toleranceSeconds = 0.05,
		-- How close to a node it has to be, and how much further the server allows for players on the move.
		reachStuds = 10,
		reachToleranceStuds = 4,
	},
	backpack = {
		-- How close to the Core's intake or a Cash Portal sells what is inside.
		sellRangeStuds = 12,
	},
	hyperVein = {
		minIntervalSeconds = 240,
		maxIntervalSeconds = 360,
		durationSeconds = 60,
		-- Multiplies the ore from each hit.
		oreMultiplier = 3,
		hitsToOvercharge = 5,
		-- For every drill and machine on the same floor.
		overchargePermille = 3_000,
		overchargeSeconds = 40,
	},
	geode = {
		-- Every this many hits on a geode node put one of this recipe's gems in the backpack.
		hitsToCrack = 6,
		recipe = "crack_geode",
	},
}

return HandTools
