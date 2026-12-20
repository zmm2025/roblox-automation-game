--!strict
-- The shapes of cracks, drawn the same for everyone from a seed: jagged lines running out from a middle, some with a
-- fork. Points are flat, in a circle of radius 1 round the middle, for the caller to lay on whatever is cracking: the
-- seal over an unopened floor, or a Geode being cracked by hand. Pure, so it runs under Lune for the tests.
--   local cracks = CrackPaths.make(seed, 6)   -- cracks[1].lines[1] = { { x = 0.1, y = 0 }, ... }

export type Point = { x: number, y: number }
-- One crack: its main line first, then any fork off it.
export type Crack = { lines: { { Point } } }

local CrackPaths = {}

-- How many pieces a main line has unless asked for another number, how far it can wander off its heading at each
-- point, in radians, and how likely it is to fork, from 0 to 1.
local STEPS = 4
local WANDER = 0.45
local FORK_CHANCE = 0.5

-- Random numbers that come out the same everywhere, under Lune too, as Scenery's do.
local function randomOf(seed: number): (low: number?, high: number?) -> number
	local state = (seed * 7919 + 104729) % 2147483647
	return function(low, high)
		state = state * 16807 % 2147483647
		local share = state / 2147483647
		return (low or 0) + ((high or 1) - (low or 0)) * share
	end
end

-- `count` cracks from the middle, evenly round it give or take, the same every time for the same seed. Each starts
-- `start` out from the middle and has `steps` pieces.
function CrackPaths.make(seed: number, count: number, start: number?, steps: number?): { Crack }
	local random = randomOf(seed)
	local from = start or 0.12
	local pieces = math.max(steps or STEPS, 2)
	local turn = random(0, 2 * math.pi)
	local cracks = {}
	for i = 1, count do
		local heading = turn + (i - 1 + random(-0.3, 0.3)) / count * 2 * math.pi
		local reach = random(0.75, 1)
		local line = {}
		local angle = heading
		for step = 0, pieces do
			local radius = from + (reach - from) * step / pieces
			table.insert(line, { x = math.cos(angle) * radius, y = math.sin(angle) * radius })
			angle = heading + random(-WANDER, WANDER) / (1 + step * 0.5)
		end
		local lines = { line }
		if random() < FORK_CHANCE then
			-- A short fork off the middle of the main line, bending away from it.
			local at = line[pieces // 2 + 1]
			local side = if random() < 0.5 then -1 else 1
			local bend = heading + side * random(0.5, 0.9)
			local length = random(0.25, 0.4)
			table.insert(lines, {
				{ x = at.x, y = at.y },
				{ x = at.x + math.cos(bend) * length * 0.5, y = at.y + math.sin(bend) * length * 0.5 },
				{ x = at.x + math.cos(bend + side * 0.3) * length, y = at.y + math.sin(bend + side * 0.3) * length },
			})
		end
		table.insert(cracks, { lines = lines })
	end
	return cracks
end

-- The top of a Geode rock, as (distance from the middle, height above its base) in studs. These are the rings of the
-- crystal hollow in assets/source/world/scripts/props.py. Rays only see a box.
local GEODE_TOP = {
	{ 0, 1.04 },
	{ 1.08, 1.04 },
	{ 1.62, 1.36 },
	{ 2.14, 2.72 },
	{ 2.45, 2.8 },
	{ 3.05, 2.55 },
	{ 3.56, 2 },
	{ 3.8, 1.5 },
}

-- How high a Geode rock's top is, `distance` studs from its middle.
function CrackPaths.geodeTop(distance: number): number
	for i = 2, #GEODE_TOP do
		local inner, outer = GEODE_TOP[i - 1], GEODE_TOP[i]
		if distance <= outer[1] then
			local along = math.max(0, distance - inner[1]) / (outer[1] - inner[1])
			return inner[2] + (outer[2] - inner[2]) * along
		end
	end
	return 0
end

return CrackPaths
