--!strict
-- Where the items on a floor end up, and how to get them to the Core.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Feeds = require(script.Parent.Parent.build.Feeds)
local Goods = require(script.Parent.Goods)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Orient = require(script.Parent.Parent.build.Orient)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Spot = require(script.Parent.Parent.build.Spot)
local Steps = require(script.Parent.Steps)
local Trace = require(script.Parent.Trace)

export type Cell = { x: number, z: number }

-- A place for a Forge, by its north-west corner, and whether it goes on a belt, or where one ends, instead of right in
-- front of a drill.
export type ForgeSpot = { x: number, z: number, onBelt: boolean }

export type Survey = {
	drills: { Preview.Building },
	forges: { Preview.Building },
	ore: Steps.Line,
	bars: Steps.Line,
	-- The drills with ore that goes nowhere, not even into a forge.
	loose: { Preview.Building },
	-- How many drills have ore that gets to the Core as it is, as bars, and both. Pauses don't count against the last two.
	raw: number,
	forged: number,
	both: number,
	-- The forges that get ore, and the first one that gets none though its bars would get to the Core.
	fed: { [Preview.Building]: boolean },
	hungry: Preview.Building?,
	-- Where the loose drills' ore stops at an empty cell, and where a forge's bars do.
	drillGaps: { Goods.Gap },
	forgeGaps: { Goods.Gap },
	-- What to set going again, with a line paused, and where something waits that can't be used.
	paused: Preview.Building?,
	clash: Goods.Clash?,
	clashes: number,
}

-- Where to point for a step: the way for a belt, a building, or the place a line stops.
export type Mark = { path: { Cell }?, building: Preview.Building?, stop: Trace.Break? }

local FORGE = "forge"
local CRACKER = "cracker"
local SOUTH = 2
-- The most buildings that are tried the other ways round.
local MOST_TURNED = 4

local Flow = {}

-- What a forge on a floor makes: bars from what is dug there.
local function madeAt(preview: Preview.Preview, floor: number, forge: Preview.Building): { Goods.Flow }
	local dug: { string } = {}
	local def = preview.placement.catalog.content.floors[floor]
	for _, node in (if def then def.nodes else {}) :: { any } do
		if not table.find(dug, node.item) then
			table.insert(dug, node.item)
		end
	end
	return Goods.madeBy(forge, dug)
end

