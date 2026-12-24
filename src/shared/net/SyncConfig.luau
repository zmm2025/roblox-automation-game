--!strict
-- How the factories are kept in step between the server and the clients, and how much a client may ask for.

local SyncConfig = {
	-- Server ----------------------------------------------------------------------------------------------------------

	-- The most ticks run in one frame. Any more are skipped.
	MAX_TICKS_PER_FRAME = 5,
	HASH_TICKS = 50,
	CLOCK_TICKS = 10,
	-- The least time between two layouts of one plot.
	LAYOUT_SECONDS = 2,

	-- How many messages of all kinds together a player may send at once, and how fast they get more. The rest are dropped
	-- unread. It is more than the limits on each kind added up, so honest play doesn't get near it. The exception is a
	-- connection that holds messages back for half a minute and then delivers them at once: see ANSWER_SECONDS.
	MESSAGE_LIMIT = { burst = 300, perSecond = 60 },
	-- How many messages of each kind, in the same way.
	BUILD_LIMIT = { burst = 20, perSecond = 10 },
	SUBSCRIBE_LIMIT = { burst = 12, perSecond = 2 },
	-- One bad moment can put every plot a client mirrors out of step at once, and there are six.
	RESYNC_LIMIT = { burst = 6, perSecond = 0.5 },
	-- A little faster than a pickaxe swings.
	MINE_LIMIT = { burst = 4, perSecond = 4 },
	-- Holding the buy button buys up to about eight a second.
	BUY_LIMIT = { burst = 10, perSecond = 10 },
	CLAIM_LIMIT = { burst = 20, perSecond = 5 },
	-- Recores and blueprint rebuilds.
	REBUILD_LIMIT = { burst = 4, perSecond = 2 },
	-- The client waits until the player stops changing them, so this is plenty.
	VOLUMES_LIMIT = { burst = 5, perSecond = 1 },
	-- The same for what the game remembers about how they play: see rules/Remembered.
	REMEMBERED_LIMIT = { burst = 5, perSecond = 1 },
	-- The least time between two messages about a player's cash or their progress.
	PLAYER_SECONDS = 0.2,
	-- The most things one build request can do. The same as in network.blink.
	ACTIONS_PER_REQUEST = 500,

	-- Client ----------------------------------------------------------------------------------------------------------

	-- How many ticks a client's factories run behind the server's, which is the time commands have to arrive in. Only a
	-- connection that keeps being too slow for `most` goes on, up to `slowest`.
	DELAY = { start = 4, least = 3, most = 8, slowest = 20 },
	-- The most ticks run in one frame: a little behind, far behind, and just after a snapshot.
	STEPS = { normal = 2, catchUp = 4, fastForward = 20 },
	-- Further ahead of where they should be than this many ticks, a client's factories go back, and are fetched again: the
	-- server stopped for a moment, and won't run those ticks as they did. More than the delay can go up at once, which is
	-- no reason to go back.
	AHEAD_TICKS = 6,
	-- How many ticks a factory waits for the luck of a craft that is about to be done. Past that it guesses, and is fetched
	-- again.
	LUCK_TICKS = 10,
	-- Further behind than this, a snapshot is quicker than catching up.
	LOST_TICKS = 300,
	-- More resyncs than this in a minute, and the delay goes to `most`.
	RESYNCS_PER_MINUTE = 3,
	-- The least time between two requests to resync a plot.
	RESYNC_SECONDS = 2,
	-- The least and most distance to a plot to start and stop mirroring it, and how long to be past it to stop.
	SUBSCRIBE_STUDS = 160,
	UNSUBSCRIBE_STUDS = 220,
	UNSUBSCRIBE_SECONDS = 10,
	-- How long to hear from the server without an answer to a build request before giving up on it. The server may never
	-- have had it: see MESSAGE_LIMIT.
	ANSWER_SECONDS = 10,
}

return SyncConfig
