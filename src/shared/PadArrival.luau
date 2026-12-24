--!strict
-- Where a ride to a Lift pad puts a player down, and which way they look: from the pad into their mine. The pad is in
-- the plot's corner, right beside one of the shaft's pillars, so from the pad's middle the pillar fills a third of the
-- view whichever way into the mine they face: the camera follows behind them, next to it. From the pad's inner corner,
-- facing the middle of the back wall, it is out of the way. Facing the middle of the plot brings the camera round so near
-- to the rock on the pillar that it is a quarter of the view again. Plain arithmetic, so the tests run it under Lune.

local WorldConfig = require("./WorldConfig")

local PadArrival = {}

-- From the pad's edge in to a character's middle: near enough to the edge for the view, and on the pad rather than on
-- what may be built beside it.
local EDGE_STUDS = 0.5

-- How far along a plot's axis to come down: from the middle of the pad's cells towards the middle of the plot, to just
-- inside the pad's edge.
local function inward(first: number, last: number): number
	local middle = (first + last + 1) / 2 * WorldConfig.CELL
	local reach = (last - first + 1) / 2 * WorldConfig.CELL - EDGE_STUDS
	return middle + reach * math.sign(WorldConfig.FLOOR_SIZE / 2 - middle)
end

-- The spot on a floor's surface, in the world.
function PadArrival.spot(plotIndex: number, floor: number): (number, number, number)
	local pad = WorldConfig.LIFT_PAD
	return WorldConfig.plotToWorldXYZ(
		plotIndex,
		inward(pad.x0, pad.x1),
		WorldConfig.floorY(floor) - WorldConfig.TOP_Y,
		inward(pad.z0, pad.z1)
	)
end

-- The level direction from there to the middle of the mine's back wall, as x and z, one stud long.
function PadArrival.facing(plotIndex: number): (number, number)
	local x, _, z = PadArrival.spot(plotIndex, 1)
	local wallX, _, wallZ = WorldConfig.plotToWorldXYZ(plotIndex, WorldConfig.FLOOR_SIZE / 2, 0, 0)
	local wayX, wayZ = wallX - x, wallZ - z
	local length = math.sqrt(wayX ^ 2 + wayZ ^ 2)
	return wayX / length, wayZ / length
end

return PadArrival
