--!strict
-- Measures where the server's time goes between two frames, for finding what makes it fall behind. Off unless a Studio
-- test turns it on through SimDebug ("probe", "start"); then every stage that calls `add` or runs through `wrap` counts
-- towards the gap that ends at the next frame. Costs one check of a flag when off.
--   FrameProbe.wrap("economy", step)        a function that times itself as "economy"
--   FrameProbe.add("snapshot", seconds)     adds time to a stage by hand
--   FrameProbe.frame(dt, due, skipped)      SimService calls this at the start of each frame

local FrameProbe = {}

export type Frame = {
	-- os.clock() when the frame began, and the seconds since the one before.
	at: number,
	dt: number,
	-- Ticks run and ticks skipped in this frame.
	due: number,
	skipped: number,
	-- Seconds spent in each stage since the frame before, and in all of them.
	stages: { [string]: number },
	work: number,
}

-- A gap at least this long is kept for reading, with what ran in it.
local SLOW_SECONDS = 0.2
local MOST_SLOW = 200

local on = false
local startedAt = 0
local stages: { [string]: number } = {}
local frames = 0
local slow: { Frame } = {}
local totals: { [string]: number } = {}
local skippedTotal = 0
local behindCount = 0

function FrameProbe.isOn(): boolean
	return on
end

function FrameProbe.add(stage: string, seconds: number)
	if on then
		stages[stage] = (stages[stage] or 0) + seconds
	end
end

-- A function that does what `fn` does, timing each call as `stage` while the probe is on.
function FrameProbe.wrap<A..., R...>(stage: string, fn: (A...) -> R...): (A...) -> R...
	return function(...: A...): R...
		if not on then
			return fn(...)
		end
		local start = os.clock()
		local function finish(...: R...): R...
			FrameProbe.add(stage, os.clock() - start)
			return ...
		end
		return finish(fn(...))
	end
end

function FrameProbe.frame(dt: number, due: number, skipped: number)
	if not on then
		return
	end
	frames += 1
	local work = 0
	for stage, seconds in stages do
		work += seconds
		totals[stage] = (totals[stage] or 0) + seconds
	end
	if skipped > 0 then
		skippedTotal += skipped
		behindCount += 1
	end
	if (dt >= SLOW_SECONDS or skipped > 0) and #slow < MOST_SLOW then
		table.insert(slow, {
			at = os.clock() - startedAt,
			dt = dt,
			due = due,
			skipped = skipped,
			stages = stages,
			work = work,
		})
	end
	stages = {}
end

function FrameProbe.start()
	on = true
	startedAt = os.clock()
	stages = {}
	frames = 0
	slow = {}
	totals = {}
	skippedTotal = 0
	behindCount = 0
end

function FrameProbe.stop()
	on = false
end

-- What it has measured since it started.
function FrameProbe.read(): any
	return {
		on = on,
		seconds = os.clock() - startedAt,
		frames = frames,
		fellBehind = behindCount,
		skippedTicks = skippedTotal,
		totals = table.clone(totals),
		slow = table.clone(slow),
	}
end

return FrameProbe
