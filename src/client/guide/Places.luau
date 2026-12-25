--!strict
-- What the guide has worked out from the buildings, kept until something is built. What is built is looked at once, at
-- the start of each refresh, so everything in a refresh is about the same buildings. No Roblox APIs, so the tests run it
-- under Lune.
--   places:look(key)                       what is built now, as text that changes when it does
--   places:of("survey", find)              what `find` returned for that
--   places:search("forge", work)           the same for something that takes many frames, and whether it still does
--   places:run(0.002)                      goes on with a search for about 2 ms: call it every frame
--   places:mark(step, find)                where to point for a step: not kept while a search it needs goes on

local Slices = require("./Slices")

export type Places = {
	-- What was built when it last looked.
	key: string,
	look: (self: Places, key: string) -> (),
	of: <T>(self: Places, name: string, find: () -> T) -> T,
	search: <T>(self: Places, name: string, work: (rest: () -> ()) -> T?) -> (T?, boolean),
	-- Whether there was anything to go on with.
	run: (self: Places, seconds: number) -> boolean,
	mark: <T>(self: Places, step: string, find: () -> (T?, boolean?)) -> T?,
	-- Forgets the last mark.
	unmark: (self: Places) -> (),
}

local Places = {}

-- `sliceSeconds` is how long a new search goes on for at once. `clock` is for the tests.
function Places.new(sliceSeconds: number, clock: (() -> number)?): Places
	local found: { [string]: { any } } = {}
	local job: any = nil
	local jobFor: string? = nil
	local markFor: string? = nil
	local marked: any = nil

	local places = { key = "" } :: any

	function places.look(_self: any, key: string)
		if key ~= places.key then
			places.key = key
			found = {}
			-- It was about what was built before.
			job, jobFor = nil, nil
		end
	end

	function places.of(_self: any, name: string, find: () -> any): any
		local kept = found[name]
		if kept == nil then
			kept = { find() }
			found[name] = kept
		end
		return kept[1]
	end

	function places.search(_self: any, name: string, work: (rest: () -> ()) -> any): (any, boolean)
		if job == nil or jobFor ~= name then
			job, jobFor = Slices.new(work, clock), name
			-- A new player's floor needs no more than this.
			job:run(sliceSeconds)
		end
		return job.result, not job.done
	end

	function places.run(_self: any, seconds: number): boolean
		if job and not job.done then
			job:run(seconds)
			return true
		end
		return false
	end

	function places.mark(_self: any, step: string, find: () -> (any, boolean?)): any
		local key = `{step} {places.key}`
		if key ~= markFor then
			local isSearching: boolean? = nil
			marked, isSearching = find()
			markFor = if isSearching then nil else key
		end
		return marked
	end

	function places.unmark(_self: any)
		markFor, marked = nil, nil
	end

	return places
end

return Places
