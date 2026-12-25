--!strict
-- The floors a player had before a Recore, and how to build them again.

local Catalog = require("../sim/Catalog")
local Flow = require("./Flow")
local Grid = require("../sim/Grid")
local Lookup = require("./Lookup")
local Placement = require("../sim/Placement")
local Prices = require("./Prices")
local StandIns = require("./StandIns")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")

-- Each floor's buildings, by its number. A lift is on the floor it takes items from. Plain data, to be saved as it is.
export type Saved = { { Types.LayoutBuilding } }

-- What there is now. `view` is world:placement's, `owned` counts the buildings, `levels` are the plot's upgrades and
-- `recipes` the boosted ones it has, by id.
export type Plot = {
	view: Placement.View,
	owned: Prices.Owned,
	levels: Upgrades.Levels,
	recipes: { [string]: boolean }?,
}

export type Rebuild = {
	-- What to do, in order. It all fits.
	commands: { Types.Command },
	-- How many buildings that puts down or upgrades. Clearing one out of the way, or setting a filter or a channel, isn't
	-- one more.
	built: number,
	-- What that costs, less what it pays back for what was in the way.
	price: number,
	-- What the rest of the floor would cost after that, and the first thing of it that is worth buying.
	left: number,
	next: number?,
	-- The other floor that has to be back first, when that is all that the rest waits for.
	waitsFor: number?,
}

-- A building to have, and how far it has been taken on the copy. Tier 0 is not there yet.
type Job = {
	entry: Types.LayoutBuilding,
	-- Its number on the copy, which is the one on the plot if it is there already.
	at: number,
	before: number,
	tier: number,
	wanted: number,
	place: number,
	-- The belts that could run through its place until it is there. See StandIns.
	ways: { { Types.LayoutBuilding } }?,
}

-- Something to do: take a job to a tier.
type Step = { job: Job, tier: number }

-- One change to the copy, and how to take it back.
type Undo = () -> ()

-- How much less a floor may seem to earn after a step, as the flows are an estimate.
local SLACK = 0.01

-- Past this much work (see Flow.effort), it no longer goes back to what didn't help before.
local MOST_EFFORT = 30_000

local Blueprints = {}

-- Saves what is on a plot, as world:layout returns it. A floor with nothing on it keeps what was saved for it before.
function Blueprints.capture(layout: { Types.LayoutBuilding }, before: Saved?): Saved
	local saved: Saved = {}
	local function floorOf(number: number): { Types.LayoutBuilding }
		for floor = #saved + 1, number do
			saved[floor] = {}
		end
		return saved[number]
	end
	for _, entry in layout do
		table.insert(floorOf(entry.floor), table.clone(entry))
	end
	for floor, list in before or {} :: Saved do
		if #list > 0 and #floorOf(floor) == 0 then
			for _, entry in list do
				table.insert(saved[floor], table.clone(entry))
			end
		end
	end
	return saved
end

-- Calls `visit` with the floor and key of each cell that a building covers.
local function eachCell(entry: Types.LayoutBuilding, visit: (floor: number, key: number) -> ())
	local def = Lookup.buildings[entry.typeId]
	local width, depth = Grid.size(def.width, def.depth, entry.rot)
	for x = entry.x, entry.x + width - 1 do
		for z = entry.z, entry.z + depth - 1 do
			local key = Grid.cell(x, z)
			visit(entry.floor, key)
			if def.kind == "lift" then
				visit(Placement.liftFloor(entry.floor, entry.config), key)
			end
		end
	end
end

-- Whether what is on the grid is already the building wanted, whatever its tier and settings.
local function matches(there: any, entry: Types.LayoutBuilding): boolean
	if there.typeId ~= entry.typeId or there.floor ~= entry.floor or there.rot ~= entry.rot then
		return false
	end
	local isLift = Lookup.buildings[entry.typeId].kind == "lift"
	return there.x == entry.x and there.z == entry.z and (not isLift or there.config % 2 == (entry.config or 0) % 2)
end

