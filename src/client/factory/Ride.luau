--!strict
-- Where an item on a belt goes from here: along its line to wherever it is taken in, down every way out of a Splitter or
-- a Sorter, since which one it takes isn't known. For cameras that follow one. Everything is in the plot's own space,
-- with heights from the floor's surface. No Roblox APIs, so the tests run it under Lune.

local LanePath = require("./LanePath")
local Layout = require("./Layout")

export type Point = { x: number, y: number, z: number }

-- Where a ride ends inside something, such as a seller's intake or a Tube Launcher, and the way it is going there: a
-- unit vector. `over` is how high over that place there is room for something to be seen.
export type End = {
	x: number,
	y: number,
	z: number,
	wayX: number,
	wayY: number,
	wayZ: number,
	over: number,
}

export type Ride = {
	-- In order along each way it could go, a few studs apart at most.
	points: { Point },
	ends: { End },
	-- The middles of the Splitters and Sorters on the way.
	forks: { Point },
}

local Ride = {}

local CELL = 4
local DX = { 0, 1, 0, -1 }
local DZ = { -1, 0, 1, 0 }
-- The most cells to go through, over all the ways.
local MOST_CELLS = 60
-- How far over where a find went in its copy turns (see play/Reveals), and over a Tube Launcher, clear of its cap.
Ride.LIFT = 2.5
local OVER_TUBE = LanePath.TUBE_CAP + 1.6
-- An item in a Lift is lost from sight at this height, just under the slab over the floor.
Ride.CEILING = 40

local function gap(ax: number, ay: number, az: number, b: Point): number
	return math.sqrt((ax - b.x) ^ 2 + (ay - b.y) ^ 2 + (az - b.z) ^ 2)
end

-- The points of one lane from the middle of its cell.
local function pointsOf(view: Layout.View, lane: Layout.Lane, side: number): { Point }
	local points: { Point } = {}
	local x, z = (lane.x + 0.5) * CELL, (lane.z + 0.5) * CELL
	for _, point in LanePath.points(Layout.route(view, lane, side)) do
		table.insert(points, { x = x + point.x, y = point.y, z = z + point.z })
	end
	return points
end

-- How far along a line of points the nearest place to `at` is, and how far it is from there.
local function nearest(points: { Point }, at: Point): (number, number)
	local best, bestGap = 1, math.huge
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local wayX, wayY, wayZ = b.x - a.x, b.y - a.y, b.z - a.z
		local length = wayX * wayX + wayY * wayY + wayZ * wayZ
		local t = if length > 0
			then math.clamp(((at.x - a.x) * wayX + (at.y - a.y) * wayY + (at.z - a.z) * wayZ) / length, 0, 1)
			else 0
		local far = gap(a.x + wayX * t, a.y + wayY * t, a.z + wayZ * t, at)
		if far < bestGap then
			best, bestGap = i + t, far
		end
	end
	return best, bestGap
end

-- The lane of what is on a cell that takes items going in a direction, for each way out of it.
local function lanesOf(view: Layout.View, building: Layout.Building, floor: number, x: number, z: number, going: number)
	local kind = view.kinds[building.typeId]
	local function lane(dir: number): Layout.Lane
		return {
			typeId = building.typeId,
			slot = 1,
			floor = floor,
			exitFloor = if kind == "lift" then Layout.liftFloor(building) else floor,
			x = x,
			z = z,
			dir = dir,
			length = 0,
		}
	end
	if kind == "bridge" then
		return { lane(going) }
	elseif kind == "splitter" or kind == "sorter" then
		local lanes = {}
		for dir = 0, 3 do
			if dir ~= (building.rot + 2) % 4 then
				table.insert(lanes, lane(dir))
			end
		end
		return lanes
	end
	return { lane(building.rot) }
end

