--!strict
-- How far a position is from things on a plot. The client picks what to mine with it, and the server checks.

local Content = require("./content/Content")
local Types = require("./sim/Types")
local WorldConfig = require("./WorldConfig")

local Reach = {}

-- How tall things count as, so that jumping doesn't put them out of reach.
Reach.HEIGHT = 8

-- The studs between a position and a block of cells on a floor, 0 inside it.
function Reach.toRect(plotIndex: number, floor: number, rect: Types.Rect, position: WorldConfig.Position): number
	local x, y, z = WorldConfig.worldToPlotXYZ(plotIndex, position)
	local cell = WorldConfig.CELL
	local left, back = rect.x * cell, rect.z * cell
	local base = -(floor - 1) * WorldConfig.FLOOR_HEIGHT
	local dx = math.max(left - x, 0, x - left - rect.width * cell)
	local dy = math.max(base - y, 0, y - base - Reach.HEIGHT)
	local dz = math.max(back - z, 0, z - back - rect.depth * cell)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Reach.toNode(plotIndex: number, floor: number, node: Types.NodeDef, position: WorldConfig.Position): number
	local size = Content.nodeSize
	return Reach.toRect(plotIndex, floor, { x = node.x, z = node.z, width = size, depth = size }, position)
end

-- The node of a floor that is nearest to a position and at most so many studs from it.
function Reach.nearestNode(plotIndex: number, floor: number, position: WorldConfig.Position, within: number): number?
	local nearest: number?, least = nil, within
	for index, node in Content.floors[floor].nodes do
		local studs = Reach.toNode(plotIndex, floor, node, position)
		if studs <= least then
			nearest, least = index, studs
		end
	end
	return nearest
end

-- The first node of a floor that a ray meets. `along` is a second point on the ray.
function Reach.nodeAlong(
	plotIndex: number,
	floor: number,
	from: WorldConfig.Position,
	along: WorldConfig.Position
): number?
	local x, y, z = WorldConfig.worldToPlotXYZ(plotIndex, from)
	local toX, toY, toZ = WorldConfig.worldToPlotXYZ(plotIndex, along)
	local size = Content.nodeSize * WorldConfig.CELL
	local base = -(floor - 1) * WorldConfig.FLOOR_HEIGHT

	-- Where the ray is between two planes: narrows the stretch of it that is inside the box.
	local function clip(enter: number, leave: number, at: number, step: number, low: number, high: number)
		if math.abs(step) < 1e-9 then
			return enter, if at >= low and at <= high then leave else -1
		end
		local a, b = (low - at) / step, (high - at) / step
		return math.max(enter, math.min(a, b)), math.min(leave, math.max(a, b))
	end

	local first: number?, soonest = nil, math.huge
	for index, node in Content.floors[floor].nodes do
		local left, back = node.x * WorldConfig.CELL, node.z * WorldConfig.CELL
		local enter, leave = 0, math.huge
		enter, leave = clip(enter, leave, x, toX - x, left, left + size)
		enter, leave = clip(enter, leave, y, toY - y, base, base + Reach.HEIGHT)
		enter, leave = clip(enter, leave, z, toZ - z, back, back + size)
		if enter <= leave and enter < soonest then
			first, soonest = index, enter
		end
	end
	return first
end

return Reach
