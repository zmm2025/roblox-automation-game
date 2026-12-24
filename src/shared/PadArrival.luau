--!strict
-- Where a ride to a Lift pad puts a player down, and which way they look: from the pad into their mine. The pad is in
-- the plot's corner, right beside one of the shaft's pillars, so from the pad's middle the pillar fills a third of the
-- view whichever way into the mine they face: the camera follows behind them, next to it. From the pad's inner corner it
-- is out of the way. Plain arithmetic, so the tests run it under Lune.

local WorldConfig = require("./WorldConfig")

local PadArrival = {}

-- From a character's middle to its side: they come down with all of it over the pad, as anything can be built round it.
local BODY_STUDS = 1

-- How far along a plot's axis to come down: from the middle of the pad's cells towards the middle of the plot, to just
-- inside the pad's edge.
local function inward(first: number, last: number): number
	local middle = (first + last + 1) / 2 * WorldConfig.CELL
	local reach = (last - first + 1) / 2 * WorldConfig.CELL - BODY_STUDS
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

-- The level direction from there to the middle of the plot, as x and z, one stud long.
function PadArrival.facing(plotIndex: number): (number, number)
	local x, _, z = PadArrival.spot(plotIndex, 1)
	local half = WorldConfig.FLOOR_SIZE / 2
	local middleX, _, middleZ = WorldConfig.plotToWorldXYZ(plotIndex, half, 0, half)
	local wayX, wayZ = middleX - x, middleZ - z
	local length = math.sqrt(wayX ^ 2 + wayZ ^ 2)
	return wayX / length, wayZ / length
end

return PadArrival
