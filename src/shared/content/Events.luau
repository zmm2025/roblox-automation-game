--!strict
-- What happens besides the factory: server events, meteors, the Giant Geode and Rush Quests. Hyper Veins are in
-- HandTools, and the Sparks each of these pays are in Tuning.

local Tuning = require("./Tuning")

export type Kind = {
	id: string,
	-- How long it runs, at least and at most.
	minSeconds: number,
	maxSeconds: number,
}

local Events = {
	server = {
		-- From one event's start to the next.
		intervalSeconds = Tuning.eventIntervalSeconds,
		-- The first one comes this long after the server starts.
		firstSeconds = 300,
		-- Chosen at random, never the same twice in a row. Their names are in Strings.events.
		kinds = {
			{ id = "goldRush", minSeconds = 60, maxSeconds = 90 },
			{ id = "overdrive", minSeconds = 60, maxSeconds = 90 },
			{ id = "meteorShower", minSeconds = 75, maxSeconds = 90 },
			{ id = "giantGeode", minSeconds = 75, maxSeconds = 90 },
		} :: { Kind },
	},

	goldRush = {
		-- Times as many rare variants, for everyone.
		luckPermille = 3_000,
	},

	overdrive = {
		-- Drills and machines only: the plot's speedPermille. Belts keep their speed.
		speedPermille = 2_000,
		-- It charges up for this long after it starts before the factories speed up.
		chargeSeconds = 3,
	},

	meteor = {
		-- How many land on each open floor of each plot, at most, and on each public ledge that anyone has reached.
		perFloor = 2,
		perLedge = 2,
		-- At most this many floors of a plot get them, from the deepest up.
		floors = 3,
		-- Hits before one is mined out.
		hits = 8,
		-- Each hit gives this many times the pickaxe's ore, of the layer the meteor is on.
		oreMultiplier = 4,
		-- Every this many hits on one gives a gem instead, as if a geode had cracked.
		gemEvery = 4,
		-- How many cells to try for each one before giving up.
		tries = 40,
	},

	-- Keeping a player's own meteor, their Hyper Veins and the banners of server events apart. See rules/Calm.
	calm = {
		-- None of them for a new player until they claim this quest of layer 1: they have a line of Drills and a Forge
		-- running by then. A server event still runs, but they aren't told.
		quest = 4,
		-- At least this long between the starts of any two, for one player.
		gapSeconds = 90,
		-- No Hyper Vein starts within this long after a server event ends.
		veinAfterEventSeconds = 60,
	},

	-- A small meteor of a new player's own, once in their first game, if no server event is about to start.
	miniMeteor = {
		-- After this much time in the game since they joined.
		atSeconds = 300,
		-- Not if a server event starts within this long.
		clearSeconds = 60,
		-- Only for a player who hasn't got further than this layer, and has never done a Recore.
		maxLayer = 2,
		-- It goes if it isn't mined out in this long.
		lifeSeconds = 120,
	},

	giantGeode = {
		-- The shared meter: hits needed for each player in the server, and at least this many.
		hitsPerPlayer = 60,
		leastHits = 100,
		-- Gems for each player who hit it, sold for them on the spot. The same weights as the Geode Cracker.
		gems = 3,
		-- On top of the event's own Sparks, when it cracks.
		sparks = 5,
		-- How close a hit has to be to its surface, in studs.
		reachStuds = 12,
		-- How big it is, across.
		sizeStuds = 16,
		-- It shows this many stages of breaking as its meter fills: a new one at each equal share of the hits.
		stages = 3,
	},

	rush = {
		-- From when one Rush Quest's time is up, even if it was won sooner, to the next being offered, at least and at most.
		minIntervalSeconds = 270,
		maxIntervalSeconds = 330,
		-- Never in a player's first this long in the server.
		firstSeconds = 180,
		-- How long the player has.
		durationSeconds = 180,
		-- What the factory sold over this long sets how many to ask for.
		measureSeconds = 60,
		-- Only something sold in each of this many equal parts of that time is asked for: what the factory makes
		-- steadily, not a rare drop it sold once.
		steadyParts = 4,
		-- Asks for this share of what the factory would sell at that pace, in permille. A factory's pace wavers, so a
		-- little under it still needs the player to keep it running and push; any more and most are missed.
		pushPermille = 950,
		-- Never fewer than this.
		leastCount = 5,
		-- When one can't be offered (the guide is busy, or nothing is being sold), it tries again this much later.
		retrySeconds = 30,
	},

	rareFinds = {
		-- One line in the ticker for everyone else.
		ticker = { golden = true },
		-- A banner across everyone else's screen.
		banner = { prismatic = true, voidheart = true },
		-- How long a line or a banner stays.
		tickerSeconds = 6,
		bannerSeconds = 4,
	},
}

return Events
