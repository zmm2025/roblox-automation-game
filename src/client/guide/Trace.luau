--!strict
-- Follows the items that come out of a building along its line: where they end up, the way to the Core, and the first
-- cell where they stop for good. Only for drawing and pointing: what really happens is up to the simulation. No Roblox
-- APIs, so the tests run it under Lune.
--   local line = Trace.follow(preview, drill)
--   line.sold          whether any of it gets to the Core or a Cash Portal
--   line.path          the buildings it goes through to get there
--   line.broken        where it stops, when it gets nowhere

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)

-- A cell that items go into, the way they go, and what sends them.
export type Start = { floor: number, x: number, z: number, dir: number, from: Preview.Building }

-- Where a line stops: on an empty cell after a drill or machine, on an empty cell after a belt (or the edge of the
-- floor), or on something that doesn't take items from that side. `from` is what sends them there.
export type BreakKind = "needsBelt" | "beltEnds" | "wrongWay"
export type Break = { floor: number, x: number, z: number, kind: BreakKind, from: Preview.Building }

export type Line = {
	-- Everything it gets to, but the building it starts from.
	reached: { [Preview.Building]: boolean },
	-- Whether any of it gets to something that sells it.
	sold: boolean,
	-- From the first building after the start to whatever sells it. Nil when nothing does.
	path: { Preview.Building }?,
	-- The first place it stops, nearest the start first. Nil when it never does.
	broken: Break?,
	-- Whether anything at all takes what comes straight out of the start.
	taken: boolean,
}

local Trace = {}

local function kindOf(preview: Preview.Preview, building: Preview.Building): string?
	return Ports.kindOf(preview.layout, building)
end

-- Whether a building is one solid thing that makes or sells items, rather than part of a line.
function Trace.isSolid(preview: Preview.Preview, building: Preview.Building): boolean
	return Ports.solid[kindOf(preview, building) :: string] == true
end

-- The cells a building sends items into, with the way they go. A lift sends them out on its other floor. Items that
-- came into a bridge going one way only go on that way, on the lane they came in on: `came` says which, when known.
function Trace.ahead(preview: Preview.Preview, building: Preview.Building, came: number?): { Start }
	local starts: { Start } = {}
	local def = preview.placement.catalog.byId[building.typeId]
	local function add(floor: number, x: number, z: number, dir: number)
		local toX, toZ = Ports.beside(x, z, dir)
		table.insert(starts, { floor = floor, x = toX, z = toZ, dir = dir, from = building })
	end
	if def and Placement.hasFront(def) then
		for _, cell in Placement.outputs(def, building.x, building.z, building.rot) do
			add(building.floor, cell.x, cell.z, building.rot)
		end
		return starts
	end
	local floor = building.floor
	if kindOf(preview, building) == "lift" then
		floor = Layout.liftFloor(building :: any)
	end
	local isBridge = kindOf(preview, building) == "bridge"
	for dir = 0, 3 do
		if Layout.sends(preview.layout, building, floor, dir) and not (isBridge and came and dir ~= came) then
			add(floor, building.x, building.z, dir)
		end
	end
	return starts
end

local function isSeller(preview: Preview.Preview, building: Preview.Building): boolean
	return kindOf(preview, building) == "seller"
end

-- Follows everything that comes out of `from`, nearest first.
function Trace.follow(preview: Preview.Preview, from: Preview.Building): Line
	local reached: { [Preview.Building]: boolean } = {}
	-- A bridge's two lanes are two ways through it, each followed once.
	local lanesDone: { [Preview.Building]: { [number]: boolean } } = {}
	local cameFrom: { [Preview.Building]: Preview.Building } = {}
	-- Where it stops, nearest first, and what sends something on somewhere.
	local stops: { Break } = {}
	local sends: { [Preview.Building]: boolean } = {}
	local seller: Preview.Building? = nil
	local taken = false
	local queue = { from }
	local ways: { number | false } = { false }
	local nextUp = 1
	while nextUp <= #queue do
		local building = queue[nextUp]
		local way = ways[nextUp]
		local came: number? = if type(way) == "number" then way else nil
		nextUp += 1
		for _, start in Trace.ahead(preview, building, came) do
			local there = if Grid.inBounds(start.x, start.z) then preview:at(start.floor, start.x, start.z) else nil
			local stop: BreakKind? = nil
			if there == nil then
				stop = if Trace.isSolid(preview, building) then "needsBelt" else "beltEnds"
			elseif there == building then
				-- Out of one side of something big and back into it: not a way out.
				continue
			elseif not Ports.accepts(preview.layout, start.floor, start.x, start.z, start.dir) then
				stop = "wrongWay"
			end
			if stop then
				local atEdge = not Grid.inBounds(start.x, start.z)
				table.insert(stops, {
					floor = start.floor,
					-- Off the floor, the belt that points there is where it ends.
					x = if atEdge then building.x else start.x,
					z = if atEdge then building.z else start.z,
					kind = stop,
					from = building,
				})
				continue
			end
			local found = there :: Preview.Building
			sends[building] = true
			if building == from then
				taken = true
			end
			if found == from then
				continue
			end
			local isBridge = kindOf(preview, found) == "bridge"
			if isBridge then
				local done = lanesDone[found] or {}
				lanesDone[found] = done
				if done[start.dir] then
					continue
				end
				done[start.dir] = true
			elseif reached[found] then
				continue
			end
			if not reached[found] then
				cameFrom[found] = building
			end
			reached[found] = true
			if isSeller(preview, found) then
				seller = seller or found
			else
				table.insert(queue, found)
				table.insert(ways, if isBridge then start.dir else false)
			end
		end
	end

	-- A drill or machine puts its items out of whichever front cell takes them, so an empty one beside one that does
	-- isn't where the line stops.
	local broken: Break? = nil
	for _, stop in stops do
		if stop.kind ~= "needsBelt" or not sends[stop.from] then
			broken = stop
			break
		end
	end

	local path: { Preview.Building }? = nil
	if seller then
		local list = {}
		local at: Preview.Building? = seller
		while at and at ~= from do
			table.insert(list, 1, at)
			at = cameFrom[at]
		end
		path = list
	end
	return { reached = reached, sold = seller ~= nil, path = path, broken = broken, taken = taken }
end

-- The drills on a floor whose items get to the Core after a change but didn't before, with the way they now go.
function Trace.joined(
	before: Preview.Preview,
	after: Preview.Preview,
	floor: number
): { { from: Preview.Building, path: { Preview.Building } } }
	local joined = {}
	after:each(function(building)
		if building.floor ~= floor or kindOf(after, building) ~= "drill" then
			return
		end
		local line = Trace.follow(after, building)
		if not line.sold then
			return
		end
		local was = before:building(building.id)
		if was == nil or not Trace.follow(before, was).sold then
			table.insert(joined, { from = building, path = line.path :: { Preview.Building } })
		end
	end)
	return joined
end

-- The middles of the buildings along a path, in cells, starting with the building it leaves from.
function Trace.cells(from: Preview.Building, path: { Preview.Building }): { { x: number, z: number, floor: number } }
	local points = {}
	local function add(building: Preview.Building)
		local width, depth = Kinds.size(building.typeId, building.rot)
		table.insert(
			points,
			{ x = building.x + (width - 1) / 2, z = building.z + (depth - 1) / 2, floor = building.floor }
		)
	end
	add(from)
	for _, building in path do
		add(building)
	end
	return points
end

return Trace
