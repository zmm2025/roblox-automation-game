--!strict
--!native
--!optimize 2
-- Where the camera stands while it is on a rare find that rides along a belt. The place beside the find is picked once,
-- with all of the way ahead of it in mind, and kept: the camera goes along with the find without turning as the belt
-- does. Of every side, height and distance it takes the one that is the least trouble to get to and from which, all the
-- way, nothing is between the camera and the find and no one building fills more than about a third of the view. When
-- there is no such place, it takes the one where that is so for most of the way. Everything is in the plot's own space,
-- with heights from the floor's surface. No Roblox APIs, so the tests run it under Lune.

local CaveBox = require("./CaveBox")
local Ride = require("../factory/Ride")

export type Point = Ride.Point
export type Box = { x0: number, y0: number, z0: number, x1: number, y1: number, z1: number }

-- What is around. `buildings` has the boxes of each building, and of the Core, together; `loose` is everything else
-- that can hide the find, such as rock.
export type Scene = { buildings: { { Box } }, loose: { Box } }

-- How far from the find the camera is across the floor, at three heights, and the height of what it sees over its
-- distance; `shape` is the view's width over its height.
export type Framing = { near: number, heights: { number }, view: number, shape: number }

-- The camera's place beside the find: the way from the find to it, in radians from south towards east, how far that way,
-- and how high.
export type Shot = { angle: number, near: number, above: number }

local FindShot = {}

-- The camera stops going along when the find gets this near to where it goes in.
local STOP_STUDS = 2
-- The most of the view that one building may fill. What is measured is a little rough, so this is under a third.
local MOST_SHARE = 0.29
-- The view is measured on this many points across and down.
local ACROSS, DOWN = 16, 9
-- And first on these few, with one box round the whole building, which is a lot quicker. If that is under the limit by
-- this much, there is no need for the rest.
local FEW_ACROSS, FEW_DOWN = 8, 5
local CLEARLY = 0.1
-- What is this near to the find can't be told from what carries it.
local SKIP_STUDS = 3
local MARGIN_STUDS = 0.6
-- Sides to try all round, further back each time, and places along the way to look at, this far apart.
local SIDES = 16
local SCALES = { 1, 1.25, 1.5, 1.8 }
local MOST_PLACES = 14
local PLACE_STUDS = 2.5

-- What each thing costs, to weigh them against one another. For the camera to go halfway round the find; a quarter of the
-- way is a good deal less than half of that.
local TURN_COST = 5
-- Neither along nor across the belts.
local SLANT_COST = 0.5
local HEIGHT_COST = { 0, 0.75, 2 }
local FAR_COST = 4
-- The way there goes through a building.
local THROUGH_COST = 1.5
-- Any trouble at all, and trouble all of the way.
local FAULT_COST, FAULTS_COST = 8, 60
local CLOSE_FAULT = 0.2
-- On the side of the seller.
local BEYOND_COST = 40

-- Something in the scene, with the box round all of it, and the middle and the square of the reach of the ball round that.
type Solid = {
	boxes: { Box },
	all: Box,
	around: { Box },
	isBuilding: boolean,
	x: number,
	y: number,
	z: number,
	ball: number,
}
-- What the camera has to see from one place on the way: where it goes from, what it looks at, and what is around.
-- And then, for the shot that is being tried, where the camera is, whether it had room to be there, and whether it sees
-- the find.
type Place = {
	anchor: Point,
	target: Point,
	solids: { Solid },
	eyeX: number,
	eyeY: number,
	eyeZ: number,
	isIn: boolean,
	isSeen: boolean,
}

-- Whether the line from a to b goes through a box or within `margin` of it.
local function crosses(
	box: Box,
	ax: number,
	ay: number,
	az: number,
	bx: number,
	by: number,
	bz: number,
	margin: number
): boolean
	local enter, leave = 0, 1
	local way = bx - ax
	local low, high = box.x0 - margin - ax, box.x1 + margin - ax
	if math.abs(way) < 1e-6 then
		if low > 0 or high < 0 then
			return false
		end
	else
		local t0, t1 = low / way, high / way
		enter, leave = math.max(enter, math.min(t0, t1)), math.min(leave, math.max(t0, t1))
		if enter > leave then
			return false
		end
	end
	way = bz - az
	low, high = box.z0 - margin - az, box.z1 + margin - az
	if math.abs(way) < 1e-6 then
		if low > 0 or high < 0 then
			return false
		end
	else
		local t0, t1 = low / way, high / way
		enter, leave = math.max(enter, math.min(t0, t1)), math.min(leave, math.max(t0, t1))
		if enter > leave then
			return false
		end
	end
	way = by - ay
	low, high = box.y0 - margin - ay, box.y1 + margin - ay
	if math.abs(way) < 1e-6 then
		return low <= 0 and high >= 0
	end
	local t0, t1 = low / way, high / way
	return math.max(enter, math.min(t0, t1)) <= math.min(leave, math.max(t0, t1))
