--!strict
-- The opening on joining, as a state machine: the title shows while the player's things load ("loading"), Play works
-- once they have ("title"), Play sweeps the camera down to their plot ("arriving"), and then they have control
-- ("playing"). Pure, so the tests run it under Lune; opening/Opening drives it.
--
-- It can never trap a player: anything that takes too long falls through to playing, and so does a skip from tooling.
--   local state = Flow.new(os.clock())
--   state = Flow.ready(state, now)            --> "title"
--   state = Flow.press(state, now)            --> "arriving"
--   state = Flow.tick(state, now)             --> "playing" if the arrival has run too long

export type Phase = "loading" | "title" | "arriving" | "playing"

-- Why it ended: Play and the arrival, a press during the arrival, a skip from tooling or a setting, something taking
-- too long, or an error.
export type Ending = "arrived" | "skipped" | "tooling" | "timeout" | "error"

export type State = {
	phase: Phase,
	-- When it entered this phase, and when the opening began, in seconds.
	since: number,
	began: number,
	ending: Ending?,
}

-- How the camera gets to the player.
export type Arrival = {
	floor: number,
	-- "sweep" flies down the shaft; "cut" fades to the plot, for reduced motion.
	kind: "sweep" | "cut",
	seconds: number,
}

-- What decides where and how a player arrives.
export type Visit = {
	-- They have played before (see Flow.isReturning).
	returning: boolean,
	-- Their deepest layer, and how many of their floors are open now. The landing floor must be open.
	deepest: number,
	open: number,
	-- The floor they were last on, when that's known.
	last: number?,
	-- Reduced motion.
	still: boolean,
}

local Flow = {}

-- How long the first arrival takes, and a returning player's.
Flow.SWEEP_SECONDS = 2.6
Flow.RETURN_SECONDS = 1.4
-- A cut: the fade to dark and back.
Flow.CUT_SECONDS = 0.5
-- A press this soon after Play is the same press, held or bounced, not a skip.
Flow.SKIP_GRACE = 0.35
-- The longest it waits for the player's things before it lets them play anyway (the HUD then says it's loading).
Flow.LOAD_LIMIT = 25
-- How much longer than planned an arrival may run before it is cut short.
Flow.ARRIVE_SLACK = 3

local function enter(state: State, phase: Phase, now: number, ending: Ending?): State
	return table.freeze({ phase = phase, since = now, began = state.began, ending = ending })
end

function Flow.new(now: number): State
	return table.freeze({ phase = "loading" :: Phase, since = now, began = now, ending = nil })
end

-- The player's things have loaded: Play works.
function Flow.ready(state: State, now: number): State
	if state.phase ~= "loading" then
		return state
	end
	return enter(state, "title", now)
end

-- Play on the title, or a press during the arrival, which skips the rest of it. Nothing while loading.
function Flow.press(state: State, now: number): State
	if state.phase == "title" then
		return enter(state, "arriving", now)
	elseif state.phase == "arriving" and now - state.since >= Flow.SKIP_GRACE then
		return enter(state, "playing", now, "skipped")
	end
	return state
end

-- The arrival is over.
function Flow.arrived(state: State, now: number): State
	if state.phase ~= "arriving" then
		return state
	end
	return enter(state, "playing", now, "arrived")
end

-- Straight to playing, from anywhere: tooling asked, or something went wrong.
function Flow.skip(state: State, now: number, ending: Ending?): State
	if state.phase == "playing" then
		return state
	end
	return enter(state, "playing", now, ending or "tooling")
end

-- Falls through to playing when loading, or an arrival of `seconds`, has gone on too long.
function Flow.tick(state: State, now: number, seconds: number?): State
	if state.phase == "loading" and now - state.since >= Flow.LOAD_LIMIT then
		return enter(state, "playing", now, "timeout")
	elseif state.phase == "arriving" and now - state.since >= (seconds or Flow.SWEEP_SECONDS) + Flow.ARRIVE_SLACK then
		return enter(state, "playing", now, "timeout")
	end
	return state
end

-- Whether the title or the arrival still has the screen.
function Flow.showing(state: State): boolean
	return state.phase ~= "playing"
end

-- Whether a player has played before: they have earned something, finished a quest, gone deeper, or done a Recore.
function Flow.isReturning(progress: { deepest: number, quest: number, lifetime: number, recores: number }): boolean
	return progress.deepest > 1 or progress.quest > 1 or progress.lifetime > 0 or progress.recores > 0
end

-- Where the player lands and how they get there. A new player sweeps down to floor 1; a returning one has a shorter
-- arrival, on the floor they were last on, or else their deepest. Reduced motion always cuts.
function Flow.arrival(visit: Visit): Arrival
	local open = math.max(visit.open, 1)
	local wanted = if visit.returning then visit.last or visit.deepest else 1
	local floor = math.clamp(wanted, 1, open)
	if visit.still then
		return { floor = floor, kind = "cut", seconds = Flow.CUT_SECONDS }
	end
	return {
		floor = floor,
		kind = "sweep",
		seconds = if visit.returning then Flow.RETURN_SECONDS else Flow.SWEEP_SECONDS,
	}
end

-- How far along the arrival is, from 0 to 1, eased in and out.
function Flow.progress(state: State, now: number, seconds: number): number
	if state.phase ~= "arriving" then
		return if state.phase == "playing" then 1 else 0
	end
	local t = math.clamp((now - state.since) / math.max(seconds, 1e-3), 0, 1)
	return t * t * t * (t * (t * 6 - 15) + 10)
end

return Flow
