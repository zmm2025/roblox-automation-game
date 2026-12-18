--!strict
-- Whether a Drill whose output has been jammed for a while is held up by a machine that can't keep up, and what to
-- suggest. No Roblox APIs, so the tests run it under Lune:
--   Bottleneck.advice({ jammedTicks = 400, busy = 0.95, reason = nil, mixes = false, canSplit = true })
--     --> "bottleneck_more"

export type Seen = {
	-- How long the Drill has said "Output jammed", in ticks: 10 a second.
	jammedTicks: number,
	-- The machine at the end of its line: how much of the time it is working, from 0 to 1, and why it has stopped.
	busy: number,
	reason: string?,
	-- Whether it has a recipe with more than one input.
	mixes: boolean,
	-- Whether a Splitter is unlocked.
	canSplit: boolean,
}

export type Advice = "bottleneck_more" | "bottleneck_sides"

local Bottleneck = {}

-- How long a Drill's output is jammed before the guide wonders why: long enough that it isn't a passing bunch.
Bottleneck.JAMMED_TICKS = 300
-- How much of the time a machine works to count as unable to keep up.
Bottleneck.BUSY = 0.8

function Bottleneck.advice(seen: Seen): Advice?
	if seen.jammedTicks < Bottleneck.JAMMED_TICKS then
		return nil
	end
	-- Waiting on one of its inputs while the belt is full of another: the belt can only bring one at a time.
	if seen.mixes and seen.reason == "needsItem" then
		return "bottleneck_sides"
	end
	if seen.canSplit and seen.reason == nil and seen.busy >= Bottleneck.BUSY then
		return "bottleneck_more"
	end
	return nil
end

return Bottleneck
