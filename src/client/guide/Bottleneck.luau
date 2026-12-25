--!strict
-- Whether a Drill whose output has been jammed for a while is held up by a machine that can't keep up, and what to
-- suggest. No Roblox APIs, so the tests run it under Lune:
--   Bottleneck.advice({ jammedTicks = 400, busy = 0.95, reason = nil, mixes = false, canSplit = true, count = 1 })
--     --> "bottleneck_more"
--
-- Finding that machine means following each jammed Drill's whole line, so Bottleneck.looker() keeps what was found for a
-- second:
--   local look = Bottleneck.looker()
--   local advice, values = look(now, key, find)   -- calls find only when a second is up or the key has changed

export type Seen = {
	-- How long the Drill has said "Jammed", in ticks: 10 a second.
	jammedTicks: number,
	-- The machine at the end of its line: how much of the time it is working, from 0 to 1, and why it has stopped.
	busy: number,
	reason: string?,
	-- Whether it has a recipe with more than one input.
	mixes: boolean,
	-- Whether a Splitter is unlocked.
	canSplit: boolean,
	-- How many of its kind the player has, on any floor.
	count: number,
}

export type Advice = "bottleneck_more" | "bottleneck_sides"

local Bottleneck = {}

-- How long a Drill's output is jammed before the guide wonders why: long enough that it isn't a passing bunch.
Bottleneck.JAMMED_TICKS = 300
-- How much of the time a machine works to count as unable to keep up.
Bottleneck.BUSY = 0.8
-- How long what was found is kept while nothing is built. A line jams for minutes, so a second late isn't noticed.
Bottleneck.LOOK_SECONDS = 1

function Bottleneck.advice(seen: Seen): Advice?
	if seen.jammedTicks < Bottleneck.JAMMED_TICKS then
		return nil
	end
	-- Waiting on one of its inputs while the belt is full of another: the belt can only bring one at a time.
	if seen.mixes and seen.reason == "needsItem" then
		return "bottleneck_sides"
	end
	-- "Add a second" is only true of the first.
	if seen.count == 1 and seen.canSplit and seen.reason == nil and seen.busy >= Bottleneck.BUSY then
		return "bottleneck_more"
	end
	return nil
end

-- Keeps what a search found. `key` stands for what the search looks at, such as the floor and what is built on it: a new
-- one searches again at once.
function Bottleneck.looker<T>(): (now: number, key: string, find: () -> (string?, T)) -> (string?, T)
	local foundAt = -math.huge
	local foundFor: string? = nil
	local found: string? = nil
	local values: T = nil :: any
	return function(now, key, find)
		if key ~= foundFor or now - foundAt >= Bottleneck.LOOK_SECONDS then
			foundAt, foundFor = now, key
			found, values = find()
		end
		return found, values
	end
end

return Bottleneck
