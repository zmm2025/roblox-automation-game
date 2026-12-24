--!strict
-- Where everything in the world is. Plain numbers and arithmetic, so it also runs outside Roblox; only the functions
-- that return a CFrame need the engine.
--
-- Six plots stand around a hexagonal shaft whose axis is x = z = 0. Each plot is a stack of floors, and floor N is
-- layer N. A floor's cell (x, z) counts from its north-west corner: x grows east, z grows south, and the south edge is
-- open to the shaft.

local WorldConfig = {}

-- The plain table is for tests, which run without Vector3.
export type Position = Vector3 | { X: number, Y: number, Z: number }

-- Inclusive cell ranges.
export type CellRect = { x0: number, x1: number, z0: number, z1: number }

WorldConfig.PLOT_COUNT = 6
WorldConfig.LAYER_COUNT = 6

WorldConfig.GRID = 24
WorldConfig.CELL = 4
WorldConfig.FLOOR_SIZE = 96
-- Between one floor's surface and the next one's.
WorldConfig.FLOOR_HEIGHT = 48
WorldConfig.SLAB_THICKNESS = 6

-- Height of floor 1's surface, of the Top Level's deck, and of the pool at the bottom.
WorldConfig.TOP_Y = 0
WorldConfig.RIM_Y = 48
WorldConfig.POOL_Y = -304

-- From the shaft's axis to the plots' open edge, and to the inner edge of the public ledges.
WorldConfig.SHAFT_APOTHEM = 116
WorldConfig.LEDGE_APOTHEM = 102
-- From the shaft's axis to the faces of the pillars at its corners, between the plots.
WorldConfig.CORNER_APOTHEM = 130
-- A pillar's size, across its face and back from it. Rock stands out from the face.
WorldConfig.CORNER_WIDTH = 34
WorldConfig.CORNER_DEPTH = 8
-- The tag on each layer's public ledge, whose "Layer" attribute says which.
WorldConfig.LEDGE_TAG = "Ledge"

-- The event stage on the Top Level, where the Giant Geode stands: on the corner between plots 1 and 2, this far from
-- the shaft's axis.
WorldConfig.STAGE_TURNS = 0.5
WorldConfig.STAGE_STUDS = 150

WorldConfig.CORE = { x0 = 10, x1 = 13, z0 = 22, z1 = 23 } :: CellRect
WorldConfig.LIFT_PAD = { x0 = 0, x1 = 1, z0 = 22, z1 = 23 } :: CellRect
-- Where the owner appears, off to one side so the Core doesn't hide the shaft. Also where the pool throws them back to.
WorldConfig.SPAWN = { x0 = 6, x1 = 7, z0 = 14, z1 = 15 } :: CellRect

-- Unit direction from the shaft's axis out to a plot, as x and z.
local function outward(plotIndex: number): (number, number)
	assert(plotIndex >= 1 and plotIndex <= WorldConfig.PLOT_COUNT, "no such plot")
	local angle = (plotIndex - 1) * 2 * math.pi / WorldConfig.PLOT_COUNT
	return math.sin(angle), math.cos(angle)
end

-- How far a plot is turned about the vertical axis, in radians. Its local south (+z) faces the shaft.
function WorldConfig.plotYaw(plotIndex: number): number
	return (plotIndex - 1) * 2 * math.pi / WorldConfig.PLOT_COUNT + math.pi
end

-- Height of a floor's surface.
function WorldConfig.floorY(floor: number): number
	return WorldConfig.TOP_Y - (floor - 1) * WorldConfig.FLOOR_HEIGHT
end

-- A point in the plot's own space (from floor 1's north-west corner) as world x, y, z.
function WorldConfig.plotToWorldXYZ(plotIndex: number, x: number, y: number, z: number): (number, number, number)
	local outX, outZ = outward(plotIndex)
	-- Local +x is (-outZ, outX) and local +z is (-outX, -outZ).
	local east = x - WorldConfig.FLOOR_SIZE / 2
	local away = WorldConfig.SHAFT_APOTHEM + WorldConfig.FLOOR_SIZE - z
	return outX * away - outZ * east, WorldConfig.TOP_Y + y, outZ * away + outX * east
end

-- The inverse of plotToWorldXYZ.
function WorldConfig.worldToPlotXYZ(plotIndex: number, position: Position): (number, number, number)
	local outX, outZ = outward(plotIndex)
	local away = position.X * outX + position.Z * outZ
	local east = position.Z * outX - position.X * outZ
	return east + WorldConfig.FLOOR_SIZE / 2,
		position.Y - WorldConfig.TOP_Y,
		WorldConfig.SHAFT_APOTHEM + WorldConfig.FLOOR_SIZE - away
