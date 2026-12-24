--!strict
-- Works out which tick the server is on. All times are workspace:GetServerTimeNow().

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)

local TICKS_PER_SECOND = Grid.TICKS_PER_SECOND
-- How far each message moves the estimate, and the error that is too big to smooth out: the server has stopped for a
-- moment and skipped ticks, which it won't make up.
local SMOOTHING = 0.2
local JUMP_TICKS = 4
-- How fast the playhead closes a gap, in parts of the gap per second, and the gap that it jumps over to go forward.
local CATCH_UP = 2.5
local FASTEST, SLOWEST = 2, 0
local SEEK_TICKS = 20

local ServerClock = {}
ServerClock.__index = ServerClock

export type ServerClock = typeof(setmetatable(
	{} :: {
		-- The tick that time 0 would have been.
		offset: number?,
		newest: number,
	},
	ServerClock
))

function ServerClock.new(): ServerClock
	return setmetatable({ offset = nil :: number?, newest = -1 }, ServerClock)
end

-- The server said that a tick ended at a time.
function ServerClock.observe(self: ServerClock, tick: number, serverTime: number)
	-- These can come out of order.
	if tick < self.newest then
		return
	end
	self.newest = tick
	local sample = tick - serverTime * TICKS_PER_SECOND
	local offset = self.offset
	if offset == nil or math.abs(sample - offset) > JUMP_TICKS then
		self.offset = sample
	else
		self.offset = offset + (sample - offset) * SMOOTHING
	end
end

-- The tick the server is on at a time, with a fraction for the part of the next one that has passed.
function ServerClock.estimate(self: ServerClock, now: number): number?
	local offset = self.offset
	return if offset then offset + now * TICKS_PER_SECOND else nil
end

-- Where to play from after `dt` seconds, for a playhead at `current` that should be at `target`. It waits when it's a
-- little ahead, and jumps forward when it's a long way behind. It jumps back when the server stopped for a moment:
-- waiting for it would stop the factories for as long again.
function ServerClock.advance(current: number?, target: number, dt: number): number
	if current == nil or target - current > SEEK_TICKS or current - target > SyncConfig.AHEAD_TICKS then
		return target
	end
	local expected = current + dt * TICKS_PER_SECOND
	local rate = math.clamp(1 + (target - expected) * CATCH_UP / TICKS_PER_SECOND, SLOWEST, FASTEST)
	return current + dt * TICKS_PER_SECOND * rate
end

return ServerClock
