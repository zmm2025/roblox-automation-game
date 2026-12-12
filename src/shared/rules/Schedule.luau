--!strict
-- When the server's events start and stop, and which one comes next. Times are in seconds on any clock that only goes
-- up.

local Content = require("../content/Content")
local Events = require("../content/Events")
local Hash = require("../sim/Hash")

export type Running = {
	kind: string,
	-- How many there have been, counting this one.
	number: number,
	startedAt: number,
	endsAt: number,
}

export type State = {
	seed: number,
	-- How many have started.
	count: number,
	nextAt: number,
	-- The last one to run, which the next can't be.
	last: string?,
	running: Running?,
}

export type Change = { kind: "Started", running: Running } | { kind: "Ended", running: Running }

-- Sets apart the different things rolled with one seed.
local KIND_ROLL, LENGTH_ROLL = 1, 2

local Schedule = {}

function Schedule.new(seed: number, now: number): State
	return { seed = seed, count = 0, nextAt = now + Content.events.server.firstSeconds, last = nil, running = nil }
end

function Schedule.kindOf(id: string): Events.Kind?
	for _, kind in Content.events.server.kinds do
		if kind.id == id then
			return kind
		end
	end
	return nil
end

-- The kind of the `number`th event, any but `last`.
function Schedule.pick(seed: number, number: number, last: string?): string
	local choices: { string } = {}
	for _, kind in Content.events.server.kinds do
		if kind.id ~= last then
			table.insert(choices, kind.id)
		end
	end
	return choices[Hash.list({ seed, KIND_ROLL, number }) % #choices + 1]
end

-- How long the `number`th event runs, if it is of this kind.
function Schedule.length(seed: number, number: number, id: string): number
	local kind = assert(Schedule.kindOf(id), `there is no event called {id}`)
	local spread = kind.maxSeconds - kind.minSeconds
	return kind.minSeconds + Hash.list({ seed, LENGTH_ROLL, number }) % (spread + 1)
end

local function begin(state: State, now: number, id: string): Running
	state.count += 1
	local running: Running = {
		kind = id,
		number = state.count,
		startedAt = now,
		endsAt = now + Schedule.length(state.seed, state.count, id),
	}
	state.running = running
	state.last = id
	state.nextAt = now + Content.events.server.intervalSeconds
	return running
end

-- Starts an event when one is due, and ends it when its time is up. Call it at least once a second.
function Schedule.step(state: State, now: number): Change?
	local running = state.running
	if running then
		if now < running.endsAt then
			return nil
		end
		state.running = nil
		return { kind = "Ended", running = running }
	elseif now < state.nextAt then
		return nil
	end
	return { kind = "Started", running = begin(state, now, Schedule.pick(state.seed, state.count + 1, state.last)) }
end

-- Ends the event running now, before its time is up: the Giant Geode once it has cracked, or a test. Nil when nothing
-- is running. The next one still starts when it was going to.
function Schedule.endNow(state: State, now: number): Change?
	local running = state.running
	if running == nil then
		return nil
	end
	state.running = nil
	running.endsAt = math.min(running.endsAt, now)
	return { kind = "Ended", running = running }
end

-- Starts an event now, of any kind, for testing. One that is running ends first: the changes are in order.
function Schedule.force(state: State, now: number, id: string): { Change }
	local changes: { Change } = {}
	local running = state.running
	if running then
		state.running = nil
		table.insert(changes, { kind = "Ended", running = running })
	end
	table.insert(changes, { kind = "Started", running = begin(state, now, id) })
	return changes
end

-- Seconds until the next one starts, or until the one running ends.
function Schedule.secondsLeft(state: State, now: number): number
	local running = state.running
	return math.max(0, (if running then running.endsAt else state.nextAt) - now)
end

-- Whether an event starts within so many seconds, or one is running.
function Schedule.isNear(state: State, now: number, seconds: number): boolean
	return state.running ~= nil or state.nextAt - now <= seconds
end

return Schedule