end

-- The centre of a cell, on the floor's surface.
function WorldConfig.cellToWorldXYZ(plotIndex: number, floor: number, x: number, z: number): (number, number, number)
	local cell = WorldConfig.CELL
	local y = -(floor - 1) * WorldConfig.FLOOR_HEIGHT
	return WorldConfig.plotToWorldXYZ(plotIndex, (x + 0.5) * cell, y, (z + 0.5) * cell)
end

-- The floor at a height, unclamped: 0 is the Top Level. A floor's space starts at the bottom of its slab, so a point
-- that rounding put just under the surface still counts.
local function floorAt(y: number): number
	return 1 - math.floor((y - WorldConfig.TOP_Y + WorldConfig.SLAB_THICKNESS) / WorldConfig.FLOOR_HEIGHT)
end

-- The floor at a height, unclamped: 0 is the Top Level, and past the last layer is the pool.
WorldConfig.floorOfY = floorAt

-- The layer at a height: 1 at the Top Level and above, the deepest layer in the pool.
function WorldConfig.layerOfY(y: number): number
	return math.clamp(floorAt(y), 1, WorldConfig.LAYER_COUNT)
end

-- The floor and cell a world position is in, or nil when it isn't over that plot.
function WorldConfig.worldToCell(plotIndex: number, position: Position): (number?, number?, number?)
	local localX, _, localZ = WorldConfig.worldToPlotXYZ(plotIndex, position)
	local floor = floorAt(position.Y)
	local x = math.floor(localX / WorldConfig.CELL)
	local z = math.floor(localZ / WorldConfig.CELL)
	local grid = WorldConfig.GRID
	if floor < 1 or floor > WorldConfig.LAYER_COUNT or x < 0 or x >= grid or z < 0 or z >= grid then
		return nil, nil, nil
	end
	return floor, x, z
end

-- Like worldToCell, for whichever plot the position is in: plot, floor, x, z.
function WorldConfig.locate(position: Position): (number?, number?, number?, number?)
	for plotIndex = 1, WorldConfig.PLOT_COUNT do
		local floor, x, z = WorldConfig.worldToCell(plotIndex, position)
		if floor then
			return plotIndex, floor, x, z
		end
	end
	return nil, nil, nil, nil
end

function WorldConfig.inRect(rect: CellRect, x: number, z: number): boolean
	return x >= rect.x0 and x <= rect.x1 and z >= rect.z0 and z <= rect.z1
end

-- The middle of a cell rectangle, in cells: cellToWorld takes it as is.
function WorldConfig.rectCentre(rect: CellRect): (number, number)
	return (rect.x0 + rect.x1) / 2, (rect.z0 + rect.z1) / 2
end

-- The middle of the event stage, on the Top Level's deck.
function WorldConfig.stageXYZ(): (number, number, number)
	local angle = WorldConfig.STAGE_TURNS * 2 * math.pi / WorldConfig.PLOT_COUNT
	return math.sin(angle) * WorldConfig.STAGE_STUDS, WorldConfig.RIM_Y, math.cos(angle) * WorldConfig.STAGE_STUDS
end

-- The CFrames below all face grid north (their look vector is the plot's -z), so multiplying by an offset works in the
-- plot's own axes.

-- Floor 1's north-west corner.
function WorldConfig.plotCFrame(plotIndex: number): CFrame
	return WorldConfig.floorOrigin(plotIndex, 1)
end

-- A floor's north-west corner, at its surface.
function WorldConfig.floorOrigin(plotIndex: number, floor: number): CFrame
	local x, y, z = WorldConfig.plotToWorldXYZ(plotIndex, 0, -(floor - 1) * WorldConfig.FLOOR_HEIGHT, 0)
	return CFrame.new(x, y, z) * CFrame.Angles(0, WorldConfig.plotYaw(plotIndex), 0)
end

-- The centre of a cell, at the floor's surface.
function WorldConfig.cellToWorld(plotIndex: number, floor: number, x: number, z: number): CFrame
	local worldX, worldY, worldZ = WorldConfig.cellToWorldXYZ(plotIndex, floor, x, z)
	return CFrame.new(worldX, worldY, worldZ) * CFrame.Angles(0, WorldConfig.plotYaw(plotIndex), 0)
end

return WorldConfig
