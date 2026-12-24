--!strict
-- Decides how many ticks to run behind the server. The more, the longer commands have to arrive, but the longer the
-- player waits to see what they built.

local DelayControl = {}
DelayControl.__index = DelayControl

-- How often the delay may go up, and how long messages must come quickly for before it goes down. A tick each time, so
-- that one bad moment doesn't make it long.
local RAISE_SECONDS = 1
local CALM_SECONDS = 10
-- Resyncs this close together come from the same bad moment.
local SAME_SECONDS = 1
-- Ticks to spare between a command arriving and it being needed.
local MARGIN = 1

type Limits = { start: number, least: number, most: number }

export type DelayControl = typeof(setmetatable(
	{} :: {
		ticks: number,
		limits: Limits,
		resyncsPerMinute: number,
		-- The slowest messages since it could last go up, and go down, in ticks.
		recent: number,
		worst: number,
		raisedAt: number,
		calmAt: number,
		-- When each recent bad moment that needed a resync was.
		resyncs: { number },
	},
	DelayControl
))

function DelayControl.new(limits: Limits, resyncsPerMinute: number, now: number): DelayControl
	return setmetatable({
		ticks = limits.start,
		limits = limits,
		resyncsPerMinute = resyncsPerMinute,
		recent = 0,
		worst = 0,
		raisedAt = now,
		calmAt = now,
		resyncs = {},
	}, DelayControl)
end

-- A message took `age` ticks to arrive. A command that takes as long as the delay comes too late to run.
function DelayControl.observe(self: DelayControl, age: number)
	self.recent = math.max(self.recent, age)
	self.worst = math.max(self.worst, age)
end

-- A plot had to be fetched again. One bad moment can do that to every plot that is mirrored, and only counts once.
function DelayControl.resynced(self: DelayControl, now: number)
	local last = self.resyncs[#self.resyncs]
	if last and now - last < SAME_SECONDS then
		return
	end
	table.insert(self.resyncs, now)
	while self.resyncs[1] < now - 60 do
		table.remove(self.resyncs, 1)
	end
	if #self.resyncs > self.resyncsPerMinute then
		self.ticks = self.limits.most
	end
end

-- Call every frame.
function DelayControl.update(self: DelayControl, now: number)
	if now - self.raisedAt >= RAISE_SECONDS then
		if math.ceil(self.recent + MARGIN) > self.ticks then
			self.ticks = math.min(self.ticks + 1, self.limits.most)
		end
		self.recent = 0
		self.raisedAt = now
	end
	if now - self.calmAt >= CALM_SECONDS then
		local last = self.resyncs[#self.resyncs]
		local unsettled = #self.resyncs > self.resyncsPerMinute and last and last > now - 60
		if not unsettled and math.ceil(self.worst + MARGIN) < self.ticks then
			self.ticks = math.max(self.ticks - 1, self.limits.least)
		end
		self.worst = 0
		self.calmAt = now
	end
end

return DelayControl