end

-- How much of the view from `eye` towards `at` some boxes fill between them, as a share, measured on so many points
-- across and down.
function FindShot.share(
	eye: Point,
	at: Point,
	boxes: { Box },
	view: number,
	shape: number,
	across: number,
	down: number
): number
	local lookX, lookY, lookZ = at.x - eye.x, at.y - eye.y, at.z - eye.z
	local length = math.sqrt(lookX * lookX + lookY * lookY + lookZ * lookZ)
	lookX, lookY, lookZ = lookX / length, lookY / length, lookZ / length
	local level = math.max(math.sqrt(lookX * lookX + lookZ * lookZ), 1e-6)
	local rightX, rightZ = -lookZ / level, lookX / level
	local upX, upY, upZ = -lookX * lookY / level, level, -lookZ * lookY / level
	-- Only what could be in it at all.
	local list: { Box } = {}
	for _, box in boxes do
		local ahead = (if lookX > 0 then box.x1 else box.x0) * lookX
			+ (if lookY > 0 then box.y1 else box.y0) * lookY
			+ (if lookZ > 0 then box.z1 else box.z0) * lookZ
		if ahead > eye.x * lookX + eye.y * lookY + eye.z * lookZ then
			table.insert(list, box)
		end
	end
	if #list == 0 then
		return 0
	end
	local covered = 0
	for column = 1, across do
		local right = ((column - 0.5) / across * 2 - 1) * view * shape
		local alongX, alongZ = lookX + right * rightX, lookZ + right * rightZ
		for row = 1, down do
			local up = (1 - (row - 0.5) / down * 2) * view
			local wayX, wayY, wayZ = alongX + up * upX, lookY + up * upY, alongZ + up * upZ
			for _, box in list do
				local ax, bx = (box.x0 - eye.x) / wayX, (box.x1 - eye.x) / wayX
				local ay, by = (box.y0 - eye.y) / wayY, (box.y1 - eye.y) / wayY
				local az, bz = (box.z0 - eye.z) / wayZ, (box.z1 - eye.z) / wayZ
				local enter = math.max(0, math.min(ax, bx), math.min(ay, by), math.min(az, bz))
				if enter < math.min(math.max(ax, bx), math.max(ay, by), math.max(az, bz)) then
					covered += 1
					break
				end
			end
		end
	end
	return covered / (across * down)
end

-- What the camera goes along with: the find, until it is about to go in somewhere, and from there on the place it was at.
-- What it looks at is the find itself, still.
function FindShot.anchor(ride: Ride.Ride, x: number, y: number, z: number): (number, number, number)
	for _, stop in ride.ends do
		local offX, offZ = x - stop.x, z - stop.z
		if stop.wayY ~= 0 then
			-- Up a tube or a Lift, or down one.
			if offX * offX + offZ * offZ < 1 and (stop.y - y) * stop.wayY < STOP_STUDS then
				return x, stop.y - stop.wayY * STOP_STUDS, z
			end
			continue
		end
		local left = -(offX * stop.wayX + offZ * stop.wayZ)
		-- How far to the side of the way in.
		local aside = offX * stop.wayZ - offZ * stop.wayX
		if math.abs(left) < STOP_STUDS and math.abs(aside) < 1 and y > stop.y - 1 and y < stop.over + 1 then
			local back = STOP_STUDS - left
			return x - stop.wayX * back, stop.y, z - stop.wayZ * back
		end
	end
	return x, y, z
end

-- A place for the camera kept inside the cave: between its walls and between its floor and the slab over it. Past the
-- open edge it's still kept as low as the slab, so that it doesn't jump as it goes over the edge.
function FindShot.hold(room: CaveBox.Room, x: number, y: number, z: number): (number, number, number)
	local reach = room.wall - room.margin
	return math.clamp(x, -reach, room.size + reach),
		math.clamp(y, room.bottom + room.margin, room.top - room.margin),
		math.max(z, -reach)
end

local function solidOf(boxes: { Box }, isBuilding: boolean): Solid
	local all = table.clone(boxes[1])
	for _, box in boxes do
		all.x0, all.y0, all.z0 = math.min(all.x0, box.x0), math.min(all.y0, box.y0), math.min(all.z0, box.z0)
		all.x1, all.y1, all.z1 = math.max(all.x1, box.x1), math.max(all.y1, box.y1), math.max(all.z1, box.z1)
	end
	return {
		boxes = boxes,
		all = all,
		around = { all },
		isBuilding = isBuilding,
		x = (all.x0 + all.x1) / 2,
		y = (all.y0 + all.y1) / 2,
		z = (all.z0 + all.z1) / 2,
		ball = ((all.x1 - all.x0) ^ 2 + (all.y1 - all.y0) ^ 2 + (all.z1 - all.z0) ^ 2) / 4,
	}
