--!strict
-- Where the camera and the player go in the ride down to a new layer, and how long the end of it takes. Plain numbers,
-- so the tests can hold the whole path against the real shapes under Lune (see juice/Breakthrough, which plays it).
--
-- The player is put down in the mine, not in front of the Core: the follow camera is 12.5 studs behind them, and a spot
-- right in front of the Core puts it in the Core or behind it, with nothing else on the screen.

local WorldConfig = require("./WorldConfig")

export type Point = { x: number, y: number, z: number }
-- Where the camera is and what it looks at, from the middle of the platform.
export type Shot = { eye: Point, at: Point }

local BreakthroughShots = {}

-- The platform, in a plot's own space. The shaft is past z = 96.
BreakthroughShots.MIDDLE_X = WorldConfig.FLOOR_SIZE / 2
BreakthroughShots.PLATFORM_Z = 122

local function shot(eyeX: number, eyeY: number, eyeZ: number, atX: number, atY: number, atZ: number): Shot
	return { eye = { x = eyeX, y = eyeY, z = eyeZ }, at = { x = atX, y = atY, z = atZ } }
end

-- Before the ride, and on the way down.
BreakthroughShots.HIGH = shot(9, 17, 21, 0, -3, 0)
BreakthroughShots.CLOSE = shot(7, 9, 15, 0, 1, 0)
-- The end of the ride. The first is the one to use; the others are for when the cave has something in its way: from the
-- other side, from higher, and closer in.
BreakthroughShots.LOW = {
	shot(-6, 4.5, 14, 1, 6, -8),
	shot(6, 4.5, 14, -1, 6, -8),
	shot(-5, 9, 12, 1, 5, -8),
	shot(5, 9, 12, -1, 5, -8),
	shot(-3, 5, 9, 1, 6, -8),
}
-- How far the camera eases back over the end of the ride.
BreakthroughShots.ARRIVE_BACK_STUDS = 3

-- The cell the player ends up on: past the Core and to one side of it, with every layer's rocks to look at and none of
-- them underfoot or right in front.
BreakthroughShots.LANDING = { x = 14, z = 17 }
-- The first view from there, in studs: level and up from the character's middle, and the point over it that it looks at.
-- It is where the player's own camera follows from, so that it goes on from there without a jump.
BreakthroughShots.BEHIND = 11.9
BreakthroughShots.OVER = 5.9
BreakthroughShots.FOCUS_OVER = 2

-- From when the player has their camera back to when the HUD comes back.
BreakthroughShots.HANDOVER_SECONDS = 0.7
-- The last of that, when the title and the bars leave, so that nothing of them is left over the HUD. With reduced
-- motion they only have to be taken away.
BreakthroughShots.LEAVE_SECONDS = 0.55
BreakthroughShots.STILL_LEAVE_SECONDS = 0.35

-- The turn from grid north to the middle of the mine's back wall, anticlockwise from above.
function BreakthroughShots.landingYaw(): number
	local landing, cell = BreakthroughShots.LANDING, WorldConfig.CELL
	return math.atan2((landing.x + 0.5) * cell - WorldConfig.FLOOR_SIZE / 2, (landing.z + 0.5) * cell)
end

return BreakthroughShots
