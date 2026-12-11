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

return GridRay