-- How a floor's drills and forges are joined up.
function Flow.survey(preview: Preview.Preview, floor: number): Survey
	local survey: Survey = {
		drills = {},
		forges = {},
		ore = "none",
		bars = "none",
		loose = {},
		raw = 0,
		forged = 0,
		both = 0,
		fed = {},
		hungry = nil,
		drillGaps = {},
		forgeGaps = {},
		paused = nil,
		clash = nil,
		clashes = 0,
	}
	local isAnyPaused = false
	preview:each(function(building)
		isAnyPaused = isAnyPaused or building.paused == true
		if building.floor == floor then
			if Kinds.of[building.typeId] == "drill" then
				table.insert(survey.drills, building)
			elseif building.typeId == FORGE then
				table.insert(survey.forges, building)
			end
		end
	end)
	-- As buildings come in no particular order.
	local function older(a: Preview.Building, b: Preview.Building): boolean
		return a.id < b.id
	end
	table.sort(survey.drills, older)
	table.sort(survey.forges, older)

	-- What waits at a machine that can't use it holds up everything behind it, from every drill.
	local stuck: { [Preview.Building]: boolean } = {}
	local runs: { Goods.Run } = {}
	for index, drill in survey.drills do
		local run = Goods.follow(preview, Goods.outOf(preview, drill))
		runs[index] = run
		for _, clash in run.clashes do
			stuck[clash.at] = true
			survey.clashes += 1
			survey.clash = survey.clash or clash
		end
	end

	-- Whether any line would run as bars, or at all, but for what is paused on it.
	local barsWait: Preview.Building?, oreWait: Preview.Building? = nil, nil
	local barsPauses, orePauses = math.huge, math.huge
	local fedGaps: { Goods.Gap } = {}
	for index, drill in survey.drills do
		local out = Goods.outOf(preview, drill)
		local run = if next(stuck) then Goods.follow(preview, out, { stuck = stuck }) else runs[index]
		local isFed = false
		for _, forge in survey.forges do
			if run.reached[forge] then
				survey.fed[forge], isFed = true, true
			end
		end
		if run.bars then
			survey.forged += 1
		end
		if run.bars and run.raw then
			survey.both += 1
		end
		if run.sold == nil and #runs[index].clashes == 0 then
			if not isFed then
				table.insert(survey.loose, drill)
			end
			for _, gap in run.gaps do
				if gap.floor ~= floor then
					continue
				elseif gap.maker == FORGE then
					table.insert(fedGaps, gap)
				elseif not isFed then
					table.insert(survey.drillGaps, gap)
				end
			end
		end
		if run.sold == nil then
			continue
		end
		local now = if isAnyPaused then Goods.follow(preview, out, { stuck = stuck, live = true }) else run
		if now.sold then
			survey.ore = "whole"
		end
		if now.bars then
			survey.bars = "whole"
		end
		if now.raw then
			survey.raw += 1
		end
		local barsPaused = if run.bars then Goods.pausedOn(run.bars) else {}
		if #barsPaused > 0 and #barsPaused < barsPauses then
			barsWait, barsPauses = barsPaused[#barsPaused], #barsPaused
		end
		local orePaused = Goods.pausedOn(run.sold)
		if #orePaused > 0 and #orePaused < orePauses then
			oreWait, orePauses = orePaused[#orePaused], #orePaused
		end
	end
	survey.paused = barsWait or oreWait

	local idleGaps: { Goods.Gap } = {}
	for _, forge in survey.forges do
		if not survey.fed[forge] then
			local run = Goods.follow(preview, madeAt(preview, floor, forge), { stuck = stuck })
			if run.sold then
				survey.hungry = survey.hungry or forge
			else
				for _, gap in run.gaps do
					if gap.floor == floor then
						table.insert(idleGaps, gap)
					end
				end
			end
		end
	end
	-- First one that has ore to work on.
	survey.forgeGaps = if #fedGaps > 0 then fedGaps else idleGaps

	local isStuck = survey.clash ~= nil
	if #survey.drills > 0 and survey.ore ~= "whole" then
		survey.ore = if oreWait then "paused" elseif isStuck then "clash" else "broken"
	end
	if #survey.forges > 0 and survey.bars ~= "whole" then
		survey.bars = if barsWait then "paused" elseif isStuck then "clash" else "broken"
	end
	return survey
end

-- The shortest way for a belt from one of some empty cells to somewhere, where there's room for one, with as few bends as
-- it can. `isEnd` is asked about each building beside the way, and the way in to it. The last cell is the one it ends at.
-- `closed` is the cells it can't go over.
-- `rest` is as for Flow.forgeSpot.
local function wayTo(
	preview: Preview.Preview,
	floor: number,
	starts: { Goods.Gap },
	isEnd: (there: Preview.Building, dir: number) -> boolean,
	closed: { [number]: boolean }?,
	rest: (() -> ())?
): { Cell }?
	local function isFree(x: number, z: number): boolean
		if not Grid.inBounds(x, z) or (closed and closed[Grid.cell(x, z)]) then
			return false
		end
		return (Spot.check(preview, "belt", floor, x, z, SOUTH))
	end
	-- The cell that each one was got to from, and the way it was going.
	local from: { [number]: number } = {}
	local dirs: { [number]: number } = {}
	local queue: { number } = {}
	for _, start in starts do
		local cell = Grid.cell(start.x, start.z)
		if from[cell] == nil and isFree(start.x, start.z) then
			from[cell] = 0
			dirs[cell] = start.dir
			table.insert(queue, cell)
		end
	end
	local nextUp = 1
	while nextUp <= #queue do
		local cell = queue[nextUp]
		nextUp += 1
		if rest then
			rest()
		end
		local x, z = Grid.at(cell)
		for turn = 0, 3 do
			-- Straight on first.
			local dir = (dirs[cell] + turn) % 4
			local toX, toZ = Ports.beside(x, z, dir)
			if not Grid.inBounds(toX, toZ) then
				continue
			end
			local there = preview:at(floor, toX, toZ)
			if there then
				if Ports.accepts(preview.layout, floor, toX, toZ, dir) and isEnd(there, dir) then
					local path: { Cell } = { { x = toX, z = toZ } }
					local at = cell
					while at ~= 0 do
						local backX, backZ = Grid.at(at)
						table.insert(path, 1, { x = backX, z = backZ })
						at = from[at]
					end
					return path
				end
				continue
			end
			local to = Grid.cell(toX, toZ)
			if from[to] == nil and isFree(toX, toZ) then
				from[to] = cell
				dirs[to] = dir
				table.insert(queue, to)
			end
		end
	end
	return nil
end

-- The shortest way for a belt from one of some empty cells to where some items get sold: the Core, or whatever already
-- leads there and takes them from that side. `into` is a building that they have to go through. `busy` is what they are
-- to keep off all the way there.
local function wayFrom(
	preview: Preview.Preview,
	floor: number,
	starts: { Goods.Gap },
	items: { string },
	into: Preview.Building?,
	busy: { [Preview.Building]: boolean }?,
	rest: (() -> ())?
): { Cell }?
	-- On the way into a forge, a belt in front of one, or where the belts from one end, would bring its bars back in.
	local closed: { [number]: boolean } = {}
	if into then
		preview:each(function(building)
			if building.floor == floor and building.typeId == FORGE then
				for _, start in Trace.ahead(preview, building) do
					if Grid.inBounds(start.x, start.z) then
						closed[Grid.cell(start.x, start.z)] = true
					end
				end
				for _, gap in Goods.follow(preview, madeAt(preview, floor, building)).gaps do
					if gap.floor == floor then
						closed[Grid.cell(gap.x, gap.z)] = true
					end
				end
			end
		end)
	end
	local known: { [Preview.Building]: { [number]: boolean } } = {}
	local function leads(there: Preview.Building, dir: number): boolean
		for _, item in items do
			local run = Goods.into(preview, there, item, dir)
			if run.sold == nil or #run.clashes > 0 or (into and not run.reached[into]) then
				return false
			end
			for building in run.reached do
				if busy and busy[building] and Kinds.of[building.typeId] ~= "seller" then
					return false
				end
			end
		end
		return #items > 0
	end
	local function isEnd(there: Preview.Building, dir: number): boolean
		local ways = known[there] or {}
		known[there] = ways
		local found = ways[dir]
		if found == nil then
			found = leads(there, dir)
			ways[dir] = found
		end
		return found
	end
	return wayTo(preview, floor, starts, isEnd, closed, rest)
end

-- Where a line stops, for when there is no way to show for a belt: it ends at a rock or the edge of the floor, or runs
-- into something that doesn't take it. The oldest building's that has one.
local function stopOf(preview: Preview.Preview, from: { Preview.Building }): Trace.Break?
	for _, building in from do
		local line = Trace.follow(preview, building)
		if not line.sold and line.broken then
			return line.broken
		end
	end
	return nil
end

-- What some drills dig.
local function dugBy(preview: Preview.Preview, drills: { Preview.Building }): { string }
	local items: { string } = {}
	for _, drill in drills do
		for _, item in Feeds.digs(preview, drill) do
			if not table.find(items, item) then
				table.insert(items, item)
			end
		end
	end
	return items
end

-- What some forges make.
local function madeBy(preview: Preview.Preview, floor: number, forges: { Preview.Building }): { string }
	local items: { string } = {}
	local flows: { Goods.Flow } = if forges[1] then madeAt(preview, floor, forges[1]) else {}
	for _, flow in flows do
		table.insert(items, flow.item)
	end
	return items
end

-- Where the empty cells are that a drill sends ore into.
local function openOf(preview: Preview.Preview, drills: { Preview.Building }): { Goods.Gap }
	local starts: { Goods.Gap } = {}
	for _, drill in drills do
		for _, start in Trace.ahead(preview, drill) do
			if Grid.inBounds(start.x, start.z) and preview:at(start.floor, start.x, start.z) == nil then
				table.insert(starts, { floor = start.floor, x = start.x, z = start.z, dir = start.dir, maker = nil })
			end
		end
	end
	return starts
end

-- Everything that some drills' items get to.
local function reachedFrom(preview: Preview.Preview, drills: { Preview.Building }): { [Preview.Building]: boolean }
	local reached: { [Preview.Building]: boolean } = {}
	for _, drill in drills do
		for building in Goods.follow(preview, Goods.outOf(preview, drill)).reached do
			reached[building] = true
		end
	end
	return reached
end

-- A copy of `preview` to try things on.
local function copy(preview: Preview.Preview): Preview.Preview
	return Preview.new(preview.world, preview.plotIndex)
end

-- Whether turning a building one way or another gets a line on from a drill or a forge: it needs no more belts then, or
-- there is a way for them.
local function helpsTurned(
	preview: Preview.Preview,
	floor: number,
	survey: Survey,
	building: Preview.Building,
	isForge: boolean
): boolean
	local typeId, x, z = building.typeId, building.x, building.z
	for turn = 1, 3 do
		local rot = (building.rot + turn) % 4
		if not Spot.check(preview, typeId, floor, x, z, rot, building.config, building.id) then
			continue
		end
		local trial = copy(preview)
		trial:run({ kind = "Move", id = building.id, floor = floor, x = x, z = z, rot = rot } :: any)
		local after = Flow.survey(trial, floor)
		if after.clashes > survey.clashes then
			continue
		elseif if isForge then after.bars ~= "broken" else #after.loose < #survey.loose then
			return true
		end
		local mark = Flow.mark(trial, floor, after, if isForge then "forgePath" else "beltPath")
		if mark and mark.path then
			return true
		end
	end
	return false
end

-- What to turn round, when there is no way for a belt from a loose drill ("drillTurn") or from a forge ("forgeTurn"): the
-- last belt before a rock or the edge of the floor, what faces the wrong way there, or the drill or the forge itself.
local function turnOf(preview: Preview.Preview, floor: number, survey: Survey, target: Steps.Target): Preview.Building?
	local isForge = target == "forgeTurn"
	if if isForge then survey.bars ~= "broken" else #survey.loose == 0 then
		return nil
	end
	local mark = Flow.mark(preview, floor, survey, if isForge then "forgePath" else "beltPath")
	if mark and mark.path then
		return nil
	end
	local tries: { Preview.Building } = {}
	local function add(building: Preview.Building?)
		if building and building.id >= 0 and building.floor == floor and not table.find(tries, building) then
			table.insert(tries, building)
		end
	end
	local stop = if mark then mark.stop else nil
	if stop then
		local there = preview:at(floor, stop.x, stop.z)
		if there and (not Trace.isSolid(preview, there) or (not isForge and there.typeId == FORGE)) then
			add(there)
		end
		add(stop.from)
		add(there)
	end
	local rest: { Preview.Building } = if isForge then survey.forges else survey.loose
	for _, building in rest do
		-- One that is as good as at the Core only needs ore.
		add(if building ~= survey.hungry then building else nil)
	end
	for index, building in tries do
		if index > MOST_TURNED then
			break
		elseif helpsTurned(preview, floor, survey, building, isForge) then
			return building
		end
	end
	return nil
end

-- What to mark for a step's target on a floor, as the floor's survey has it. Nil for a target that isn't about how its
-- drills and forges are joined up, and when there is nothing to mark.
function Flow.mark(preview: Preview.Preview, floor: number, survey: Survey, target: Steps.Target): Mark?
	local path: { Cell }? = nil
	local from: { Preview.Building } = {}
	if target == "paused" then
		return if survey.paused then { building = survey.paused } else nil
	elseif target == "clash" then
		return if survey.clash then { building = survey.clash.wrong } else nil
	elseif target == "drillTurn" or target == "forgeTurn" then
		local wrong = turnOf(preview, floor, survey, target)
		return if wrong then { building = wrong } else nil
	elseif target == "beltPath" or target == "ownPath" then
		from = survey.loose
		local items = dugBy(preview, from)
		if target == "ownPath" then
			-- With room for a forge of its own: not onto a line that has something on it.
			local others: { Preview.Building } = {}
			for _, drill in survey.drills do
				if not table.find(from, drill) then
					table.insert(others, drill)
				end
			end
			path = wayFrom(preview, floor, survey.drillGaps, items, nil, reachedFrom(preview, others))
		end
		path = path or wayFrom(preview, floor, survey.drillGaps, items)
	elseif target == "forgePath" then
		from = survey.forges
		path = wayFrom(preview, floor, survey.forgeGaps, madeBy(preview, floor, from))
	elseif target == "hungryForge" then
		local hungry = survey.hungry
		if hungry == nil then
			return nil
		end
		-- From a drill whose ore goes nowhere, or else out of another side of one.
		local starts: { Goods.Gap } = if #survey.drillGaps > 0 then survey.drillGaps else openOf(preview, survey.drills)
		path = wayFrom(preview, floor, starts, dugBy(preview, survey.drills), hungry)
		if path == nil then
			return { building = hungry }
		end
	end
	if path then
		return { path = path }
	end
	local stop = stopOf(preview, from)
	return if stop then { stop = stop } else nil
end

-- Those parts of Steps.State that a survey has.
export type Facts = {
	drills: number,
	forges: number,
	ore: Steps.Line,
	bars: Steps.Line,
	raw: boolean,
	fed: boolean,
	joined: boolean,
	feedable: boolean,
	loose: number,
	-- Whether there is something to do about a loose drill: a way for a belt, or to turn it.
	joinable: boolean,
	paused: string?,
	clash: string?,
	drillTurn: string?,
	forgeTurn: string?,
}

function Flow.facts(preview: Preview.Preview, floor: number, survey: Survey): Facts
	-- The same buildings that Flow.mark points at, so that the words and the arrow are about one machine.
	local function markedPart(target: Steps.Target): string?
		local mark = Flow.mark(preview, floor, survey, target)
		return if mark and mark.building then mark.building.typeId else nil
	end
	local isFed = next(survey.fed) ~= nil
	local feeding = if survey.hungry and not isFed then Flow.mark(preview, floor, survey, "hungryForge") else nil
	local drillTurn = markedPart("drillTurn")
	local looseWay = if #survey.loose > 0 then Flow.mark(preview, floor, survey, "beltPath") else nil
	return {
		drills = #survey.drills,
		forges = #survey.forges,
		ore = survey.ore,
		bars = survey.bars,
		raw = survey.raw > 0,
		fed = isFed,
		joined = survey.hungry ~= nil,
		feedable = feeding ~= nil and feeding.path ~= nil,
		loose = #survey.loose,
		joinable = drillTurn ~= nil or (looseWay ~= nil and looseWay.path ~= nil),
		paused = markedPart("paused"),
		clash = markedPart("clash"),
		drillTurn = drillTurn,
		forgeTurn = markedPart("forgeTurn"),
	}
end

-- What sort of place for a Forge a step towards a goal can use: any that does some good, or only one that has its bars
-- get to the Core at once, where there is a Forge already. Nil when it wants none, as finding one takes long.
function Flow.forgeWanted(facts: Facts, goal: Steps.Goal): ("any" | "whole")?
	if facts.drills == 0 then
		return nil
	elseif goal.kind == "have" and goal.id == FORGE then
		return if facts.forges > 0 then "whole" else "any"
	elseif facts.bars == "none" then
		return "any"
	end
	return if facts.bars == "broken" and facts.joined and not facts.fed and not facts.feedable then "whole" else nil
end

-- The shortest way for a belt from some machines to where what they make from `items` gets sold: one that keeps off
-- belts with something on them, which may have no room for more, or, when there is none, onto one of those.
function Flow.pathFrom(
	preview: Preview.Preview,
	floor: number,
	machines: { Preview.Building },
	items: { string }
): { Cell }?
	local gaps: { Goods.Gap } = {}
	local made: { string } = {}
	for _, machine in machines do
		local flows = Goods.madeBy(machine, items)
		for _, flow in flows do
			if not table.find(made, flow.item) then
				table.insert(made, flow.item)
			end
		end
		for _, gap in Goods.follow(preview, flows).gaps do
			if gap.floor == floor then
				table.insert(gaps, gap)
			end
		end
	end
	local drills: { Preview.Building } = {}
	preview:each(function(building)
		if Kinds.of[building.typeId] == "drill" then
			table.insert(drills, building)
		end
	end)
	return wayFrom(preview, floor, gaps, made, nil, reachedFrom(preview, drills)) or wayFrom(preview, floor, gaps, made)
end

-- How many of the cells a drill puts ore out into a building stands on, and whether that is all of them.
local function covers(preview: Preview.Preview, drill: Preview.Building, building: Preview.Building): (number, boolean)
	local starts = Trace.ahead(preview, drill)
	local covered = 0
	for _, start in starts do
		if preview:at(start.floor, start.x, start.z) == building then
			covered += 1
		end
	end
	return covered, covered == #starts
end

-- More belts to lay than there are cells for: there is no way for one.
local NO_WAY = 600
-- How many drills one forge has time for, both at Level 1.
local FORGE_DRILLS = 2

-- How good a place for a forge is, on a trial with it put there. Nil for one that won't do.
--   - Best is one that has all of the ore of the most drills get to the Core as bars at once, up to as many drills as a
--     forge has time for.
--   - Then any that gets ore: right across the front of its drill if it can, then with the fewest belts still to lay.
--   - Last, one on a belt that ore doesn't get to yet.
local function scoreOf(
	before: Survey,
	trial: Preview.Preview,
	floor: number,
	forge: Preview.Building,
	wholeOnly: boolean,
	rest: (() -> ())?
): number?
	local after = Flow.survey(trial, floor)
	if after.clashes > before.clashes then
		return nil
	end
	local isWhole = after.forged > before.forged
	if wholeOnly and not isWhole then
		return nil
	elseif not after.fed[forge] then
		return if before.bars == "none" and after.bars == "broken" then 1_000 else nil
	end
	local more = (after.forged - after.both) - (before.forged - before.both)
	local score = 2_000 + 2_000 * math.clamp(more, 0, FORGE_DRILLS)
	for _, drill in after.drills do
		if select(2, covers(trial, drill, forge)) then
			score += NO_WAY + 1
			break
		end
	end
	if not isWhole then
		local made = madeAt(trial, floor, forge)
		local gaps = Goods.follow(trial, made).gaps
		local path = wayFrom(trial, floor, gaps, madeBy(trial, floor, { forge }), nil, nil, rest)
		score -= if path then #path - 1 else NO_WAY
	end
	return score
end

-- The best place for a forge: on a belt that carries ore, so that the ore comes in and the bars go on to the Core, or
-- in front of a drill, or where a drill's belts end, as where there was a forge before. One that already goes through a forge doesn't need another, and one that carries something a
-- Forge can't use is left alone, as that would jam it. With `wholeOnly`, only one that has bars get to the Core at once.
-- Every place is tried out, which takes long on a full floor: `rest`, if given, is called wherever it may stop for a
-- while, and may yield (see Slices).
function Flow.forgeSpot(preview: Preview.Preview, floor: number, rest: (() -> ())?, wholeOnly: boolean?): ForgeSpot?
	local width, depth = Kinds.size(FORGE, SOUTH)
	local tried: { [number]: boolean } = {}
	local before = Flow.survey(preview, floor)
	if wholeOnly and before.forged == #before.drills then
		-- Every line has one.
		return nil
	end
	local best: ForgeSpot?, bestScore = nil, 0
	-- Listed first, because more may be built during a rest.
	local cells: { Cell } = {}
	for _, drill in before.drills do
		for _, start in Trace.ahead(preview, drill) do
			table.insert(cells, { x = start.x, z = start.z })
		end
	end
	for _, gap in before.drillGaps do
		table.insert(cells, { x = gap.x, z = gap.z })
	end
	preview:each(function(building)
		if building.floor == floor and Kinds.of[building.typeId] == "belt" and building.id >= 0 then
			table.insert(cells, { x = building.x, z = building.z })
		end
	end)
	for _, cell in cells do
		for x = cell.x - width + 1, cell.x do
			for z = cell.z - depth + 1, cell.z do
				if not Grid.inBounds(x, z) or tried[Grid.cell(x, z)] then
					continue
				end
				tried[Grid.cell(x, z)] = true
				if rest then
					rest()
				end
				local rot = Orient.best(preview, FORGE, floor, x, z, SOUTH)
				local ok, _, replaced = Spot.check(preview, FORGE, floor, x, z, rot)
				if not ok then
					continue
				end
				local trial = copy(preview)
				for _, belt in replaced do
					trial:run({ kind = "Remove", id = belt.id })
				end
				trial:run({ kind = "Place", typeId = FORGE, floor = floor, x = x, z = z, rot = rot, tier = 1 } :: any)
				local forge = trial:at(floor, x, z) :: Preview.Building
				local score = scoreOf(before, trial, floor, forge, wholeOnly == true, rest)
				if score then
					-- The position breaks ties, as buildings come in no particular order.
					score -= (x + z * Grid.SIZE) * 1e-3
					if score > bestScore then
						local isInFront = false
						for _, drill in before.drills do
							isInFront = isInFront or (covers(trial, drill, forge)) > 0
						end
						best, bestScore = { x = x, z = z, onBelt = #replaced > 0 or not isInFront }, score
					end
				end
			end
		end
	end
	return best
end

-- The best place for a Geode Cracker: on the line from a Drill on a Geode rock, so that the Geodes go through it, and
-- best of all where they then go on to be sold. On one of the line's belts, or in front of the Drill, but never where
-- anything else would come in too. `drills` are the ids of the Drills on Geode rocks. Returns the cell of its north-west
-- corner.
function Flow.crackerSpot(preview: Preview.Preview, floor: number, drills: { number }): Cell?
	local width, depth = Kinds.size(CRACKER, SOUTH)
	local cells: { Cell } = {}
	local added: { [number]: boolean } = {}
	local function add(x: number, z: number)
		if Grid.inBounds(x, z) and not added[Grid.cell(x, z)] then
			added[Grid.cell(x, z)] = true
			table.insert(cells, { x = x, z = z })
		end
	end
	for _, id in drills do
		local drill = preview:building(id)
		if drill == nil then
			continue
		end
		for _, start in Trace.ahead(preview, drill) do
			add(start.x, start.z)
		end
		for building in Trace.follow(preview, drill).reached do
			if building.floor == floor and Kinds.of[building.typeId] == "belt" and building.id >= 0 then
				add(building.x, building.z)
			end
		end
	end
	local tried: { [number]: boolean } = {}
	local clashes = Feeds.clashes(preview, floor)
	local best: Cell?, bestScore = nil, 0
	for _, cell in cells do
		for x = cell.x - width + 1, cell.x do
			for z = cell.z - depth + 1, cell.z do
				if not Grid.inBounds(x, z) or tried[Grid.cell(x, z)] then
					continue
				end
				tried[Grid.cell(x, z)] = true
				local rot = Orient.best(preview, CRACKER, floor, x, z, SOUTH)
				local ok, _, replaced = Spot.check(preview, CRACKER, floor, x, z, rot)
				if not ok then
					continue
				end
				local trial = copy(preview)
				for _, belt in replaced do
					trial:run({ kind = "Remove", id = belt.id })
				end
				trial:run({ kind = "Place", typeId = CRACKER, floor = floor, x = x, z = z, rot = rot, tier = 1 } :: any)
				local cracker = trial:at(floor, x, z)
				local score = 0
				for _, id in drills do
					local drill = trial:building(id)
					local line = if drill and cracker then Trace.follow(trial, drill) else nil
					if line and line.reached[cracker :: Preview.Building] then
						score = math.max(score, if line.sold then 2 else 1)
					end
				end
				-- Nearer the Drill is better, and the position breaks ties.
				score -= (math.abs(x - cell.x) + math.abs(z - cell.z)) * 1e-3 + (x + z * Grid.SIZE) * 1e-7
				if score > bestScore and Feeds.clashes(trial, floor) <= clashes then
					best, bestScore = { x = x, z = z }, score
				end
			end
		end
	end
	return best
end

-- The free nodes for drills, with the ones to use first at the front.
function Flow.freeNodes(preview: Preview.Preview, floor: number): { Cell }
	local free: { Cell } = {}
	for _, node in Spot.nodes(preview, floor) do
		if node.free then
			table.insert(free, { x = node.x, z = node.z })
		end
	end
	return free
end

return Flow
