--!strict
-- The shape of the way across a cell, as points evenly spaced in lane units. Positions are in studs from the middle of
-- the cell the lane starts on, at the floor's surface, along the grid's axes. No Roblox APIs, so the tests run it under
-- Lune.

export type Route = {
	-- bend: a belt that turns. merge: from the side onto a straight belt. upper: over a bridge. tube: into a Tube
	-- Launcher, to the middle and up into the tube. catch: out of a Tube Catcher, down from the tube and out.
	kind: "straight" | "bend" | "merge" | "splitter" | "upper" | "lift" | "tube" | "catch",
	-- The side of the cell it comes in from, and the side it leaves by.
	side: number,
	dir: number,
	-- Comes down from the upper lane of a bridge, or goes up to one.
	down: boolean,
	up: boolean,
	-- Floors down, for a lift.
	drop: number,
}

export type Point = {
	x: number,
	y: number,
	z: number,
	-- The way items face here: a unit vector.
	faceX: number,
	faceY: number,
	faceZ: number,
}

local DX = { 0, 1, 0, -1 }
local DZ = { -1, 0, 1, 0 }

local LanePath = {
	-- Height of a belt's surface, and of a bridge's upper one at its ends and in the middle.
	DECK = 0.74,
	UPPER = 3.95,
	CREST = 4.13,
	-- How far through a belt the slope down from a bridge ends. The slope up to one is the same from the other end.
	SLOPE = 0.65,
	FLOOR_HEIGHT = 48,
	-- Where items go into a tube, and come out of one: the mouth under a Launcher's hood and a Catcher's funnel.
	TUBE_TOP = 2.7,
	-- The top of a tube's glass, under its glowing cap.
	TUBE_CAP = 6.9,
}

local HALF_CELL = 2
local BEND_STEPS = 8
-- Enough for the ends of the slopes to be on a point.
local SLOPE_STEPS = 20
-- A lift's way in and out are each a tenth of its length.
local LIFT_STEPS = 10
-- How far along a Launcher items reach its middle, and how far along a Catcher they reach the floor.
local TUBE_TURN = 0.55
local CATCH_DROP = 0.4
local TUBE_STEPS = 12
-- Items hop over a belt's rail to get onto it from the side.
local HOP_HEIGHT = 0.35
local HOP_END = 0.4

-- Where a route is at `t`, from 0 to 1.
local function at(route: Route, t: number): (number, number, number)
	local inX, inZ = DX[route.side + 1] * HALF_CELL, DZ[route.side + 1] * HALF_CELL
	local outX, outZ = DX[route.dir + 1] * HALF_CELL, DZ[route.dir + 1] * HALF_CELL
	local kind = route.kind
	local deck, upper = LanePath.DECK, LanePath.UPPER
	local rise = upper - deck

	if kind == "lift" then
		local fall = -route.drop * LanePath.FLOOR_HEIGHT
		if t < 0.1 then
			return inX * (1 - t * 10), deck, inZ * (1 - t * 10)
		elseif t > 0.9 then
			return outX * (t * 10 - 9), deck + fall, outZ * (t * 10 - 9)
		end
		return 0, deck + fall * (t - 0.1) / 0.8, 0
	elseif kind == "upper" then
		local y = upper + (LanePath.CREST - upper) * (1 - math.abs(2 * t - 1))
		return inX + (outX - inX) * t, y, inZ + (outZ - inZ) * t
	elseif kind == "tube" then
		if t < TUBE_TURN then
			local s = t / TUBE_TURN
			return inX * (1 - s), deck, inZ * (1 - s)
		end
		-- Faster and faster, up into the tube.
		local s = (t - TUBE_TURN) / (1 - TUBE_TURN)
		return 0, deck + (LanePath.TUBE_TOP - deck) * s * s, 0
	elseif kind == "catch" then
		if t < CATCH_DROP then
			local s = t / CATCH_DROP
			return 0, LanePath.TUBE_TOP + (deck - LanePath.TUBE_TOP) * (1 - (1 - s) * (1 - s)), 0
		end
		local s = (t - CATCH_DROP) / (1 - CATCH_DROP)
		return outX * s, deck, outZ * s
	end

	local y = deck
	if route.down and route.up then
		y = upper
	elseif route.down then
		y = deck + rise * math.max(1 - t / LanePath.SLOPE, 0)
	elseif route.up then
		y = deck + rise * math.max((t - 1) / LanePath.SLOPE + 1, 0)
	elseif kind == "merge" and t < HOP_END then
		y = deck + HOP_HEIGHT * math.sin(t / HOP_END * math.pi)
	end

	if kind == "splitter" then
		-- To the middle. Which way an item goes from there isn't known until it leaves.
		return inX * (1 - t), y, inZ * (1 - t)
	elseif kind == "bend" or kind == "merge" then
		-- A quarter turn about the corner between the two sides.
		local angle = t * math.pi / 2
		local fromIn, fromOut = 1 - math.sin(angle), 1 - math.cos(angle)
		return inX * fromIn + outX * fromOut, y, inZ * fromIn + outZ * fromOut
	end
	return inX + (outX - inX) * t, y, inZ + (outZ - inZ) * t
end

-- The number of steps to take. One is enough for a straight line.
local function stepsOf(route: Route): number
	if route.kind == "lift" then
		return LIFT_STEPS
	elseif route.kind == "tube" or route.kind == "catch" then
		return TUBE_STEPS
	elseif route.kind == "upper" then
		return 2
	elseif route.down ~= route.up then
		return SLOPE_STEPS
	elseif route.kind == "bend" then
		return BEND_STEPS
	elseif route.kind == "merge" then
		return BEND_STEPS * 2
	end
	return 1
end

-- The way an item faces at `t`.
local function face(route: Route, t: number): (number, number, number)
	if route.kind == "lift" or route.kind == "catch" then
		return DX[route.dir + 1], 0, DZ[route.dir + 1]
	elseif route.kind == "tube" then
		-- Away from the side it came in from, even going up.
		return -DX[route.side + 1], 0, -DZ[route.side + 1]
	end
	local before, after = math.max(t - 0.01, 0), math.min(t + 0.01, 1)
	local ax, ay, az = at(route, before)
	local bx, by, bz = at(route, after)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	if route.kind == "merge" and not (route.down or route.up) then
		dy = 0
	end
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	return dx / length, dy / length, dz / length
end

function LanePath.points(route: Route): { Point }
	local steps = stepsOf(route)
	local points = table.create(steps + 1)
	for i = 0, steps do
		local t = i / steps
		local x, y, z = at(route, t)
		local faceX, faceY, faceZ = face(route, t)
		points[i + 1] = { x = x, y = y, z = z, faceX = faceX, faceY = faceY, faceZ = faceZ }
	end
	return points
end

return LanePath
