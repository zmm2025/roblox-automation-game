--!strict
-- Where the camera stands on the Top Level for the finale and for a Recore's scene: before the Core Drill's crown, and
-- before the plot's Star Beacon. Plain numbers in the plot's own space, so it also runs outside Roblox.
--
-- Each shot is worked out from where it ends: there, the tip of the gem or of the star is just under the dark bar at the
-- top. It starts further back along the way it looks, and pushes in from there, so what is in the picture at the end is
-- in it all the way.

local BeaconStack = require("./BeaconStack")
local Visuals = require("./content/Visuals")
local WorldConfig = require("./WorldConfig")

export type Point = { x: number, y: number, z: number }
-- Where the camera starts, a point it looks at, and how far it may push in towards it.
export type Shot = { eye: Point, at: Point, push: number }

local FinaleShots = {}

-- How far up the picture the tip is, from its middle (0) to its edge (1). The bars leave the middle 0.88 of it.
local TIP = 0.78

-- The crown: how far from it the camera ends, how high, and how far it pushes in to get there. The gem's top as
-- modelled, how much bigger than its biggest it is for a moment as it grows, and half of its width.
local CROWN_STUDS = 34
local CROWN_UP = 16
local CROWN_PUSH = 5
local CROWN_FIELD = 70
local GEM_TOP = 18.5
local GEM_GROWING = 0.04
local GEM_HALF = 4.5
-- How far over the shaft from the Core's middle the crown's own middle is.
local CROWN_LEAN = 3
-- Which side the camera is on, in degrees round from straight over the shaft. The leaderboards stand beside the first
-- plot's crown with their backs to the shaft, so there it stands on the deck and sees their fronts.
local CROWN_TURN = -12
local CROWN_TURNS: { [number]: number } = { [1] = 145 }

-- The Beacon: how far from it the camera ends for the lowest one, and how much further for each stud that one is taller,
-- how far it pushes in, and how high it ends. It stands to one side, further round for a taller one, from which it backs
-- away so far that the crown would stand in front of it. In degrees from straight over the shaft, and the other way for the
-- two plots by the leaderboards, which would be in the way or seen from behind.
local BEACON_STUDS = 50
local BEACON_STEP = 0.28
local BEACON_PUSH = 14
local BEACON_UP = 12
local BEACON_TURN = { least = 40, step = 0.18 }
local BEACON_SIDES: { [number]: number } = { [1] = 1, [2] = 1 }
-- How wide it sees: wider for a taller one, up to the most.
local FIELD = { least = 70, step = 0.2, most = 80 }
-- Half of the star's width, as modelled.
local STAR_HALF = 6.85

-- A shot that ends `studs` from a foot, `up` over it and turned to one side, with a tip that is `high` up and `near`
-- studs closer than the foot at the top of the picture.
local function shot(foot: Point, turn: number, studs: number, up: number, push: number, field: number, tip: Point): Shot
	local rise = math.atan2(tip.y - up, studs - tip.x)
	local pitch = rise - math.atan(TIP * math.tan(math.rad(field) / 2))
	local level, climb = math.cos(pitch), math.sin(pitch)
	local awayX, awayZ = math.sin(turn), math.cos(turn)
	local back = studs + push * level
	return {
		eye = { x = foot.x + awayX * back, y = foot.y + up - push * climb, z = foot.z + awayZ * back },
		at = { x = foot.x, y = foot.y + up + studs * math.tan(pitch), z = foot.z },
		push = push,
	}
end

-- Where the camera looks at a plot's crown from, whatever it has grown to.
function FinaleShots.crown(plotIndex: number): Shot
	local cellX, cellZ = WorldConfig.rectCentre(WorldConfig.CORE)
	local foot = {
		x = (cellX + 0.5) * WorldConfig.CELL,
		y = WorldConfig.RIM_Y,
		z = (cellZ + 0.5) * WorldConfig.CELL + CROWN_LEAN,
	}
	local scales = Visuals.coreRecore.crownScales
	local grown = scales[#scales] + GEM_GROWING
	local tip = { x = GEM_HALF * grown, y = GEM_TOP * grown, z = 0 }
	local turn = math.rad(CROWN_TURNS[plotIndex] or CROWN_TURN)
	return shot(foot, turn, CROWN_STUDS, CROWN_UP, CROWN_PUSH, CROWN_FIELD, tip)
end

-- Where the camera looks at a plot's Beacon of a tier from, and how wide it sees.
function FinaleShots.beacon(plotIndex: number, tier: number): (Shot, number)
	local plan = BeaconStack.plan(tier)
	local taller = plan.height - BeaconStack.plan(1).height
	local studs = BEACON_STUDS + BEACON_STEP * taller
	local field = math.min(FIELD.least + FIELD.step * taller, FIELD.most)
	local foot = { x = WorldConfig.FLOOR_SIZE / 2, y = WorldConfig.RIM_Y, z = Visuals.beacon.backStuds }
	local turn = math.rad(BEACON_TURN.least + BEACON_TURN.step * taller) * (BEACON_SIDES[plotIndex] or -1)
	local tip = { x = STAR_HALF * plan.across, y = plan.height, z = 0 }
	return shot(foot, turn, studs, BEACON_UP, BEACON_PUSH, field, tip), field
end

return FinaleShots
