--!strict
-- When a quest to sell something has stopped, and what gets it going again (Mend). A quest whose count goes up is left
-- alone, and so is one whose line is only slow: the plot is looked over, a little in each frame, once nothing has counted
-- for a few seconds and for longer than that line has ever taken from one sale to the next. What it finds stands until the
-- count goes up or something is built, and is looked at again now and then, as what is on the belts changes too. What has
-- been done twice in one place and didn't last isn't asked for a third time, but the next best is. No Roblox APIs, so the
-- tests run it under Lune.
--   stalled:count(now, "2 5", progress)     how far the quest under way has got
--   stalled:sold(now, "glowglass", built)   the factory sold something
--   stalled:look(now, key, preview, wanted, ask, isJammed)  what to do about it, if anything, and whether anything gets sold
--   stalled:run(0.002)                      goes on looking for about 2 ms: call it every frame
--   stalled:stop()                          nothing of this is asked for now
--   Stalled.leads(step)                     whether a fix goes before what the quest's own steps say
--   Stalled.step(fix, state)                that as a step of the guide

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require("../factory/Kinds")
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
	-- `key` is what is built, as text that changes when it does. `ask` is called when it looks the plot over, and `isJammed`
	-- to know when a belt has been cleared: see World.isJammed.
	look: (
		self: Stalled,
		now: number,
		key: string,
		preview: Preview.Preview,
		wanted: { string },
		ask: () -> Ask,
		isJammed: ((id: number, item: string?) -> boolean)?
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
-- How long after one look comes the next, and the most that grows to while nothing is built and the answer stays the same.
Stalled.AGAIN_SECONDS = 5
Stalled.MOST_AGAIN_SECONDS = 40

-- How often the same thing is done in the same place before something else is asked for, and how often a belt is cleared that
-- what waits there will come to again, or won't: then each time gets it nearer, as there may be more old items on the belts
-- behind it. That is forgotten once the quest has gone on for so long without a word, but for a belt it comes back to.
Stalled.MOST_TIMES = 2
Stalled.MOST_CLEARS = 1
Stalled.MOST_OLD_CLEARS = 12
Stalled.SETTLED_SECONDS = 60

-- How a kind of item has been selling: when the last one was, what was built then, and how long it took from each of the
-- last few to the next.
type Pace = { at: number, built: number, gaps: { number } }

-- What the player has been asked for and hasn't done yet: what is built as of the last look at that, and how many of the part
-- there were, for a step that names no place.
type Said = { name: string, fix: Mend.Fix, key: string, parts: number }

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

-- How many of the part that a fix asks for there are on its floor, when any place for it will do. Nil for any other fix.
local function partsFor(fix: Mend.Fix, preview: Preview.Preview): number?
	if fix.pick == nil or fix.path or fix.spot or fix.building then
		return nil
	end
	local count = 0
	preview:each(function(building)
		count += if building.typeId == fix.pick and building.floor == fix.floor then 1 else 0
	end)
	return count
end

-- What a fix asks for and where, with what is around it, as text: the same again is the same step, unless something else has
-- changed there.
local function nameOf(fix: Mend.Fix, preview: Preview.Preview): string
	local words = { fix.id, `{fix.floor} {fix.pick or fix.part or ""} {fix.item or ""} {fix.config or ""}` }
	local at: any = if fix.path then fix.path[1] else fix.spot or fix.building
	if at == nil then
		return table.concat(words, " ")
	end
	local width, depth = 1, 1
	if fix.building then
		width, depth = Kinds.size(at.typeId, at.rot)
	elseif fix.spot then
		width, depth = at.width, at.depth
	end
	table.insert(words, `{at.x},{at.z}`)
	for z = at.z - 1, at.z + depth do
		for x = at.x - 1, at.x + width do
			local there = if Grid.inBounds(x, z) then preview:at(fix.floor, x, z) else nil
			table.insert(words, if there then `{there.typeId}{there.rot}{there.config}` else "-")
		end
	end
	return table.concat(words, " ")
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
	local again = Stalled.AGAIN_SECONDS
	local fix: Mend.Fix? = nil
	local earns = true
	local paces: { [string]: Pace } = {}
	-- How often each fix has been done, by what it is and where, those that no time makes up for, and the one that is asked for
	-- now. That stays for as long as it isn't done, though the search may be dropped in the meantime.
	local times: { [string]: number } = {}
	local forGood: { [string]: boolean } = {}
	local said: Said? = nil
	local saidAt = -math.huge

	local stalled = {} :: any

	-- What it was looking for, or found, was about how things stood then.
	local function forget()
		fix, foundKey, job, jobKey = nil, nil, nil, nil
	end

	-- Counts what was asked for once it is done.
	local function settle(preview: Preview.Preview, key: string, isJammed: ((id: number, item: string?) -> boolean)?)
		local one = said
		if one == nil then
			return
		end
		local isDone = false
		if one.fix.id == "clear_belt" and one.fix.building and isJammed then
			isDone = not isJammed(one.fix.building.id, one.fix.heap)
		end
		if one.key ~= key then
			one.key = key
			local parts = partsFor(one.fix, preview)
			if parts then
				isDone = parts > one.parts
				one.parts = math.min(parts, one.parts)
			else
				isDone = isDone or not isLeft(one.fix, preview)
			end
		end
		if isDone then
			times[one.name] = (times[one.name] or 0) + 1
			forGood[one.name] = one.fix.again == true
			said = nil
			forget()
		end
	end

	function stalled.count(_self: any, now: number, id: string, count: number)
		if id ~= quest then
			times, forGood, said = {}, {}, nil
		elseif count > progress and now - saidAt >= Stalled.SETTLED_SECONDS then
			-- Whatever was put right has lasted.
			said = nil
			for name in times do
				if not forGood[name] then
					times[name] = nil
				end
			end
		end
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
		-- How long it took the player to put something right says nothing about the line, nor how long it stood still.
		if pace.built == built and pace.at > saidAt then
			table.insert(pace.gaps, now - pace.at)
			if #pace.gaps > Stalled.GAPS then
				table.remove(pace.gaps, 1)
			end
		end
		pace.at, pace.built = now, built
	end

	-- Whether a fix has been tried as often as it is worth.
	local function isSpent(one: Mend.Fix, preview: Preview.Preview): boolean
		local most = if one.again
			then Stalled.MOST_CLEARS
			elseif one.id == "clear_belt" then Stalled.MOST_OLD_CLEARS
			else Stalled.MOST_TIMES
		return (times[nameOf(one, preview)] or 0) >= most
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
		ask: () -> Ask,
		isJammed: ((id: number, item: string?) -> boolean)?
	): (Mend.Fix?, boolean)
		settle(preview, key, isJammed)
		if now - countedAt < Stalled.IDLE_SECONDS or isSlow(now, wanted) then
			return nil, earns
		end
		if job and jobKey ~= key then
			-- It was about what was built before.
			job, jobKey = nil, nil
		end
		if job == nil and (foundKey ~= key or now - foundAt >= again) then
			job, jobKey =
				Slices.new(function(rest): any
					local asked = ask()
					rest()
					local options = table.clone(asked.options)
					options.rest = rest
					options.isSpent = function(one: Mend.Fix): boolean
						return isSpent(one, asked.preview)
					end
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
			local name = if fix then nameOf(fix, preview) else nil
			again = if name
					and said
					and name == said.name
					and foundKey == key
				then math.min(again * 2, Stalled.MOST_AGAIN_SECONDS)
				else Stalled.AGAIN_SECONDS
			foundKey, foundAt = key, now
			job, jobKey = nil, nil
			if fix == nil or name == nil then
				said = nil
			elseif said == nil or said.name ~= name then
				said = { name = name, fix = fix, key = key, parts = partsFor(fix, preview) or 0 }
			end
		end
		if fix then
			saidAt = now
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
			made = { id = "wait_part", target = nil, pick = nil, place = nil, part = nil, anchor = nil }
		end
		made.part = pick
		return made
	end
	if state.standing ~= fix.floor then
		return { id = "go_floor", target = nil, pick = nil, place = nil, part = nil, anchor = `floor{fix.floor}` }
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
		place = pick,
		part = fix.part,
		anchor = nil,
		at = if cell then `{fix.floor} {cell.x},{cell.z}` else `{fix.floor}`,
	}
end

return Stalled