end

-- Where the camera goes from in each place along the way that it is judged by, with what is within `reach` of there.
local function placesOf(ride: Ride.Ride, solids: { Solid }, reach: number): { Place }
	local targets: { Point } = {}
	local step = math.max(PLACE_STUDS, #ride.points * PLACE_STUDS / MOST_PLACES)
	local last: Point? = nil
	for _, point in ride.points do
		if
			last == nil
			or (point.x - last.x) ^ 2 + (point.y - last.y) ^ 2 + (point.z - last.z) ^ 2 >= (step - 0.1) ^ 2
		then
			table.insert(targets, point)
			last = point
		end
	end
	for _, stop in ride.ends do
		-- Where it was last seen going in, and its copy over that.
		local x, y, z = stop.x - stop.wayX, stop.y - stop.wayY, stop.z - stop.wayZ
		table.insert(targets, { x = x, y = y, z = z })
		table.insert(targets, { x = x, y = stop.over, z = z })
	end
	local places: { Place } = {}
	for _, target in targets do
		local x, y, z = FindShot.anchor(ride, target.x, target.y, target.z)
		local near: { Solid } = {}
		for _, solid in solids do
			local all = solid.all
			local farX = math.max(all.x0 - x, 0, x - all.x1)
			local farY = math.max(all.y0 - y, 0, y - all.y1)
			local farZ = math.max(all.z0 - z, 0, z - all.z1)
			local far = farX * farX + farY * farY + farZ * farZ
			-- Rock that the find is inside of is an arch over it, or a wall that goes round.
			if far < reach * reach and (solid.isBuilding or far > 0) then
				table.insert(near, solid)
			end
		end
		table.insert(places, {
			anchor = { x = x, y = y, z = z },
			target = target,
			solids = near,
			eyeX = 0,
			eyeY = 0,
			eyeZ = 0,
			isIn = true,
			isSeen = true,
		})
	end
	return places
end

-- How much something is in the way between the camera and the find in one place: 1 when something is right between them,
-- less when it is only close by, as a Drill always is to what has just come out of it.
local function hiding(place: Place, eyeX: number, eyeY: number, eyeZ: number): number
	local target = place.target
	local wayX, wayY, wayZ = eyeX - target.x, eyeY - target.y, eyeZ - target.z
	local out = math.min(SKIP_STUDS / math.sqrt(wayX * wayX + wayY * wayY + wayZ * wayZ), 1)
	local fromX, fromY, fromZ = target.x + wayX * out, target.y + wayY * out, target.z + wayZ * out
	local fault = 0
	for _, solid in place.solids do
		if crosses(solid.all, fromX, fromY, fromZ, eyeX, eyeY, eyeZ, MARGIN_STUDS) then
			for _, box in solid.boxes do
				-- What the find is in, such as a Sorter, only counts from further out.
				local isIn = target.x > box.x0
					and target.x < box.x1
					and target.y > box.y0
					and target.y < box.y1
					and target.z > box.z0
					and target.z < box.z1
				local x, y, z = target.x, target.y, target.z
				if isIn then
					x, y, z = fromX, fromY, fromZ
				end
				if crosses(box, x, y, z, eyeX, eyeY, eyeZ, 0) then
					return 1
				elseif crosses(box, fromX, fromY, fromZ, eyeX, eyeY, eyeZ, MARGIN_STUDS) then
					fault = CLOSE_FAULT
				end
			end
		end
	end
	return fault
end

-- How much too much of the view one building fills in one place: 0 when none does, and up to 1.
local function crowding(place: Place, eyeX: number, eyeY: number, eyeZ: number, framing: Framing): number
	local target = place.target
	local fault = 0
	local view, shape = framing.view, framing.shape
	local eye = { x = eyeX, y = eyeY, z = eyeZ }
	local lookX, lookY, lookZ = target.x - eyeX, target.y - eyeY, target.z - eyeZ
	for _, solid in place.solids do
		if not solid.isBuilding then
			continue
		end
		local x, y, z, ball = solid.x - eyeX, solid.y - eyeY, solid.z - eyeZ, solid.ball
		local far = x * x + y * y + z * z
		if far > ball then
			-- The ball around it says how much of the view it could fill at most, which for most is far too little.
			-- And what is behind the camera fills none.
			local isBehind = x * lookX + y * lookY + z * lookZ < 0
			if isBehind or 1.5 * math.pi * ball / (far - ball) < MOST_SHARE * 4 * view * view * shape then
				continue
			end
		end
		if FindShot.share(eye, target, solid.around, view, shape, FEW_ACROSS, FEW_DOWN) < MOST_SHARE - CLEARLY then
			continue
		end
		local share = FindShot.share(eye, target, solid.boxes, view, shape, ACROSS, DOWN)
		if share > MOST_SHARE then
			fault = math.max(fault, math.min(0.1 + (share - MOST_SHARE) * 3, 1))
		end
	end
	return fault
end

local function turnBetween(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end
FindShot.turnBetween = turnBetween

-- The furthest that the camera could be from the find.
function FindShot.reach(framing: Framing): number
	return SCALES[#SCALES] * math.sqrt(framing.near ^ 2 + framing.heights[#framing.heights] ^ 2)
end

-- Picks the camera's place for a ride. `from` is where the camera is now. With `now`, the shot it is in already, that
-- one is kept if it will do, and the camera goes round no more than a quarter turn for a better one. Also returns how
-- much is wrong with it: 0 when all of it is as it should be.
function FindShot.choose(
	ride: Ride.Ride,
	scene: Scene,
	room: CaveBox.Room?,
	framing: Framing,
	from: Point,
	now: Shot?
): (Shot, number)
	local start = ride.points[1]
	local fromX, fromZ = from.x - start.x, from.z - start.z
	local base = if now then now.angle elseif fromX * fromX + fromZ * fromZ > 0.01 then math.atan2(fromX, fromZ) else 0

	local shots: { { shot: Shot, cost: number } } = {}
	if now then
		table.insert(shots, { shot = now, cost = 0 })
	end
	for side = 0, SIDES - 1 do
		local angle = side / SIDES * 2 * math.pi
		local turn = math.abs(turnBetween(base, angle))
		if now and turn > math.pi / 2 + 0.01 then
			continue
		end
		local aside = (turn / math.pi) ^ 1.5 * TURN_COST + (if side % (SIDES / 4) == 0 then 0 else SLANT_COST)
		for height, above in framing.heights do
			for _, scale in SCALES do
				table.insert(shots, {
					shot = { angle = angle, near = framing.near * scale, above = above * scale },
					cost = aside + HEIGHT_COST[height] + (scale - 1) * FAR_COST,
				})
			end
		end
	end
	table.sort(shots, function(a, b)
		return a.cost < b.cost
	end)

	local solids: { Solid } = {}
	for _, building in scene.buildings do
		table.insert(solids, solidOf(building, true))
	end
	for _, box in scene.loose do
		table.insert(solids, solidOf({ box }, false))
	end
	local places = placesOf(ride, solids, FindShot.reach(framing))
	local best, bestCost, bestFaults = shots[1].shot, math.huge, 0
	for _, try in shots do
		-- The rest cost more before anything is known to be wrong with them.
		if try.cost >= bestCost then
			break
		end
		local shot = try.shot
		local cost = try.cost
		local wayX, wayZ = math.sin(shot.angle), math.cos(shot.angle)
		for _, stop in ride.ends do
			if wayX * stop.wayX + wayZ * stop.wayZ > 0.05 then
				cost += BEYOND_COST
				break
			end
		end
		for _, place in places do
			local anchor = place.anchor
			local x, y, z = anchor.x + wayX * shot.near, anchor.y + shot.above, anchor.z + wayZ * shot.near
			place.isIn = true
			if room then
				local inX, inY, inZ = FindShot.hold(room, x, y, z)
				place.isIn = math.abs(x - inX) + math.abs(y - inY) + math.abs(z - inZ) < 0.5
				x, y, z = inX, inY, inZ
			end
			place.eyeX, place.eyeY, place.eyeZ = x, y, z
		end
		if now == nil then
			local first = places[1]
			for _, solid in solids do
				if
					solid.isBuilding
					and crosses(solid.all, from.x, from.y, from.z, first.eyeX, first.eyeY, first.eyeZ, 1)
				then
					cost += THROUGH_COST
				end
			end
		end
		local faults = 0
		local function add(fault: number)
			if fault > 0 then
				cost += fault / #places * FAULTS_COST + (if faults == 0 then FAULT_COST else 0)
				faults += fault
			end
		end
		-- What is quick to find out first.
		for _, place in places do
			if cost >= bestCost then
				break
			end
			local hidden = hiding(place, place.eyeX, place.eyeY, place.eyeZ)
			place.isSeen = hidden < 1
			add(hidden)
		end
		for _, place in places do
			if cost >= bestCost then
				break
			elseif place.isSeen then
				local crowded = crowding(place, place.eyeX, place.eyeY, place.eyeZ, framing)
				add(math.max(crowded, if place.isIn then 0 else 0.3))
			end
		end
		if cost < bestCost then
			best, bestCost, bestFaults = shot, cost, faults
		end
	end
	return best, bestFaults
end

return FindShot
