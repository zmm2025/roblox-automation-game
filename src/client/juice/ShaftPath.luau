--!strict
-- The way a camera scene takes between a player's cave and the Top Level, or from one floor to another: out over the open
-- shaft, up or down it, and in again. It never goes through a floor's slab, a ledge or the Core Drill, and it passes
-- over a cave's machines, not among them. A Lift's tube stands up to the ceiling, so it goes round those. While it climbs or drops it looks down, so that nothing over it is seen from
-- below: the undersides of the slabs and ledges showed as flat sheets of another layer's colour. Each end is in the
-- space of the plot it is over, in studs. No Roblox APIs, so the tests run it under Lune.

local ShaftPath = {}

export type Point = { x: number, y: number, z: number }
-- One end of the way: a point in its plot's own space, what turns such a point into the space both ends share, and where
-- Lifts' tubes stand on that floor, if any do.
export type End = { point: Point, place: (point: Point) -> Point, tubes: { Tube }? }
export type Tube = { x: number, z: number }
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
local LEAST_ASIDE, MOST_ASIDE, ASIDE_STEP = 18, 38, 4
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

-- How it leaves a cave: when it goes aside, by when it has, and when it starts out, as shares of the time that takes.
type Bend = { asideFrom: number, asideBy: number, outFrom: number }
-- The first is the usual one, and the rest are only for getting round a Lift. On the Top Level a leaderboard stand is
-- right by the way to the Beacon, so there it is up before it goes out.
local BENDS: { Bend } = {
	{ asideFrom = 0, asideBy = 0.55, outFrom = 0.15 },
	{ asideFrom = 0, asideBy = 0.35, outFrom = 0.3 },
	{ asideFrom = 0.3, asideBy = 0.9, outFrom = 0 },
	{ asideFrom = 0, asideBy = 0.55, outFrom = 0.45 },
}
local DECK_BEND: Bend = { asideFrom = 0, asideBy = 0.42, outFrom = 0.28 }
local UP_BY, DECK_UP_BY = 0.55, 0.42
-- How far from the middle of a tube it stays if it can, across or along, and how many places on the way are tried.
local TUBE_CLEAR = 6
local TUBE_TRIES = 60
-- Where the Core Drill stands in a cave, with room round it.
local CORE = { x0 = 36, x1 = 60, z0 = 83, z1 = 107 }

-- How one end leaves its cave: by where over the shaft, and how it bends on the way there.
type Exit = { gate: Point, bend: Bend }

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

-- From a cave to its gate. It rises and goes aside first, then out. From over the shaft it only goes out.
local function leave(point: Point, by: Exit, t: number): Point
	local gate, bend = by.gate, by.bend
	if isOut(point) then
		return { x = point.x, y = point.y, z = mix(point.z, gate.z, smooth(t)) }
	end
	return {
		x = mix(point.x, gate.x, smooth((t - bend.asideFrom) / (bend.asideBy - bend.asideFrom))),
		y = mix(point.y, gate.y, smooth(t / (if bend == DECK_BEND then DECK_UP_BY else UP_BY))),
		z = mix(point.z, gate.z, smooth((t - bend.outFrom) / (1 - bend.outFrom))),
	}
end

local function apart(tube: Tube, x: number, z: number): number
	return math.max(math.abs(x - tube.x), math.abs(z - tube.z))
end

-- How clear a way out of a cave is of the tubes, from 0 for through the middle of one to 1. A tube right by where it
-- starts only counts for how much nearer it gets. Less than 0 is through the Core Drill.
local function clearance(point: Point, by: Exit, tubes: { Tube }): number
	local clear = 1
	for try = 0, TUBE_TRIES do
		local at = leave(point, by, try / TUBE_TRIES)
		if at.x > CORE.x0 and at.x < CORE.x1 and at.z > CORE.z0 and at.z < CORE.z1 then
			return -1
		end
		for _, tube in tubes do
			local enough = math.clamp(apart(tube, point.x, point.z), 0.1, TUBE_CLEAR)
			clear = math.min(clear, apart(tube, at.x, at.z) / enough)
		end
	end
	return clear
end

-- The way one end leaves its cave: out over the shaft on its own side of the Core Drill, unless a Lift's tube is in the
-- way. Then it's the first way round, of a few, that is clear of them all, or the clearest one.
local function exitOf(finish: End): Exit
	local point, tubes = finish.point, finish.tubes
	if isOut(point) then
		return { gate = { x = point.x, y = point.y, z = math.max(point.z, ShaftPath.SHAFT_Z) }, bend = BENDS[1] }
	end
	local across = point.x - MIDDLE
	local side = if across < 0 then -1 else 1
	local ground = groundOf(point.y)
	local isDeck = ground > 0
	local function by(aside: number, bend: Bend): Exit
		local y = math.max(point.y, ground + (if isDeck then DECK_OVER else OVER))
		return { gate = { x = MIDDLE + aside, y = y, z = ShaftPath.SHAFT_Z }, bend = bend }
	end
	local usual = side * math.clamp(math.abs(across), LEAST_ASIDE, MOST_ASIDE)
	local best = by(usual, if isDeck then DECK_BEND else BENDS[1])
	if isDeck or tubes == nil or #tubes == 0 then
		return best
	end
	local clearest = clearance(point, best, tubes)
	for _, bend in BENDS do
		for _, toSide in { side, -side } do
			for aside = LEAST_ASIDE, MOST_ASIDE, ASIDE_STEP do
				if clearest >= 1 then
					return best
				end
				local exit = by(toSide * aside, bend)
				local clear = clearance(point, exit, tubes)
				if clear > clearest then
					best, clearest = exit, clear
				end
			end
		end
	end
	return best
end

-- The way from one end to the other: where the camera is in the shared space, `t` of the way through, from 0 to 1.
function ShaftPath.way(start: End, finish: End): (t: number) -> Point
	local from, to = start.point, finish.point
	local leaving, entering = exitOf(start), exitOf(finish)
	local first, last = start.place(leaving.gate), finish.place(entering.gate)
	local starts = if isOut(from) then 0 else LEAVE_BY - OVERLAP
	local ends = if isOut(to) then 1 else ENTER_FROM + OVERLAP
	return function(t)
		local out = start.place(leave(from, leaving, math.min(t / LEAVE_BY, 1)))
		local back = finish.place(leave(to, entering, math.min((1 - t) / (1 - ENTER_FROM), 1)))
		local along = smooth((t - starts) / (ends - starts))
		-- Each part is how far it still is from its gate, on top of the way between the two.
		return {
			x = mix(first.x, last.x, along) + (out.x - first.x) + (back.x - last.x),
			y = mix(first.y, last.y, along) + (out.y - first.y) + (back.y - last.y),
			z = mix(first.z, last.z, along) + (out.z - first.z) + (back.z - last.z),
		}
	end
end

-- One point of such a way. For more than one, make the way once: it looks for the clearest way round the Lifts.
function ShaftPath.at(start: End, finish: End, t: number): Point
	return ShaftPath.way(start, finish)(t)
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
