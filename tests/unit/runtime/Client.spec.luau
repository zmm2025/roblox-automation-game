--!strict
-- The parts of the client's side of the simulation that work things out.

local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local place = require("../../place")

local DelayControl = place.load("src/client/sim/DelayControl")
local PlotRange = place.load("src/client/sim/PlotRange")
local ServerClock = place.load("src/client/sim/ServerClock")

local describe, it, expect = harness.describe, harness.it, harness.expect

local NOW = 1_765_432_100

describe("ServerClock", function()
	it("doesn't know the tick until it's told", function()
		expect(ServerClock.new():estimate(NOW)).toBe(nil)
	end)

	it("counts ten ticks a second", function()
		local clock = ServerClock.new()
		clock:observe(500, NOW)
		expect(clock:estimate(NOW)).toBeCloseTo(500, 1e-4)
		expect(clock:estimate(NOW + 1.25)).toBeCloseTo(512.5, 1e-4)
	end)

	it("smooths out small changes", function()
		local clock = ServerClock.new()
		clock:observe(500, NOW)
		clock:observe(508, NOW + 1)
		local first = clock:estimate(NOW + 1)
		expect(first).toBeCloseTo(509.6, 1e-4)
		for i = 2, 40 do
			clock:observe(498 + i * 10, NOW + i)
		end
		expect(clock:estimate(NOW + 40)).toBeCloseTo(898, 0.01)
	end)

	it("jumps after a long stop", function()
		local clock = ServerClock.new()
		clock:observe(500, NOW)
		clock:observe(520, NOW + 60)
		expect(clock:estimate(NOW + 60)).toBeCloseTo(520, 1e-4)
	end)

	it("jumps when the server has skipped some ticks", function()
		local clock = ServerClock.new()
		clock:observe(500, NOW)
		clock:observe(505, NOW + 1.2)
		expect(clock:estimate(NOW + 1.2)).toBeCloseTo(505, 1e-4)
	end)

	it("ignores messages that come out of order", function()
		local clock = ServerClock.new()
		clock:observe(500, NOW)
		clock:observe(490, NOW)
		expect(clock:estimate(NOW)).toBeCloseTo(500, 1e-4)
	end)
end)

describe("advance", function()
	-- Plays for some seconds towards a target that moves at full speed, and returns how far off it ends up.
	local function play(from: number, target: number, seconds: number): (number, number)
		local at = from
		local slowest = math.huge
		for frame = 1, seconds * 60 do
			local nextAt = ServerClock.advance(at, target + frame / 6, 1 / 60)
			slowest = math.min(slowest, nextAt - at)
			at = nextAt
		end
		return target + seconds * 10 - at, slowest
	end

	it("starts at the target", function()
		expect(ServerClock.advance(nil, 123.4, 1 / 60)).toBe(123.4)
	end)

	it("catches up without jumping", function()
		local off = play(0, 2, 3)
		expect(off).toBeCloseTo(0, 0.05)
	end)

	it("slows down when it's a little ahead, but doesn't go back", function()
		local off, slowest = play(6, 0, 5)
		expect(off).toBeCloseTo(0, 0.05)
		expect(slowest >= 0).toBe(true)
	end)

	it("jumps when it's far behind", function()
		expect(ServerClock.advance(0, 100, 1 / 60)).toBe(100)
	end)

	it("jumps back when it's far ahead, rather than wait for as long", function()
		expect(ServerClock.advance(400, 100, 1 / 60)).toBe(100)
	end)
end)

