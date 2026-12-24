--!strict
-- When a quest to sell something has stopped, and what gets it going again (Mend). A quest whose count goes up is left
-- alone, and so is one whose line is only slow: the plot is looked over, a little in each frame, once nothing has counted
-- for a few seconds and for longer than that line has ever taken from one sale to the next. What it finds stands until the
-- count goes up or something is built, and is looked at again now and then, as what is on the belts changes too. No Roblox
-- APIs, so the tests run it under Lune.
--   stalled:count(now, "2 5", progress)     how far the quest under way has got
--   stalled:sold(now, "glowglass", built)   the factory sold something
--   stalled:look(now, key, preview, wanted, ask)  what to do about it, if anything, and whether anything at all gets sold
--   stalled:run(0.002)                      goes on looking for about 2 ms: call it every frame
--   stalled:stop()                          nothing of this is asked for now
--   Stalled.leads(step)                     whether a fix goes before what the quest's own steps say
--   Stalled.step(fix, state)                that as a step of the guide

local Mend = require("./Mend")
local Preview = require("../build/Preview")
local Slices = require("./Slices")
local Steps = require("./Steps")

export type Ask = {
	preview: Preview.Preview,
	options: Mend.Options,
}

export type Stalled = {
	count: (self: Stalled, now: number, quest: string, progress: number) -> (),
	-- `built` changes with whatever the player does to the factory.
	sold: (self: Stalled, now: number, item: string, built: number) -> (),
	-- `key` is what is built, as text that changes when it does. `ask` is called when it looks the plot over.
	look: (
		self: Stalled,
		now: number,
		key: string,
		preview: Preview.Preview,
		wanted: { string },
		ask: () -> Ask
	) -> (Mend.Fix?, boolean),
	run: (self: Stalled, seconds: number) -> (),
	stop: (self: Stalled) -> (),
	idle: (self: Stalled, now: number) -> number,
}

export type State = Steps.Saving & {
	-- What the fix costs. Nil when it costs nothing.
	price: number?,
	cash: number,
	-- The part in hand.
	part: string?,
	-- The floor of their own that the player is on, if any.
	standing: number?,
	-- Whether anything they have built sells something, so that the cash comes by itself.
	earns: boolean,
}

local Stalled = {}

-- How long nothing has counted before it looks.
Stalled.IDLE_SECONDS = 4
-- And how many times as long as a line has ever taken from one sale to the next, out of the last few.
Stalled.SLOW_TIMES = 1.5
Stalled.GAPS = 20
-- What is still on its way to be sold counts as selling for no longer than this after the last that was.
Stalled.COMING_SECONDS = 120
-- How long after one look comes the next.
Stalled.AGAIN_SECONDS = 5

-- How a kind of item has been selling: when the last one was, what was built then, and how long it took from each of the
-- last few to the next.
type Pace = { at: number, built: number, gaps: { number } }

-- Whether what a fix asks for is still to be done, going by what is built now.
local function isLeft(fix: Mend.Fix, preview: Preview.Preview): boolean
	local building = fix.building
	if building then
		local now = preview:building(building.id)
		return now ~= nil
			and now.x == building.x
			and now.z == building.z
			and now.rot == building.rot
			and now.config == building.config
			and (now.paused == true) == (building.paused == true)
	end
	local at: any = if fix.path then fix.path[1] else fix.spot
	if at == nil then
		return true
	end
	local there = preview:at(fix.floor, at.x, at.z)
	return there == nil or (there.typeId ~= fix.pick and there.typeId ~= "bridge")
end

