--!strict
-- When a quest to sell something has stopped, and what gets it going again (Mend). A quest whose count goes up is left
-- alone: only once nothing has counted for a few seconds is the plot looked over, a little in each frame. What it finds
-- stands until something is built, and is looked at again now and then, as what is on the belts changes too. No Roblox
-- APIs, so the tests run it under Lune.
--   stalled:count(now, "2 5", progress)     how far the quest under way has got
--   stalled:look(now, key, ask)             what to do about it, if anything, and whether anything at all gets sold
--   stalled:run(0.002)                      goes on looking for about 2 ms: call it every frame
--   Stalled.step(fix, state)                that as a step of the guide

local Mend = require("./Mend")
local Preview = require("../build/Preview")
local Slices = require("./Slices")
local Steps = require("./Steps")

export type Ask = {
	preview: Preview.Preview,
	wanted: { string },
	options: Mend.Options,
}

export type Stalled = {
	count: (self: Stalled, now: number, quest: string, progress: number) -> (),
	-- `key` is what is built, as text that changes when it does. `ask` is called when it looks the plot over.
	look: (self: Stalled, now: number, key: string, preview: Preview.Preview, ask: () -> Ask) -> (Mend.Fix?, boolean),
	run: (self: Stalled, seconds: number) -> (),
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
-- How long after one look comes the next.
Stalled.AGAIN_SECONDS = 5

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

	local stalled = {} :: any

	function stalled.count(_self: any, now: number, id: string, count: number)
		if id ~= quest or count > progress then
			countedAt = now
			if id ~= quest then
				fix, foundKey, job, jobKey = nil, nil, nil, nil
			end
		end
		quest, progress = id, count
	end

	-- How long nothing has counted for the quest, in seconds.
	function stalled.idle(_self: any, now: number): number
		return now - countedAt
	end

	function stalled.look(
		_self: any,
		now: number,
		key: string,
		preview: Preview.Preview,
		ask: () -> Ask
	): (Mend.Fix?, boolean)
		if now - countedAt < Stalled.IDLE_SECONDS then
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
					local options = table.clone(asked.options)
					options.rest = rest
					return table.pack(Mend.find(asked.preview, asked.wanted, options))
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