-- How much of a floor's blueprint is there, from 0 to 1, by the number of buildings that cost cash. 1 for a floor with none.
function Blueprints.share(view: Placement.View, saved: Saved, floor: number): number
	local all, back = 0, 0
	for _, entry in saved[floor] or {} :: { Types.LayoutBuilding } do
		if Prices.place(entry.typeId, floor, 0) > 0 then
			all += 1
			local there = if floor <= view.floors then Placement.at(view, floor, entry.x, entry.z) else nil
			if there and matches(there, entry) then
				back += 1
			end
		end
	end
	return if all > 0 then back / all else 1
end

-- The config a building will have once it is placed.
local function configOf(view: Placement.View, entry: Types.LayoutBuilding): number
	if entry.filter == Catalog.ANY_VARIANT_FILTER then
		return Catalog.ANY_VARIANT
	elseif entry.filter then
		return view.catalog.itemIndex[entry.filter] or 0
	end
	return entry.config or 0
end

-- A lift to a floor that is still locked is a belt until it opens, so that nothing backs up behind it.
local function unlocked(entry: Types.LayoutBuilding, floors: number): Types.LayoutBuilding
	local isLift = Lookup.buildings[entry.typeId].kind == "lift"
	if not isLift or Placement.liftFloor(entry.floor, entry.config) <= floors then
		return entry
	end
	return { typeId = "belt", floor = entry.floor, x = entry.x, z = entry.z, rot = entry.rot }
end

-- The first floor above one that still misses a Drill of its own.
local function missesDrill(view: Placement.View, saved: Saved, floor: number): number?
	for above = 1, floor - 1 do
		for _, entry in saved[above] or {} :: { Types.LayoutBuilding } do
			if Lookup.buildings[entry.typeId].kind == "drill" then
				local there = Placement.at(view, above, entry.x, entry.z)
				if there == nil or there.typeId ~= entry.typeId then
					return above
				end
			end
		end
	end
	return nil
end

-- Whether a floor of the blueprint is locked, or misses anything of its own.
local function isMissing(view: Placement.View, list: { Types.LayoutBuilding }): boolean
	for _, entry in list do
		local there = if entry.floor <= view.floors then Placement.at(view, entry.floor, entry.x, entry.z) else nil
		if there == nil or there.typeId ~= unlocked(entry, view.floors).typeId then
			return true
		end
	end
	return false
end

-- The lifts from the floor above to one, where a belt still is in their place.
local function liftsTo(view: Placement.View, saved: Saved, floor: number): { Types.LayoutBuilding }
	local lifts: { Types.LayoutBuilding } = {}
	for _, entry in saved[floor - 1] or {} :: { Types.LayoutBuilding } do
		local isLift = Lookup.buildings[entry.typeId].kind == "lift"
		if isLift and Placement.liftFloor(entry.floor, entry.config) == floor then
			local there = Placement.at(view, entry.floor, entry.x, entry.z)
			if there and there.typeId == "belt" and there.rot == entry.rot then
				table.insert(lifts, entry)
			end
		end
	end
	return lifts
end

-- Whether any of some steps is about a Drill. The floor below may wait for those, so they can't wait for it.
local function holdsDrill(steps: { [Step]: boolean }): boolean
	for step in steps do
		if Lookup.buildings[step.job.entry.typeId].kind == "drill" then
			return true
		end
	end
	return false
end

