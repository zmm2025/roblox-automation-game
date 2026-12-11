--!strict
-- Decides how many ticks to run behind the server. The more, the longer commands have to arrive, but the longer the
-- player waits to see what they built.

local DelayControl = {}
DelayControl.__index = DelayControl

-- How long messages must come quickly for before the delay goes down by a tick.
local CALM_SECONDS = 15
-- Ticks to spare between a command arriving and it being needed.
local MARGIN = 1

type Limits = { start: number, least: number, most: number }

export type DelayControl = typeof(setmetatable(
	{} :: {
		ticks: number,
		limits: Limits,
		resyncsPerMinute: number,
		-- The slowest message since `since`, in ticks.
		worst: number,
		since: number?,
		-- When each recent resync was.
		resyncs: { number },
	},
	DelayControl
))

function DelayControl.new(limits: Limits, resyncsPerMinute: number): DelayControl
	return setmetatable({
		ticks = limits.start,
		limits = limits,
		resyncsPerMinute = resyncsPerMinute,
		worst = 0,
		since = nil :: number?,
		resyncs = {},
	}, DelayControl)
end

local function raise(self: DelayControl, ticks: number)
	self.ticks = math.clamp(math.max(ticks, self.ticks), self.limits.least, self.limits.most)
end

-- A message took `age` ticks to arrive.
function DelayControl.observe(self: DelayControl, age: number)
	self.worst = math.max(self.worst, age)
	raise(self, math.ceil(age + MARGIN))
end

-- A command arrived too late to run.
function DelayControl.late(self: DelayControl)
	self.worst = math.max(self.worst, self.ticks)
	raise(self, self.ticks + 1)
end

-- A plot had to be fetched again.
function DelayControl.resynced(self: DelayControl, now: number)
	table.insert(self.resyncs, now)
	while self.resyncs[1] < now - 60 do
		table.remove(self.resyncs, 1)
	end
	if #self.resyncs > self.resyncsPerMinute then
		raise(self, self.limits.most)
	end
end

-- Call every so often, so the delay can come down.
function DelayControl.update(self: DelayControl, now: number)
	local since = self.since
	if since == nil then
		self.since = now
		return
	elseif now - since < CALM_SECONDS then
		return
	end
	local last = self.resyncs[#self.resyncs]
	local unsettled = #self.resyncs > self.resyncsPerMinute and last and last > now - 60
	if not unsettled and math.ceil(self.worst + MARGIN) < self.ticks then
		self.ticks = math.max(self.ticks - 1, self.limits.least)
	end
	self.worst = 0
	self.since = now
end

return DelayControl
