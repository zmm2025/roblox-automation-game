--!strict
-- Long work done a little in each frame. The work calls `rest` wherever it may stop, and goes on from there in the next
-- slice once its time is up. No Roblox APIs, so the tests run it under Lune.
--   local job = Slices.new(function(rest) ... return found end)
--   job:run(0.002)     goes on for about 2 ms: true once it is done
--   job.result         what the work returned

local Slices = {}
Slices.__index = Slices

export type Job<T> = {
	done: boolean,
	result: T?,
	run: (self: Job<T>, seconds: number) -> boolean,
}

-- `clock` is for the tests.
function Slices.new<T>(work: (rest: () -> ()) -> T?, clock: (() -> number)?): Job<T>
	local now = clock or os.clock
	local stopAt = 0
	local job = { done = false, result = nil } :: any
	local thread = coroutine.create(function()
		return work(function()
			if now() >= stopAt then
				coroutine.yield()
			end
		end)
	end)

	function job.run(_self: any, seconds: number): boolean
		if job.done then
			return true
		end
		stopAt = now() + seconds
		local ok, result = coroutine.resume(thread)
		if not ok then
			-- Once: it can't go on.
			job.done = true
			error(debug.traceback(thread, result), 0)
		end
		if coroutine.status(thread) == "dead" then
			job.done, job.result = true, result
		end
		return job.done
	end

	return job
end

return Slices