-- The ride of an item that is at `at` on a lane, for so many seconds. `speedOf` says how many studs a second a building
-- moves items.
function Ride.ahead(
	view: Layout.View,
	from: Layout.Lane,
	at: Point,
	seconds: number,
	speedOf: (building: any) -> number
): Ride
	local ride: Ride = { points = { at }, ends = {}, forks = {} }
	local seen: { [string]: boolean } = {}
	local cells = 0
	local function add(point: Point)
		local last = ride.points[#ride.points]
		if gap(last.x, last.y, last.z, point) > 0.25 then
			table.insert(ride.points, point)
		end
	end
	local function finish(point: Point, wayX: number, wayY: number, wayZ: number, over: number?)
		table.insert(ride.ends, {
			x = point.x,
			y = point.y,
			z = point.z,
			wayX = wayX,
			wayY = wayY,
			wayZ = wayZ,
			over = over or math.min(point.y + Ride.LIFT, Ride.CEILING),
		})
	end

	-- Goes along a lane from a place on it, in points, and then on.
	local function follow(lane: Layout.Lane, side: number, start: number, left: number)
		local key = `{lane.x} {lane.z} {lane.dir} {side}`
		if left <= 0 or cells >= MOST_CELLS or seen[key] then
			return
		end
		seen[key] = true
		cells += 1
		local building = view.at(lane.floor, lane.x, lane.z)
		if building == nil then
			return
		end
		local speed = math.max(speedOf(building), 0.1)
		local kind = view.kinds[lane.typeId]
		local points = pointsOf(view, lane, side)
		local last = points[math.clamp(start // 1, 1, #points)]
		for i = start // 1 + 1, #points do
			local point = points[i]
			local rise = point.y - last.y
			if point.y > Ride.CEILING or point.y < 0 then
				-- Out of the floor, in a Lift.
				local y = if rise > 0 then Ride.CEILING else math.max(last.y, 0)
				local out = { x = point.x, y = y, z = point.z }
				add(out)
				finish(out, 0, math.sign(rise), 0)
				return
			end
			add(point)
			left -= gap(last.x, last.y, last.z, point) / speed
			if left <= 0 then
				return
			end
			last = point
		end
		if kind == "tube_in" then
			finish(last, 0, 1, 0, OVER_TUBE)
			return
		end
		local dir = lane.dir
		local x, z = lane.x + DX[dir + 1], lane.z + DZ[dir + 1]
		if kind == "splitter" or kind == "sorter" then
			-- Its lane stops in the middle.
			last = { x = (lane.x + x + 1) / 2 * CELL, y = last.y, z = (lane.z + z + 1) / 2 * CELL }
		end
		if Layout.endsInside(view, lane) then
			add(last)
			finish(last, DX[dir + 1], 0, DZ[dir + 1])
			return
		end
		local ahead = view.at(lane.floor, x, z)
		if ahead == nil or not Layout.takes(view, ahead, lane.floor, x, z, (dir + 2) % 4) then
			return
		end
		add(last)
		local isFork = view.kinds[ahead.typeId] == "splitter" or view.kinds[ahead.typeId] == "sorter"
		if isFork then
			table.insert(ride.forks, { x = (x + 0.5) * CELL, y = LanePath.DECK, z = (z + 0.5) * CELL })
		end
		for _, next in lanesOf(view, ahead, lane.floor, x, z, dir) do
			follow(next, (dir + 2) % 4, 1, left)
		end
	end

	-- The side it came in from isn't known, only where it is.
	local on = view.at(from.floor, from.x, from.z)
	local main = if on and view.kinds[on.typeId] == "belt" then Layout.mainSide(view, on) else (from.dir + 2) % 4
	local side, start, best = main, 1, math.huge
	for try = 0, 3 do
		if try ~= from.dir then
			local along, far = nearest(pointsOf(view, from, try), at)
			if far < best - 0.05 or (far < best + 0.05 and try == main) then
				side, start, best = try, along, far
			end
		end
	end
	if on then
		local kind = view.kinds[from.typeId]
		if kind == "splitter" or kind == "sorter" then
			table.insert(ride.forks, { x = (from.x + 0.5) * CELL, y = LanePath.DECK, z = (from.z + 0.5) * CELL })
			for _, lane in lanesOf(view, on, from.floor, from.x, from.z, from.dir) do
				follow(lane, side, start, seconds)
			end
		else
			follow(from, side, start, seconds)
		end
	end
	return ride
end

return Ride
