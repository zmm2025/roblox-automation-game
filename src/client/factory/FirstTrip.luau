--!strict
-- How long a machine's first item can take to get to it: from the nearest drill or working machine that feeds it, the
-- time that makes one item, plus the time it takes on the belts between, at their speed. A machine put down or joined
-- to a line this recently doesn't yet say it needs anything (see Stall). No Roblox APIs, so the tests run it under
-- Lune.
--   local ticks = FirstTrip.arrivals(preview)[forge.id]   -- nil when nothing feeds it
--   local seconds = FirstTrip.quietSeconds(ticks)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Trace = require(script.Parent.Parent.guide.Trace)

local FirstTrip = {}

-- Ticks a tube adds to its entrance's lane, as Model has it.
local TUBE_TICKS = 10

type Node = { building: Preview.Building, came: number?, ready: number }

-- A small binary heap of nodes, soonest first.
local function push(heap: { Node }, node: Node)
	table.insert(heap, node)
	local i = #heap
	while i > 1 do
		local up = i // 2
		if heap[up].ready <= heap[i].ready then
			break
		end
		heap[up], heap[i] = heap[i], heap[up]
		i = up
	end
end

local function pop(heap: { Node }): Node
	local top = heap[1]
	local last = table.remove(heap) :: Node
	if #heap > 0 then
		heap[1] = last
		local i = 1
		while true do
			local left, right, least = i * 2, i * 2 + 1, i
			if left <= #heap and heap[left].ready < heap[least].ready then
				least = left
			end
			if right <= #heap and heap[right].ready < heap[least].ready then
				least = right
			end
			if least == i then
				break
			end
			heap[least], heap[i] = heap[i], heap[least]
			i = least
		end
	end
	return top
end

local function tierOf(preview: Preview.Preview, building: Preview.Building): any
	local def = preview.placement.catalog.byId[building.typeId]
	return if def then def.tiers[building.tier] or def.tiers[1] else nil
end

-- Ticks an item takes to cross a belt, bridge, splitter, lift or tube.
local function laneTicks(preview: Preview.Preview, building: Preview.Building, kind: string?): number
	local tier = tierOf(preview, building)
	local speed = if tier and tier.speed and tier.speed > 0 then tier.speed else 1
	local length = if kind == "lift" then Grid.LIFT_UNITS else Grid.CELL_UNITS
	local ticks = math.ceil(length / speed)
	return if kind == "tube_in" then ticks + TUBE_TICKS else ticks
end

-- Ticks a drill takes to dig one item, or a machine to make one, at the plot's speed in permille. A machine's slowest
-- recipe counts.
local function makeTicks(preview: Preview.Preview, building: Preview.Building, kind: string?, speed: number): number
	local def = preview.placement.catalog.byId[building.typeId]
	local tier = tierOf(preview, building)
	if def == nil or tier == nil then
		return 0
	end
	local rate = math.max(speed, 1)
	if kind == "drill" then
		return math.ceil((tier.period or 0) * 1000 / rate)
	end
	local goal = 0
	for _, recipe in def.recipes do
		goal = math.max(goal, recipe.goal)
	end
	return math.ceil(goal / (rate * (tier.speed or 1)))
end

local function statusOf(preview: Preview.Preview, building: Preview.Building): string
	if building.id <= 0 then
		-- Not in the simulation yet.
		return "IdleNoInput"
	end
	local status: string = preview.world:view(preview.plotIndex, building.id)
	return status
end

-- For each machine that something feeds, by id: the soonest tick, counted from now, that its first item could get to
-- it, if every drill and machine on the way started from nothing. `speed` is the plot's speed in permille.
function FirstTrip.arrivals(preview: Preview.Preview, speed: number?): { [number]: number }
	local rate = speed or preview.world:speed(preview.plotIndex)
	local layout = preview.layout
	local heap: { Node } = {}
	-- When an item can leave each building, by building and the way it crosses a bridge.
	local done: { [Preview.Building]: { [number]: boolean } } = {}
	local arrived: { [number]: number } = {}

	preview:each(function(building)
		local kind = Ports.kindOf(layout, building)
		local status: string = if kind == "drill" or kind == "machine" then statusOf(preview, building) else "None"
		local source = if kind == "drill" then status ~= "Paused" else kind == "machine" and status == "Working"
		if source then
			push(heap, { building = building, came = nil, ready = makeTicks(preview, building, kind, rate) })
		end
	end)

	while #heap > 0 do
		local node = pop(heap)
		local building = node.building
		local way = node.came or -1
		local seen = done[building] or {}
		done[building] = seen
		if seen[way] then
			continue
		end
		seen[way] = true
		for _, start in Trace.ahead(preview, building, node.came) do
			if not Grid.inBounds(start.x, start.z) then
				continue
			end
			local there = preview:at(start.floor, start.x, start.z)
			if there == nil or there == building then
				continue
			elseif not Ports.accepts(layout, start.floor, start.x, start.z, start.dir) then
				continue
			end
			local found = there :: Preview.Building
			local kind = Ports.kindOf(layout, found)
			if kind == "machine" then
				local before = arrived[found.id]
				if before == nil or node.ready < before then
					arrived[found.id] = node.ready
				end
				-- What it makes goes on, once it has made it.
				push(heap, { building = found, came = nil, ready = node.ready + makeTicks(preview, found, kind, rate) })
			elseif not Ports.solid[kind :: string] then
				local came = if kind == "bridge" then start.dir else nil
				push(heap, { building = found, came = came, ready = node.ready + laneTicks(preview, found, kind) })
			end
		end
	end
	return arrived
end

-- How long a machine says nothing about needing input after it is put down or joined to a line, in seconds: until its
-- first item could have got there, and a little more, between the least and the most. With nothing feeding it, the least.
function FirstTrip.quietSeconds(ticks: number?): number
	local tuning = Content.tuning
	local least, most = tuning.newMachineQuietSeconds, tuning.newMachineMostQuietSeconds
	if ticks == nil then
		return least
	end
	return math.clamp(ticks / Grid.TICKS_PER_SECOND + tuning.firstTripMarginSeconds, least, most)
end

export type Quiet = {
	-- It says nothing about needing input until this time.
	quietUntil: number,
	-- Whether anything fed it when its line was last looked at. Nil before the first look.
	fed: boolean?,
}

-- Looks at a machine's line again, at time `now`. It stays quiet from when it was put down (`placedAt`, if it is new),
-- and from when something first feeds it, until its first item could be there. `ticks` is how soon that could be, from
-- `arrivals`, or nil when nothing feeds it.
function FirstTrip.hold(quiet: Quiet, placedAt: number?, ticks: number?, now: number)
	local seconds = FirstTrip.quietSeconds(ticks)
	if placedAt then
		quiet.quietUntil = math.max(quiet.quietUntil, placedAt + seconds)
	end
	if quiet.fed == false and ticks ~= nil then
		quiet.quietUntil = math.max(quiet.quietUntil, now + seconds)
	end
	quiet.fed = ticks ~= nil
end

return FirstTrip
