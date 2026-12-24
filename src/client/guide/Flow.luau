--!strict
-- Where the items on a floor end up, and how to get them to the Core.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Feeds = require(script.Parent.Parent.build.Feeds)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Orient = require(script.Parent.Parent.build.Orient)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Spot = require(script.Parent.Parent.build.Spot)
local Steps = require(script.Parent.Steps)
local Trace = require(script.Parent.Trace)

export type Cell = { x: number, z: number }

-- Somewhere to start a belt: a cell, and the way to set off.
type Start = { x: number, z: number, dir: number }

export type Survey = {
	drills: { Preview.Building },
	forges: { Preview.Building },
	ore: Steps.Line,
	bars: Steps.Line,
	-- How many drills have ore that goes nowhere, that gets to the Core as it is, and that gets there as bars.
	loose: number,
	raw: number,
	forged: number,
	-- Where something comes out and goes nowhere, and the buildings that it comes out of.
	gaps: { Start },
	from: { Preview.Building },
	-- Whether any forge gets ore, and the first one that gets none though its bars would get to the Core.
	fed: boolean,
	hungry: Preview.Building?,
}

local FORGE = "forge"
local CRACKER = "cracker"
local SOUTH = 2

local Flow = {}

-- The cells that a building sends items into, with the way they go.
local function ahead(preview: Preview.Preview, building: Preview.Building): { Start }
	local starts: { Start } = {}
	local def = preview.placement.catalog.byId[building.typeId]
	local function add(x: number, z: number, dir: number)
		local toX, toZ = Ports.beside(x, z, dir)
		if Grid.inBounds(toX, toZ) then
			table.insert(starts, { x = toX, z = toZ, dir = dir })
		end
	end
	if def and Placement.hasFront(def) then
		for _, cell in Placement.outputs(def, building.x, building.z, building.rot) do
			add(cell.x, cell.z, building.rot)
		end
	else
		for dir = 0, 3 do
			if Layout.sends(preview.layout, building, building.floor, dir) then
				add(building.x, building.z, dir)
			end
		end
	end
	return starts
end

-- Follows what comes out of a building. Returns everything it gets to, and the empty cells it's left facing.
local function follow(preview: Preview.Preview, from: Preview.Building): ({ [Preview.Building]: boolean }, { Start })
	local seen: { [Preview.Building]: boolean } = {}
	local gaps: { Start } = {}
	local queue = { from }
	while #queue > 0 do
		local building = table.remove(queue) :: Preview.Building
		for _, start in ahead(preview, building) do
			local there = preview:at(building.floor, start.x, start.z)
			if there == nil then
				table.insert(gaps, start)
			elseif not seen[there] and Ports.accepts(preview.layout, building.floor, start.x, start.z, start.dir) then
				seen[there] = true
				table.insert(queue, there)
			end
		end
	end
	return seen, gaps
end

local function hasCore(seen: { [Preview.Building]: boolean }): boolean
	for building in seen do
		if Kinds.of[building.typeId] == "seller" then
			return true
		end
	end
	return false
end

