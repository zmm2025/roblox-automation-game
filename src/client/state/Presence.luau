--!strict
-- Whether the player is there to see what happens: the game's window has focus, and they have touched a key, the mouse,
-- a stick or the screen in the last two minutes. What they earned waits in the notices while they are away, and only counts down its
-- time once they are back, so a reward that came while they looked away, or went to get a drink, is still there to read.
-- Pure, so the tests run it under Lune.
--   local presence = Presence.new(os.clock())
--   Presence.input(presence, os.clock())
--   Presence.here(presence, os.clock())  --> true

export type State = {
	focused: boolean,
	lastInput: number,
	-- Set by a test command to hold the player away, or here, whatever they do.
	forced: boolean?,
}

local Presence = {}

-- With no input for this long, the player is taken to be away. Long enough that a player who stands and watches their
-- factory for a minute, touching nothing, is still there: the same two minutes after which Roblox calls a player idle.
Presence.AWAY_SECONDS = 120

function Presence.new(now: number): State
	return { focused = true, lastInput = now, forced = nil }
end

-- The player did something.
function Presence.input(state: State, now: number)
	state.lastInput = now
end

-- The game's window gained or lost focus. Coming back to it counts as being there.
function Presence.focus(state: State, focused: boolean, now: number)
	state.focused = focused
	if focused then
		state.lastInput = now
	end
end

function Presence.here(state: State, now: number): boolean
	if state.forced ~= nil then
		return state.forced
	end
	return state.focused and now - state.lastInput < Presence.AWAY_SECONDS
end

-- How long something on screen has left after `step` more seconds: its time only runs while the player is there and
-- nothing covers it.
function Presence.countdown(left: number, step: number, here: boolean, covered: boolean): number
	if here and not covered then
		return left - step
	end
	return left
end

return Presence
