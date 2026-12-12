--!strict

local Content = require("../../../src/shared/content/Content")
local Schedule = require("../../../src/shared/rules/Schedule")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SERVER = Content.events.server

-- Runs a schedule a second at a time, and lists what it did.
local function run(state: Schedule.State, from: number, to: number): { { at: number, change: Schedule.Change } }
	local changes = {}
	for now = from, to do
		local change = Schedule.step(state, now)
		if change then
			table.insert(changes, { at = now, change = change })
		end
	end
	return changes
end

describe("server events", function()
	it("start first after a few minutes, then on the interval", function()
		local state = Schedule.new(5, 100)
		local changes = run(state, 100, 100 + SERVER.firstSeconds + SERVER.intervalSeconds * 3)
		local starts = {}
		for _, entry in changes do
			if entry.change.kind == "Started" then
				table.insert(starts, entry.at)
			end
		end
		expect(starts).toEqual({
			100 + SERVER.firstSeconds,
			100 + SERVER.firstSeconds + SERVER.intervalSeconds,
			100 + SERVER.firstSeconds + SERVER.intervalSeconds * 2,
			100 + SERVER.firstSeconds + SERVER.intervalSeconds * 3,
		})
	end)

	it("each run for as long as their kind says, then end", function()
		local state = Schedule.new(9, 0)
		local changes = run(state, 0, 20_000)
		for i = 1, #changes, 2 do
			local started, ended = changes[i], changes[i + 1]
			if ended == nil then
				break
			end
			expect(started.change.kind).toBe("Started")
			expect(ended.change.kind).toBe("Ended")
			local kind = assert(Schedule.kindOf(started.change.running.kind))
			local length = ended.at - started.at
			expect(length >= kind.minSeconds and length <= kind.maxSeconds).toBe(true)
		end
	end)

	it("never run the same kind twice in a row, and run every kind", function()
		for seed = 1, 20 do
			local state = Schedule.new(seed, 0)
			local seen: { [string]: boolean } = {}
			local last: string? = nil
			for _, entry in run(state, 0, 30_000) do
				if entry.change.kind == "Started" then
					local kind = entry.change.running.kind
					expect(kind ~= last).toBe(true)
					seen[kind] = true
					last = kind
				end
			end
			for _, kind in SERVER.kinds do
				expect(seen[kind.id]).toBe(true)
			end
		end
	end)

	it("are the same for the same seed", function()
		expect(run(Schedule.new(3, 0), 0, 5000)).toEqual(run(Schedule.new(3, 0), 0, 5000))
	end)

	it("count down to the next one, and to the end of the one running", function()
		local state = Schedule.new(1, 0)
		expect(Schedule.secondsLeft(state, 0)).toBe(SERVER.firstSeconds)
		expect(Schedule.isNear(state, 0, 60)).toBe(false)
		expect(Schedule.isNear(state, SERVER.firstSeconds - 30, 60)).toBe(true)
		run(state, 0, SERVER.firstSeconds)
		local running = assert(state.running, "an event is running")
		expect(Schedule.secondsLeft(state, SERVER.firstSeconds + 10)).toBe(running.endsAt - SERVER.firstSeconds - 10)
	end)

	it("can be started on demand, ending the one running first", function()
		local state = Schedule.new(1, 0)
		local first = Schedule.force(state, 10, "overdrive")
		expect(#first).toBe(1)
		expect(first[1].running.kind).toBe("overdrive")
		local second = Schedule.force(state, 20, "giantGeode")
		expect(second[1].kind).toBe("Ended")
		expect(second[1].running.kind).toBe("overdrive")
		expect(second[2].kind).toBe("Started")
		expect(second[2].running.kind).toBe("giantGeode")
		-- The next one is an interval after this one.
		expect(state.nextAt).toBe(20 + SERVER.intervalSeconds)
	end)

	it("can end the event running early, keeping when the next one starts", function()
		local state = Schedule.new(5, 0)
		expect(Schedule.endNow(state, 1)).toBe(nil)
		Schedule.force(state, 10, "giantGeode")
		local nextAt = state.nextAt
		local change = Schedule.endNow(state, 30) :: any
		expect(change.kind).toBe("Ended")
		expect(change.running.kind).toBe("giantGeode")
		expect(change.running.endsAt).toBe(30)
		expect(state.running).toBe(nil)
		expect(state.nextAt).toBe(nextAt)
		-- Nothing more happens until the next one is due.
		expect(Schedule.step(state, 31)).toBe(nil)
		expect(Schedule.endNow(state, 32)).toBe(nil)
	end)
end)