-- How a floor's drills and forges are joined up.
function Flow.survey(preview: Preview.Preview, floor: number): Survey
	local survey: Survey = {
		drills = {},
		forges = {},
		ore = "none",
		bars = "none",
		loose = 0,
		raw = 0,
		forged = 0,
		gaps = {},
		from = {},
		fed = false,
		hungry = nil,
	}
	preview:each(function(building)
		if building.floor == floor then
			if Kinds.of[building.typeId] == "drill" then
				table.insert(survey.drills, building)
			elseif building.typeId == FORGE then
				table.insert(survey.forges, building)
			end
		end
	end)
	local fed: { [Preview.Building]: boolean } = {}
	local drillGaps: { Start }, looseGaps: { Start } = {}, {}
	for _, drill in survey.drills do
		local seen, gaps = follow(preview, drill)
		if survey.ore ~= "whole" then
			survey.ore = if hasCore(seen) then "whole" else "broken"
		end
		local isForged = false
		for _, forge in survey.forges do
			if seen[forge] then
				fed[forge], isForged = true, true
			end
		end
		if not hasCore(seen) then
			survey.loose += 1
			table.move(gaps, 1, #gaps, #looseGaps + 1, looseGaps)
		elseif isForged then
			survey.forged += 1
		else
			survey.raw += 1
		end
		table.move(gaps, 1, #gaps, #drillGaps + 1, drillGaps)
	end
	survey.fed = next(fed) ~= nil
	local fedGaps: { Start }, idleGaps: { Start } = {}, {}
	for _, forge in survey.forges do
		local seen, gaps = follow(preview, forge)
		if survey.bars ~= "whole" then
			survey.bars = if fed[forge] and hasCore(seen) then "whole" else "broken"
		end
		local hungry = survey.hungry
		if not fed[forge] and hasCore(seen) and (hungry == nil or forge.id < hungry.id) then
			survey.hungry = forge
		end
		local into = if fed[forge] then fedGaps else idleGaps
		table.move(gaps, 1, #gaps, #into + 1, into)
	end
	-- What comes after a drill is further on, so it's a forge's that matter most, and first one that has ore to work on.
	survey.gaps = if #fedGaps > 0 then fedGaps elseif #idleGaps > 0 then idleGaps else drillGaps
	survey.from = if #survey.forges > 0 then survey.forges else survey.drills
	if survey.bars == "whole" and survey.loose > 0 then
		-- The Forges are joined up, so what is left is the drills that aren't.
		survey.gaps, survey.from = looseGaps, survey.drills
	end
	return survey
end

-- The shortest way for a belt from a start to the Core, where there's room for one, with as few bends as it can.
local function wayToCore(preview: Preview.Preview, floor: number, start: Start): { Cell }?
	local core = Content.core
	local function isCore(x: number, z: number): boolean
		return x >= core.x and x < core.x + core.width and z >= core.z and z < core.z + core.depth
	end
	local function isFree(x: number, z: number): boolean
		return Grid.inBounds(x, z) and (Spot.check(preview, "belt", floor, x, z, SOUTH))
	end
	if not isFree(start.x, start.z) then
		return nil
	end
	-- The cell that each one was got to from, and the way it was going.
	local from: { [number]: number } = { [Grid.cell(start.x, start.z)] = 0 }
	local dirs: { [number]: number } = { [Grid.cell(start.x, start.z)] = start.dir }
	local queue = { Grid.cell(start.x, start.z) }
	local nextUp = 1
	while nextUp <= #queue do
		local cell = queue[nextUp]
		nextUp += 1
		local x, z = Grid.at(cell)
		for turn = 0, 3 do
			-- Straight on first.
			local dir = (dirs[cell] + turn) % 4
			local toX, toZ = Ports.beside(x, z, dir)
			if isCore(toX, toZ) then
				local path: { Cell } = { { x = toX, z = toZ } }
				local at = cell
				while at ~= 0 do
					local backX, backZ = Grid.at(at)
					table.insert(path, 1, { x = backX, z = backZ })
					at = from[at]
				end
				return path
			end
			local to = Grid.cell(toX, toZ)
			if Grid.inBounds(toX, toZ) and from[to] == nil and isFree(toX, toZ) then
				from[to] = cell
				dirs[to] = dir
				table.insert(queue, to)
			end
		end
	end
	return nil
end

-- Where to lay the belt that's missing: from what comes out and goes nowhere, to the Core.
function Flow.path(preview: Preview.Preview, floor: number, survey: Survey): { Cell }?
	return Flow.pathFrom(preview, floor, survey.gaps)
end

-- Where a line stops, for when there is no way to show for a belt: it ends at a rock or the edge of the floor, or runs
-- into something that doesn't take it. The oldest building's that has one.
function Flow.stop(preview: Preview.Preview, survey: Survey): Trace.Break?
	local list = table.clone(survey.from)
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	for _, building in list do
		local line = Trace.follow(preview, building)
		if not line.sold and line.broken then
			return line.broken
		end
	end
	return nil
end

-- The empty cells that what comes out of a building, and what it goes on to, is left facing.
function Flow.gapsOf(preview: Preview.Preview, building: Preview.Building): { Start }
	local _, gaps = follow(preview, building)
	return gaps
end

-- The shortest way for a belt from one of some cells to the Core.
function Flow.pathFrom(preview: Preview.Preview, floor: number, gaps: { Start }): { Cell }?
	local best: { Cell }? = nil
	for _, start in gaps do
		local path = wayToCore(preview, floor, start)
		if path and (best == nil or #path < #best) then
			best = path
		end
	end
	return best
end

-- A copy of `preview` to try things on.
local function copy(preview: Preview.Preview): Preview.Preview
	return Preview.new(preview.world, preview.plotIndex)
end

-- The best place for a forge: on a belt that carries ore, so that the ore comes in and the bars go on to the Core. One
-- that already goes through a forge doesn't need another, and one that carries something a Forge can't use is left
-- alone, as that would jam it.
-- Returns the cell of its north-west corner. Every place is tried out, which takes long on a full floor: `rest`, if
-- given, is called before each one, and may yield (see Slices).
function Flow.forgeSpot(preview: Preview.Preview, floor: number, rest: (() -> ())?): Cell?
	local width, depth = Kinds.size(FORGE, SOUTH)
	local tried: { [number]: boolean } = {}
	local before = Flow.survey(preview, floor)
	local clashes = Feeds.clashes(preview, floor)
	local best: Cell?, bestScore = nil, 0
	-- Listed first, because more may be built during a rest.
	local belts: { Preview.Building } = {}
	preview:each(function(building)
		if building.floor == floor and Kinds.of[building.typeId] == "belt" and building.id >= 0 then
			table.insert(belts, building)
		end
	end)
	for _, building in belts do
		for x = building.x - width + 1, building.x do
			for z = building.z - depth + 1, building.z do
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
				local after = Flow.survey(trial, floor)
				local score = if after.forged > before.forged
					then 2
					elseif before.bars == "none" and after.bars == "broken" then 1
					else 0
				-- The position breaks ties, as buildings come in no particular order.
				score -= (x + z * Grid.SIZE) * 1e-5
				if score > bestScore and Feeds.clashes(trial, floor) <= clashes then
					best, bestScore = { x = x, z = z }, score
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
		for _, start in ahead(preview, drill) do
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
