--!strict
-- When to teach clearing a Belt: once a run of Belts into a machine has stayed full for a while, though the machine is
-- working as fast as it can. Items then come as fast as they go, so the queue stands for good: not a fault, but it looks
-- like one. Pure, so the tests run it under Lune:
--   local state = BackedUp.new()
--   BackedUp.step(state, { { id = 7, full = true, busy = 1, stopped = false } }, os.clock())  --> 7 after SECONDS of it

export type Seen = {
	-- The machine.
	id: number,
	-- Whether a run of Belts into it is as full as it can be.
	full: boolean,
	-- How much of the time it has been working lately, from 0 to 1.
	busy: number,
	-- Whether it says it has stopped, for any reason.
	stopped: boolean,
}

export type State = {
	-- Since when each machine has been seen backed up, by os.clock().
	since: { [number]: number },
}

local BackedUp = {}

-- How long a run stays full before the tip comes up.
BackedUp.SECONDS = 15
-- How much of the time the machine has to be working to count as running at its full rate.
BackedUp.BUSY = 0.95

function BackedUp.new(): State
	return { since = {} }
end

-- Whether one machine is backed up now: its feed is full and it works flat out.
function BackedUp.isBacked(seen: Seen): boolean
	return seen.full and not seen.stopped and seen.busy >= BackedUp.BUSY
end

-- Looks at the machines in sight now. Returns one that has been backed up for SECONDS, or nil. A machine that isn't
-- seen, or isn't backed up, starts again from nothing.
function BackedUp.step(state: State, seen: { Seen }, now: number): number?
	local still: { [number]: number } = {}
	local found: number? = nil
	for _, one in seen do
		if BackedUp.isBacked(one) then
			local since = state.since[one.id] or now
			still[one.id] = since
			if now - since >= BackedUp.SECONDS and found == nil then
				found = one.id
			end
		end
	end
	state.since = still
	return found
end

return BackedUp
