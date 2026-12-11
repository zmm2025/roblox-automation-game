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

return Reach