-- Works out how to build a floor again. What doesn't fit is left out.
--
-- With `cash`, it stops at the first thing that can't be paid for: everything goes down at Mk 1 first, then Mk 2, and so
-- on, so doing it again later carries on. No step makes the factory earn less than before it: a building that would, such
-- as a Crafter whose second line isn't back, waits until it helps. What is in the way is removed only for what goes down
-- in its place, and until a machine is there, belts run through its place where that sells. A large factory takes a while
-- to work out. `pause` is called every few milliseconds of it, and may yield.
function Blueprints.rebuild(plot: Plot, saved: Saved, floor: number, cash: number?, pause: (() -> ())?): Rebuild
	local view, levels = plot.view, plot.levels
	local commands: { Types.Command } = {}
	local result: Rebuild = { commands = commands, built = 0, price = 0, left = 0 }
	local list = saved[floor]
	if list == nil or floor > view.floors then
		return result
	end

	local counts: Prices.Owned = {}
	for typeId, floors in plot.owned do
		counts[typeId] = table.clone(floors)
	end

	-- Keep what is there already.
	local jobs: { Job } = {}
	local kept: { [number]: boolean } = {}
	-- What each floor will have on each cell.
	local planned: { { [number]: Types.LayoutBuilding } } = {}
	local function plan(number: number): { Types.LayoutBuilding }
		local entries: { Types.LayoutBuilding } = {}
		for index, original in saved[number] or {} :: { Types.LayoutBuilding } do
			local entry = unlocked(original, view.floors)
			entries[index] = entry
			eachCell(entry, function(on, key)
				planned[on] = planned[on] or {}
				planned[on][key] = entry
			end)
		end
		return entries
	end
	local settings: { { id: number, config: number } } = {}
	local function add(entry: Types.LayoutBuilding, place: number)
		local there = Placement.at(view, entry.floor, entry.x, entry.z)
		local isLane = Upgrades.isLane(entry.typeId)
		local job: Job = {
			entry = entry,
			at = 0,
			before = 0,
			tier = 0,
			wanted = if isLane then 1 else entry.tier or 1,
			place = place,
			ways = nil,
		}
		if there and there.id > 0 and matches(there, entry) then
			kept[there.id] = true
			job.at, job.before, job.tier = there.id, there.tier, there.tier
			job.wanted = if isLane then there.tier else math.max(there.tier, job.wanted)
			local config = configOf(view, entry)
			if config ~= there.config then
				table.insert(settings, { id = there.id, config = config })
				table.insert(
					commands,
					{ kind = "Configure", id = there.id, config = entry.config, filter = entry.filter }
				)
			end
		end
		table.insert(jobs, job)
	end
	-- What is free comes first, and the rest goes in the order it was first placed.
	for index, entry in plan(floor) do
		add(entry, if Prices.place(entry.typeId, floor, 0) == 0 then index - #list else index)
	end
	-- A lift down to this floor may only help once this floor can take what it brings, so it is part of both.
	for _, entry in liftsTo(view, saved, floor) do
		add(entry, 0.5)
	end
	table.sort(jobs, function(a, b)
		return a.place < b.place
	end)
	local steps: { Step } = {}
	for tier = 1, 4 do
		for _, job in jobs do
			if job.tier < tier and job.wanted >= tier then
				table.insert(steps, { job = job, tier = tier })
			end
		end
	end
	if #steps == 0 then
		return result
	end

	local flow = Flow.new(view, plot.recipes, pause)
	-- What is there now. The plot may change while this is being worked out.
	local before: { number } = {}
	for id in flow.plot.byId do
		if id > 0 then
			table.insert(before, id)
		end
	end
	table.sort(before)
	for _, setting in settings do
		flow:configure(setting.id, setting.config)
	end
	local copy: Placement.View = flow.plot :: any
	flow:solve()
	local budget = cash or math.huge
	-- What has been done on the copy, to be judged together, and what each did so far.
	local undos: { Undo } = {}
	local done: { [Step]: boolean } = {}
	local held: { [Step]: boolean } = {}
	-- The places that a step has to do with: where it puts something, and what it takes away for that.
	local touched: { [Step]: { number } } = {}
	-- The belts in the place of a machine that isn't there yet, by the job.
	local standIns: { [Job]: { number } } = {}
	local beltTier = Upgrades.placeTier(levels, "belt")

	local function pay(price: number)
		result.price += price
	end

	-- Takes a building off the copy, for what it pays back.
	local function clear(there: any)
		local back =
			Prices.refund(there.typeId, there.floor, Prices.owned(counts, there.typeId, there.floor), there.tier)
		pay(-back)
		Prices.adjust(counts, there, -1)
		flow:remove(there.id)
		table.insert(undos, function()
			flow:add(there, there.id)
			Prices.adjust(counts, there, 1)
			pay(back)
		end)
	end

	local function put(entry: any, tier: number): number
		local id = flow:add({
			typeId = entry.typeId,
			floor = entry.floor,
			x = entry.x,
			z = entry.z,
			rot = entry.rot,
			tier = tier,
			config = configOf(view, entry),
		})
		Prices.adjust(counts, entry, 1)
		table.insert(undos, function()
			flow:remove(id)
			Prices.adjust(counts, entry, -1)
		end)
		return id
	end

	local function takeBack(mark: number)
		for index = #undos, mark + 1, -1 do
			undos[index]()
			undos[index] = nil
		end
	end

	-- Lays belts through the place of a machine, if they fit. Never over anything that is there, though belts that already
	-- go the same way will do.
	local function standIn(job: Job, belts: { Types.LayoutBuilding }): boolean
		local free: { Types.LayoutBuilding } = {}
		for _, belt in belts do
			local there = Placement.at(copy, belt.floor, belt.x, belt.z)
			if there == nil then
				if not Placement.canPlace(copy, "belt", belt.floor, belt.x, belt.z, belt.rot) then
					return false
				end
				table.insert(free, belt)
			elseif there.typeId ~= "belt" or there.rot ~= belt.rot then
				return false
			end
		end
		if #free == 0 then
			return false
		end
		local ids = {}
		for _, belt in free do
			table.insert(ids, put(belt, beltTier))
		end
		standIns[job] = ids
		table.insert(undos, function()
			standIns[job] = nil
		end)
		return true
	end

	-- Takes the belts in a machine's place away again.
	local function lift(job: Job)
		local ids = standIns[job]
		for _, id in ids do
			clear(flow.plot.byId[id])
		end
		standIns[job] = nil
		table.insert(undos, function()
			standIns[job] = ids
		end)
	end

	-- Does a step on the copy. Returns whether it did, and its price. It doesn't if that is more than there is, unless
	-- `anyway`, or if it doesn't fit or has to wait for the step before it, for which there is no price.
	local function take(step: Step, anyway: boolean?): (boolean, number?)
		local job, tier, start = step.job, step.tier, #undos
		local entry = job.entry
		local was = result.price
		local spots = { Flow.spot(entry.floor, entry.x, entry.z) }
		touched[step] = spots
		if tier > 1 then
			if job.tier ~= tier - 1 then
				return false, nil
			end
			local price = Prices.upgrade(entry.typeId, entry.floor, tier)
			pay(price)
			flow:setTier(job.at, tier)
			table.insert(undos, function()
				flow:setTier(job.at, tier - 1)
				pay(-price)
			end)
		else
			local inTheWay: { any } = {}
			local isTaken = false
			eachCell(entry, function(number, key)
				local cells = copy.grid[number]
				local there = cells and cells[key]
				if there and there.id > 0 and not kept[there.id] then
					if not table.find(inTheWay, there) then
						table.insert(inTheWay, there)
					end
				elseif there then
					isTaken = true
				end
			end)
			if isTaken then
				return false, nil
			end
			for _, there in inTheWay do
				table.insert(spots, Flow.spot(there.floor, there.x, there.z))
			end
			if standIns[job] then
				lift(job)
			end
			for _, there in inTheWay do
				if flow.plot.byId[there.id] then
					clear(there)
				end
			end
			if not Placement.canPlace(copy, entry.typeId, entry.floor, entry.x, entry.z, entry.rot, entry.config) then
				takeBack(start)
				return false, nil
			end
			local typeId = entry.typeId
			local price = Prices.place(typeId, entry.floor, Prices.owned(counts, typeId, entry.floor))
			pay(price)
			local id = put(entry, if Upgrades.isLane(typeId) then Upgrades.placeTier(levels, typeId) else 1)
			kept[id] = true
			job.at = id
			table.insert(undos, function()
				kept[id] = nil
				pay(-price)
			end)
		end
		job.tier = tier
		done[step] = true
		table.insert(undos, function()
			done[step] = nil
			job.tier = tier - 1
		end)
		local price = result.price - was
		if result.price > budget and price > 0 and not anyway then
			takeBack(start)
			return false, price
		end
		return true, price
	end

	-- Whether a loss is all that counts, and not whether something runs. See the end.
	local lossOnly = false
	-- The machines of the floor below that aren't there, once their places matter too.
	local below: { Job } = {}
	local mark = flow:mark()

	local function isWorse(change: Flow.Change): boolean
		return change.now < change.was * (1 - SLACK) or (change.gotStuck and not lossOnly)
	end

	-- Takes back all that was done to the copy since it was last kept.
	local function undo()
		takeBack(0)
		flow:back(mark)
	end

	local function keep()
		mark = flow:mark()
		table.clear(undos)
	end

	-- Which of the steps just done make a line earn less, or stop something in it, and by which change. Belts run through
	-- the places of machines that aren't there, where they carry something on.
	local function weigh(some: { Step }): { [Step]: Flow.Change }
		local tried: { [Job]: number } = {}
		local function layNext(job: Job): boolean
			local entry = job.entry
			local ways = job.ways
				or StandIns.of(entry, function(x, z)
					if not Grid.inBounds(x, z) then
						return nil
					end
					local there = planned[entry.floor] and planned[entry.floor][Grid.cell(x, z)]
					return there or Placement.at(copy, entry.floor, x, z)
				end)
			job.ways = ways
			for way = (tried[job] or 0) + 1, #ways do
				tried[job] = way
				if standIn(job, ways[way]) then
					return true
				end
			end
			tried[job] = nil
			return false
		end
		for _, wanted in { jobs, below } do
			for _, job in wanted do
				local kind = Lookup.buildings[job.entry.typeId].kind
				if job.tier == 0 and standIns[job] == nil and (kind == "machine" or kind == "lift") then
					layNext(job)
				end
			end
		end
		flow:solve()
		while true do
			local isOther = false
			for job in table.clone(tried) do
				if flow:backsUp(standIns[job]) then
					lift(job)
					layNext(job)
					isOther = true
				end
			end
			if not isOther then
				break
			end
			flow:solve()
		end
		for job in table.clone(tried) do
			if not flow:carries(standIns[job]) then
				lift(job)
				tried[job] = nil
			end
		end
		local changes = flow:changes(mark)
		local isLifted = false
		for job in tried do
			for _, id in standIns[job] do
				local belt = flow.plot.byId[id]
				local change = changes[Flow.spot(belt.floor, belt.x, belt.z)]
				if change and isWorse(change) then
					lift(job)
					isLifted = true
					break
				end
			end
		end
		if isLifted then
			flow:solve()
			changes = flow:changes(mark)
		end

		local bad: { [Step]: Flow.Change } = {}
		for _, step in some do
			for _, spot in touched[step] do
				local change = changes[spot]
				if change and isWorse(change) then
					bad[step] = change
				end
			end
		end
		if next(bad) == nil then
			for _, change in changes do
				if isWorse(change) then
					-- Whatever did this, it wasn't alone.
					for _, step in some do
						bad[step] = change
					end
					break
				end
			end
		end
		return bad
	end

	-- Does the steps that are worth it, and holds the rest. Each group is judged by itself: whole first, and else in
	-- halves. Those that matter to different lines are tried at the same time.
	local function doWhatHelps(groups: { { Step } })
		local some: { Step } = {}
		for _, group in groups do
			for _, step in group do
				flow.pause()
				if take(step) then
					table.insert(some, step)
				end
			end
		end
		if #some == 0 then
			return
		end
		local bad = weigh(some)
		if next(bad) == nil then
			keep()
			return
		end
		undo()

		local good: { Step } = {}
		local parts: { { Step } } = {}
		for _, group in groups do
			local byChange: { [Flow.Change]: { Step } } = {}
			for _, step in group do
				local change = bad[step]
				if change == nil then
					table.insert(good, step)
				elseif byChange[change] then
					table.insert(byChange[change], step)
				else
					byChange[change] = { step }
					table.insert(parts, byChange[change])
				end
			end
		end
		if #good > 0 then
			doWhatHelps({ good })
		end
		local firsts: { { Step } }, seconds: { { Step } } = {}, {}
		for _, part in parts do
			if #part == 1 then
				held[part[1]] = true
			else
				local half = #part // 2
				table.insert(firsts, table.move(part, 1, half, 1, {}))
				table.insert(seconds, table.move(part, half + 1, #part, 1, {}))
			end
		end
		if #firsts > 0 then
			doWhatHelps(firsts)
			doWhatHelps(seconds)
		end
	end

	-- The steps still to do, in order, up to the first that can't be paid for, and that one.
	local function inReach(): ({ Step }, Step?)
		local reach: { Step } = {}
		local dear: Step? = nil
		for _, step in steps do
			if not done[step] and not held[step] then
				flow.pause()
				local isDone, price = take(step)
				if isDone then
					table.insert(reach, step)
				elseif price then
					dear = step
					break
				end
			end
		end
		takeBack(0)
		return reach, dear
	end

	-- Does all that is left, whatever it costs. Returns the price, and what it did.
	local function takeRest(): (number, { Step })
		local was = result.price
		local rest: { Step } = {}
		for _, step in steps do
			flow.pause()
			if not done[step] and take(step, true) then
				table.insert(rest, step)
			end
		end
		return result.price - was, rest
	end

	weigh({})
	keep()
	local start = flow.effort
	while true do
		local reach, dear = inReach()
		if #reach > 0 then
			doWhatHelps({ reach })
			local isFurther = false
			for _, step in reach do
				isFurther = isFurther or done[step] == true
			end
			if isFurther and flow.effort > start + MOST_EFFORT then
				-- That will do for now. Doing it again carries on.
				break
			elseif isFurther then
				-- What didn't help before may now.
				table.clear(held)
			end
		elseif dear then
			local _, price = take(dear, true)
			local bad = weigh({ dear })
			undo()
			if next(bad) == nil then
				result.next = price
				break
			end
			held[dear] = true
		elseif next(held) == nil then
			break
		else
			if #below == 0 and floor < view.floors and saved[floor + 1] and not lossOnly then
				-- What goes down from here may only get through once belts run on the floor below as well.
				for _, entry in plan(floor + 1) do
					local kind = Lookup.buildings[entry.typeId].kind
					if
						(kind == "machine" or kind == "lift") and not Placement.at(view, floor + 1, entry.x, entry.z)
					then
						table.insert(below, { entry = entry, at = 0, before = 0, tier = 0, wanted = 0, place = 0 })
					end
				end
				if #below > 0 then
					table.clear(held)
					continue
				end
			end
			-- Things that don't help one by one may do so together.
			local price, rest = takeRest()
			local isDear = result.price > budget
			local helps = next(weigh(rest)) == nil
			if helps and not isDear then
				keep()
				break
			end
			undo()
			if helps then
				result.next = price
				break
			end
			result.waitsFor = missesDrill(view, saved, floor)
			if result.waitsFor then
				break
			elseif not lossOnly then
				-- All that feeds this floor is there, so what is still held never ran. It only has to do no harm.
				lossOnly = true
				table.clear(held)
				continue
			end
			-- What is left makes the factory earn less. It may not once the floor below is back.
			local after = saved[floor + 1]
			if after and isMissing(view, after) and (floor == view.floors or not holdsDrill(held)) then
				result.waitsFor = floor + 1
				break
			end
			-- This is how the player had it.
			if isDear then
				result.next = price
			else
				takeRest()
				table.clear(undos)
			end
			break
		end
	end
	local spent = result.price
	result.left = takeRest()
	takeBack(0)
	result.price = spent

	-- From the plot to the copy.
	for _, id in before do
		if flow.plot.byId[id] == nil then
			table.insert(commands, { kind = "Remove", id = id })
		end
	end
	local function place(entry: Types.LayoutBuilding, tier: number)
		result.built += 1
		table.insert(commands, {
			kind = "Place",
			typeId = entry.typeId,
			floor = entry.floor,
			x = entry.x,
			z = entry.z,
			rot = entry.rot,
			tier = tier,
			config = entry.config,
			filter = entry.filter,
		})
	end
	for _, job in jobs do
		if job.tier > job.before then
			if job.before > 0 then
				result.built += 1
				table.insert(commands, { kind = "SetTier", id = job.at, tier = job.tier })
			else
				place(job.entry, flow.plot.byId[job.at].tier)
			end
		end
	end
	for _, some in { jobs, below } do
		for _, job in some do
			for _, id in standIns[job] or {} :: { number } do
				place(flow.plot.byId[id] :: any, beltTier)
			end
		end
	end
	return result
end

return Blueprints
