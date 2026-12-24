--!strict
-- The way a camera scene takes between a player's cave and the Top Level, or from one floor to another: out over the open
-- shaft, up or down it, and in again. It never goes through a floor's slab, a ledge or the Core Drill, and it passes
-- over a cave's machines, not among them. While it climbs or drops it looks down, so that nothing over it is seen from
-- below: the undersides of the slabs and ledges showed as flat sheets of another layer's colour. Each end is in the
-- space of the plot it is over, in studs. No Roblox APIs, so the tests run it under Lune.

local ShaftPath = {}

export type Point = { x: number, y: number, z: number }
-- One end of the way: a point in its plot's own space, and what turns such a point into the space both ends share.
export type End = { point: Point, place: (point: Point) -> Point }
-- Which way it looks: round the up axis, and up or down, in radians.
export type Look = { yaw: number, pitch: number }

local SIZE = 96
local MIDDLE = SIZE / 2
local FLOOR_HEIGHT = 48
local SLAB = 6
-- Out over the shaft: this far out from the cave's back wall, far enough past the public ledges that they go by as thin
-- edges with the caves over them, and not as sheets across the view. And at least this far to one side of the Core Drill
-- but no nearer to the shaft's corners than the other.
ShaftPath.SHAFT_Z = 150
local LEAST_ASIDE, MOST_ASIDE = 18, 38
-- Anything out past this is over the shaft already.
local OUT_Z = 112
-- How high over a cave's floor it goes in or out, over the machines, and over the Top Level's deck, over the leaderboard
-- stands and the Core Drill's crown.
local OVER = 22
local DECK_OVER = 30
-- How far down it looks on the way. The view is up to 92 degrees high, so this keeps its top edge level or lower.
ShaftPath.DOWN = math.rad(46)

-- When it has left the one cave and when it starts into the other, as shares of the time, and how much the way up or
-- down the shaft overlaps those, so that it sweeps round the corners and never stops at one. Without a cave at one end,
-- the shaft has its time.
local LEAVE_BY, ENTER_FROM = 0.32, 0.68
local OVERLAP = 0.07
local TILT = 0.12

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Where a floor's surface is, for a point over it. The Top Level's deck is floor 0.
local function groundOf(y: number): number
	return math.floor((y + SLAB) / FLOOR_HEIGHT) * FLOOR_HEIGHT
end

local function isOut(point: Point): boolean
	return point.z >= OUT_Z
end

-- The point over the shaft that a way in or out of a cave goes by.
local function gate(point: Point): Point
	if isOut(point) then
		return { x = point.x, y = point.y, z = math.max(point.z, ShaftPath.SHAFT_Z) }
	end
	local across = point.x - MIDDLE
	local side = if across < 0 then -1 else 1
	local ground = groundOf(point.y)
	local over = if ground > 0 then DECK_OVER else OVER
	return {
		x = MIDDLE + side * math.clamp(math.abs(across), LEAST_ASIDE, MOST_ASIDE),
		y = math.max(point.y, ground + over),
		z = ShaftPath.SHAFT_Z,
	}
end

-- From a cave to its gate. It rises and goes aside first, then out. From over the shaft it only goes out.
local function leave(point: Point, by: Point, t: number): Point
	if isOut(point) then
		return { x = point.x, y = point.y, z = mix(point.z, by.z, smooth(t)) }
	end
	-- On the Top Level a leaderboard stand is right by the way to the Beacon, so it is up before it goes out.
	local isDeck = groundOf(point.y) > 0
	local upBy, outFrom = if isDeck then 0.42 else 0.55, if isDeck then 0.28 else 0.15
	local aside = smooth(t / upBy)
	return {
		x = mix(point.x, by.x, aside),
		y = mix(point.y, by.y, aside),
		z = mix(point.z, by.z, smooth((t - outFrom) / (1 - outFrom))),
	}
end

-- Where the camera is in the shared space, `t` of the way through, from 0 to 1.
function ShaftPath.at(start: End, finish: End, t: number): Point
	local from, to = start.point, finish.point
	local fromGate, toGate = gate(from), gate(to)
	local first, last = start.place(fromGate), finish.place(toGate)
	local starts = if isOut(from) then 0 else LEAVE_BY - OVERLAP
	local ends = if isOut(to) then 1 else ENTER_FROM + OVERLAP
	local out = start.place(leave(from, fromGate, math.min(t / LEAVE_BY, 1)))
	local back = finish.place(leave(to, toGate, math.min((1 - t) / (1 - ENTER_FROM), 1)))
	local along = smooth((t - starts) / (ends - starts))
	-- Each part is how far it still is from its gate, on top of the way between the two.
	return {
		x = mix(first.x, last.x, along) + (out.x - first.x) + (back.x - last.x),
		y = mix(first.y, last.y, along) + (out.y - first.y) + (back.y - last.y),
		z = mix(first.z, last.z, along) + (out.z - first.z) + (back.z - last.z),
	}
end

-- Which way it looks, `t` of the way through. It turns the short way round.
function ShaftPath.look(from: Look, to: Look, t: number): Look
	local turn = (to.yaw - from.yaw + math.pi) % (2 * math.pi) - math.pi
	local s = smooth(t)
	local pitch = mix(from.pitch, to.pitch, s)
	local down = math.min(smooth(t / TILT), smooth((1 - t) / (1 - ENTER_FROM)))
	return { yaw = from.yaw + turn * s, pitch = mix(pitch, math.min(pitch, -ShaftPath.DOWN), down) }
end

return ShaftPath