-- `sliceSeconds` is how long a new search goes on for at once. `clock` is for the tests.
function Stalled.new(sliceSeconds: number, clock: (() -> number)?): Stalled
	local quest: string? = nil
	local progress = 0
	local countedAt = -math.huge
	local job: any = nil
	local jobKey: string? = nil
	local foundKey: string? = nil
	local foundAt = -math.huge
	local fix: Mend.Fix? = nil
	local earns = true
	local paces: { [string]: Pace } = {}

	local stalled = {} :: any

	-- What it was looking for, or found, was about how things stood then.
	local function forget()
		fix, foundKey, job, jobKey = nil, nil, nil, nil
	end

	function stalled.count(_self: any, now: number, id: string, count: number)
		if id ~= quest or count > progress then
			countedAt = now
			forget()
		end
		quest, progress = id, count
	end

	-- How long nothing has counted for the quest, in seconds.
	function stalled.idle(_self: any, now: number): number
		return now - countedAt
	end

	function stalled.stop(_self: any)
		forget()
	end

	function stalled.sold(_self: any, now: number, item: string, built: number)
		local pace = paces[item]
		if pace == nil then
			paces[item] = { at = now, built = built, gaps = {} }
			return
		end
		-- How long it took the player to put something right says nothing about the line.
		if pace.built == built then
			table.insert(pace.gaps, now - pace.at)
			if #pace.gaps > Stalled.GAPS then
				table.remove(pace.gaps, 1)
			end
		end
		pace.at, pace.built = now, built
	end

	-- Whether the next of some items may well just not have been sold yet, as slowly as their line makes them.
	local function isSlow(now: number, wanted: { string }): boolean
		local last, usual = -math.huge, math.huge
		for _, item in wanted do
			local pace = paces[item]
			if pace then
				last = math.max(last, pace.at)
				if #pace.gaps > 0 then
					-- Any of them will do, so it takes no longer than the quickest.
					usual = math.min(usual, math.max(table.unpack(pace.gaps)))
				end
			end
		end
		return usual < math.huge and now - last < usual * Stalled.SLOW_TIMES
	end

	function stalled.look(
		_self: any,
		now: number,
		key: string,
		preview: Preview.Preview,
		wanted: { string },
		ask: () -> Ask
	): (Mend.Fix?, boolean)
		if now - countedAt < Stalled.IDLE_SECONDS or isSlow(now, wanted) then
			return nil, earns
		end
		if job and jobKey ~= key then
			-- It was about what was built before.
			job, jobKey = nil, nil
		end
		if job == nil and (foundKey ~= key or now - foundAt >= Stalled.AGAIN_SECONDS) then
			job, jobKey =
				Slices.new(function(rest): any
					local asked = ask()
					rest()
					local options = table.clone(asked.options)
					options.rest = rest
					if now - countedAt >= Stalled.COMING_SECONDS then
						options.carries = nil
					end
					return table.pack(Mend.find(asked.preview, wanted, options))
				end, clock), key
			job:run(sliceSeconds)
		end
		if job and job.done then
			local result = job.result
			fix, earns = nil, true
			if result then
				fix, earns = result[1], result[3]
			end
			foundKey, foundAt = key, now
			job, jobKey = nil, nil
		elseif fix and foundKey ~= key and not isLeft(fix, preview) then
			fix = nil
		end
		return fix, earns
	end

	function stalled.run(_self: any, seconds: number)
		if job and not job.done then
			job:run(seconds)
		end
	end

	return stalled
end

-- What to say for a machine: on a line's belt, by the drill it works for, or wherever the player likes.
local function machineId(fix: Mend.Fix): string
	if fix.spot and fix.part == "forge" then
		return if fix.onBelt then "place_forge" else "place_forge_drill"
	elseif fix.spot and fix.part == "cracker" then
		return if fix.onBelt then "gem_cracker" else "gem_cracker_drill"
	end
	return if fix.part == "assembler"
		then "place_crafter"
		elseif fix.part == "cracker" then "place_cracker"
		else "place_machine"
end

local function drillId(fix: Mend.Fix): string
	return if fix.item == "sunstone_ore"
		then "place_drill"
		elseif fix.item == "geode" then "gem_drill"
		else "place_drill_on"
end

-- Whether what gets the quest's item selling again goes before the step the quest itself has: once there is nothing more to
-- do in that, while it is left to Leads, and when all it says is where the item is made. Otherwise the two could send the
-- player to and fro, when the line has stopped on another layer than that.
function Stalled.leads(step: Steps.Step?): boolean
	return step == nil or step.id == "watch" or step.id == "go_floor" or step.target == "cracker"
end

-- The one step a fix comes down to for now: to the floor it is on first, and to the cash for what it takes.
function Stalled.step(fix: Mend.Fix, state: State): Steps.Step
	if state.standing == nil then
		return Steps.goHome(nil)
	end
	local pick = fix.pick
	if pick and state.price and state.cash < state.price then
		local made = Steps.save(state, "save_part")
		if state.earns then
			made = { id = "wait_part", target = nil, pick = nil, part = nil, anchor = nil }
		end
		made.part = pick
		return made
	end
	if state.standing ~= fix.floor then
		return { id = "go_floor", target = nil, pick = nil, part = nil, anchor = `floor{fix.floor}` }
	end
	local id = if fix.id == "place_machine"
		then machineId(fix)
		elseif fix.id == "place_drill" then drillId(fix)
		elseif fix.id == "place_lift" and fix.config == 1 then "place_lift_up"
		else fix.id
	local cell: any = if fix.path then fix.path[1] else fix.spot or fix.building
	return {
		id = id,
		target = if cell or fix.rocks then "fix" else nil,
		pick = if pick and state.part ~= pick then pick else nil,
		part = fix.part,
		anchor = nil,
		at = if cell then `{fix.floor} {cell.x},{cell.z}` else `{fix.floor}`,
	}
end

return Stalled