describe("DelayControl", function()
	local LIMITS = { start = 4, least = 3, most = 8, slowest = 20 }

	-- Runs for some seconds with a message every second.
	local function listen(delay: any, from: number, seconds: number, age: number)
		for second = 1, seconds do
			delay:observe(age)
			delay:update(from + second)
		end
	end

	it("comes down slowly while messages are quick", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		listen(delay, 0, 9, 0.8)
		expect(delay.ticks).toBe(4)
		listen(delay, 9, 1, 0.8)
		expect(delay.ticks).toBe(3)
		listen(delay, 10, 100, 0.8)
		expect(delay.ticks).toBe(3)
	end)

	it("goes up until messages come in time", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		listen(delay, 0, 1, 5.2)
		expect(delay.ticks).toBe(5)
		listen(delay, 1, 8, 5.2)
		expect(delay.ticks).toBe(7)
		listen(delay, 9, 8, 7.9)
		expect(delay.ticks).toBe(8)
		listen(delay, 17, 100, 1.5)
		expect(delay.ticks).toBe(3)
	end)

	it("goes past the most only for messages that keep being too slow for it", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		-- Two slow seconds at a time, however slow and however often.
		for i = 0, 19 do
			listen(delay, i * 3, 2, 50)
			listen(delay, i * 3 + 2, 1, 1)
		end
		expect(delay.ticks).toBe(8)
		listen(delay, 60, 30, 10.2)
		expect(delay.ticks).toBe(11)
		listen(delay, 90, 100, 10.2)
		expect(delay.ticks).toBe(11)
		listen(delay, 190, 30, 50)
		expect(delay.ticks).toBe(20)
		listen(delay, 220, 200, 1)
		expect(delay.ticks).toBe(3)
	end)

	it("comes back to the most as soon as messages have been quick for a while, whatever was fetched", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		listen(delay, 0, 5, 1)
		for second = 6, 30 do
			delay:observe(25)
			delay:resynced(second)
			delay:update(second)
		end
		expect(delay.ticks).toBe(20)
		listen(delay, 30, 20, 1)
		expect(delay.ticks).toBe(8)
	end)

	it("comes back only as far as messages still need", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		listen(delay, 0, 40, 25)
		expect(delay.ticks).toBe(20)
		listen(delay, 40, 60, 12.3)
		expect(delay.ticks).toBe(14)
	end)

	it("doesn't come back from past the most when nothing is heard at all", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		listen(delay, 0, 40, 14.5)
		for second = 41, 80 do
			delay:update(second)
		end
		expect(delay.ticks).toBe(15)
	end)

	it("stays past the most when plots are fetched again", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		listen(delay, 0, 40, 14.5)
		expect(delay.ticks).toBe(15)
		for second = 41, 46 do
			delay:resynced(second)
		end
		expect(delay.ticks).toBe(15)
	end)

	it("hardly moves for one slow moment", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		for _ = 1, 20 do
			delay:observe(30)
		end
		listen(delay, 0, 8, 0.8)
		expect(delay.ticks).toBe(5)
	end)

	it("goes to the most after too many resyncs", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		for second = 1, 3 do
			delay:resynced(second)
		end
		expect(delay.ticks).toBe(4)
		delay:resynced(4)
		expect(delay.ticks).toBe(8)
		listen(delay, 4, 50, 0.5)
		expect(delay.ticks).toBe(8)
		listen(delay, 54, 200, 0.5)
		expect(delay.ticks).toBe(3)
	end)

	it("counts plots that go wrong together once", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		for plot = 1, 6 do
			delay:resynced(plot / 60)
		end
		expect(delay.ticks).toBe(4)
	end)

	it("doesn't mind resyncs that are far apart", function()
		local delay = DelayControl.new(LIMITS, 3, 0)
		for i = 1, 20 do
			delay:resynced(i * 30)
		end
		expect(delay.ticks).toBe(4)
	end)
end)

describe("PlotRange", function()
	local function at(x: number, y: number, z: number): any
		local worldX, worldY, worldZ = WorldConfig.plotToWorldXYZ(3, x, y, z)
		return { X = worldX, Y = worldY, Z = worldZ }
	end

	it("measures how far a plot is", function()
		expect(PlotRange.distance(3, at(48, 10, 48), 1)).toBeCloseTo(0, 1e-6)
		expect(PlotRange.distance(3, at(-30, 10, 48), 1)).toBeCloseTo(30, 1e-6)
		expect(PlotRange.distance(3, at(48, 10, 196), 1)).toBeCloseTo(100, 1e-6)
		expect(PlotRange.distance(3, at(48, 148, 48), 1)).toBeCloseTo(100, 1e-6)
		expect(PlotRange.distance(3, at(48, -106, 48), 1)).toBeCloseTo(100, 1e-6)
	end)

	it("only counts floors that are open", function()
		expect(PlotRange.distance(3, at(48, -100, 48), 3)).toBe(0)
		expect(PlotRange.distance(3, at(48, -102, 48), 2)).toBeCloseTo(48, 1e-6)
	end)

	it("says when to start and stop mirroring", function()
		expect((PlotRange.wants(false, 161, nil, 0))).toBe(false)
		expect((PlotRange.wants(false, 160, nil, 0))).toBe(true)
		expect((PlotRange.wants(true, 219, nil, 0))).toBe(true)

		local wanted, leftAt = PlotRange.wants(true, 221, nil, 100)
		expect(wanted).toBe(true)
		expect(leftAt).toBe(100)
		expect((PlotRange.wants(true, 300, leftAt, 109.9))).toBe(true)
		expect((PlotRange.wants(true, 300, leftAt, 110))).toBe(false)
		-- Coming back in starts the wait again.
		expect(select(2, PlotRange.wants(true, 200, leftAt, 105))).toBe(nil)
	end)
end)
