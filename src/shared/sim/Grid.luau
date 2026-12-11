--!strict
-- Grid constants and geometry. Directions are 0 = north (-z), 1 = east (+x), 2 = south (+z), 3 = west (-x).

local Grid = {
	-- Cells along each side of a floor.
	SIZE = 24,
	CELLS = 24 * 24,
	CELL_STUDS = 4,
	-- Lane units per cell, along a whole lift, and the least gap between two items.
	CELL_UNITS = 240,
	LIFT_UNITS = 1200,
	SPACING = 120,
	TICKS_PER_SECOND = 10,
	-- Indexed by direction + 1.
	DX = { 0, 1, 0, -1 },
	DZ = { -1, 0, 1, 0 },
}

-- The key of a cell: 1 to CELLS, in rows from north to south.
function Grid.cell(x: number, z: number): number
	return z * Grid.SIZE + x + 1
end

-- The x and z of a cell key.
function Grid.at(cell: number): (number, number)
	return (cell - 1) % Grid.SIZE, (cell - 1) // Grid.SIZE
end

function Grid.inBounds(x: number, z: number): boolean
	return x >= 0 and z >= 0 and x < Grid.SIZE and z < Grid.SIZE
end

function Grid.opposite(dir: number): number
	return (dir + 2) % 4
end

-- A footprint's size once rotated.
function Grid.size(width: number, depth: number, rot: number): (number, number)
	if rot % 2 == 1 then
		return depth, width
	end
	return width, depth
end

-- Where a cell of a width x depth footprint ends up once the footprint is rotated clockwise.
function Grid.rotate(width: number, depth: number, x: number, z: number, rot: number): (number, number)
	if rot == 1 then
		return depth - 1 - z, x
	elseif rot == 2 then
		return width - 1 - x, depth - 1 - z
	elseif rot == 3 then
		return z, width - 1 - x
	end
	return x, z
end

return Grid
