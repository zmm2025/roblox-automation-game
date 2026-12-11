--!strict

local HandTools = {
	pickaxe = {
		-- By upgrade level.
		orePerHit = { 1, 2, 3 },
		cooldownSeconds = 0.4,
	},
	backpack = {
		-- By upgrade level, before any bonus slots from orders.
		slots = { 10, 20, 40 },
		-- How close to the Core's intake or a Cash Portal sells what is inside.
		sellRangeStuds = 12,
	},
	richVein = {
		minIntervalSeconds = 240,
		maxIntervalSeconds = 360,
		durationSeconds = 60,
		orePerHit = 5,
		hitsToOvercharge = 5,
		-- For every drill on the same floor.
		overchargePermille = 3_000,
		overchargeSeconds = 40,
	},
	geode = {
		hitsToCrack = 3,
	},
}

return HandTools
