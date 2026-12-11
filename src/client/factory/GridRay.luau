--!strict
-- Finds the cell that a ray points at. No Roblox APIs, so the tests run it under Lune.

type Position = { X: number, Y: number, Z: number }

-- What this needs of WorldConfig.
export type World = {
	LAYER_COUNT: number,
	floorY: (floor: number) -> number,
	locate: (position: any) -> (number?, number?, number?, number?),
}

local GridRay = {}

-- The plot, floor, x and z that a ray comes down on, or nil. `floorsOf` returns how many of a plot's floors are open.
function GridRay.cell(
	world: World,
	floorsOf: (plotIndex: number) -> number,
	origin: Position,
	direction: Position
): (number?, number?, number?, number?)
	if direction.Y >= 0 then
		return nil, nil, nil, nil
	end
	for floor = 1, world.LAYER_COUNT do
		local y = world.floorY(floor)
		local along = (y - origin.Y) / direction.Y
		if along > 0 then
			local plotIndex, _, x, z = world.locate({
				X = origin.X + direction.X * along,
				Y = y,
				Z = origin.Z + direction.Z * along,
			})
			if plotIndex then
				-- Whatever is below is hidden by this floor, or by the rock it's sealed with.
				if floor > floorsOf(plotIndex) then
					return nil, nil, nil, nil
				end
				return plotIndex, floor, x, z
			end
		end
	end
	return nil, nil, nil, nil
end

-- How far along a ray it gets into a box, or nil if it misses. The box goes from the origin to `size`.
function GridRay.box(origin: Position, direction: Position, size: Position): number?
	local enter, leave = 0, math.huge
	for _, axis in { "X", "Y", "Z" } do
		local from, along, length = (origin :: any)[axis], (direction :: any)[axis], (size :: any)[axis]
		if along == 0 then
			if from < 0 or from > length then
				return nil
			end
		else
			local near, far = -from / along, (length - from) / along
			enter = math.max(enter, math.min(near, far))
			leave = math.min(leave, math.max(near, far))
		end
	end
	return if enter <= leave then enter else nil
end

return GridRay
