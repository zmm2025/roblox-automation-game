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
		-- One that falls due during a server event waits this long, and again if the event is still on.
		waitSeconds = 45,
		durationSeconds = 60,
		-- Multiplies the ore from each hit.
		oreMultiplier = 3,
		hitsToOvercharge = 5,
		-- For every drill and machine on the same floor.
		overchargePermille = 3_000,
		overchargeSeconds = 60,
	},
	geode = {
		-- Every this many hits on a geode node put one of these recipes' gems in the backpack: the first that the
		-- player has unlocked. The last needs no unlocking.
		hitsToCrack = 6,
		recipes = { "crack_geode_rare", "crack_geode" },
	},
}

return HandTools
