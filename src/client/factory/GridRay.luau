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

-- How far along a ray it gets into the box from (x0, y0, z0) to (x1, y1, z1), or nil if it misses. The ray starts at
-- (fromX, fromY, fromZ). All plain numbers, so it makes nothing: the search under the pointer asks it for every building
-- on the floor, every frame.
function GridRay.span(
	fromX: number,
	fromY: number,
	fromZ: number,
	alongX: number,
	alongY: number,
	alongZ: number,
	x0: number,
	y0: number,
	z0: number,
	x1: number,
	y1: number,
	z1: number
): number?
	local enter, leave = 0, math.huge
	if alongX == 0 then
		if fromX < x0 or fromX > x1 then
			return nil
		end
	else
		local near, far = (x0 - fromX) / alongX, (x1 - fromX) / alongX
		enter = math.max(enter, math.min(near, far))
		leave = math.min(leave, math.max(near, far))
	end
	if alongY == 0 then
		if fromY < y0 or fromY > y1 then
			return nil
		end
	else
		local near, far = (y0 - fromY) / alongY, (y1 - fromY) / alongY
		enter = math.max(enter, math.min(near, far))
		leave = math.min(leave, math.max(near, far))
	end
	if alongZ == 0 then
		if fromZ < z0 or fromZ > z1 then
			return nil
		end
	else
		local near, far = (z0 - fromZ) / alongZ, (z1 - fromZ) / alongZ
		enter = math.max(enter, math.min(near, far))
		leave = math.min(leave, math.max(near, far))
	end
	return if enter <= leave then enter else nil
end

-- The same, for a box from the origin to `size`.
function GridRay.box(origin: Position, direction: Position, size: Position): number?
	return GridRay.span(
		origin.X,
		origin.Y,
		origin.Z,
		direction.X,
		direction.Y,
		direction.Z,
		0,
		0,
		0,
		size.X,
		size.Y,
		size.Z
	)
end

-- A box from `min` to `max`, as HitShapes has them.
export type Box = { min: { number }, max: { number } }

-- How far along a ray it first gets into one of a shape's boxes, or nil if it misses them all. The ray is in the
-- shape's own space.
function GridRay.shape(origin: Position, direction: Position, boxes: { Box }): number?
	local nearest: number? = nil
	local fromX, fromY, fromZ = origin.X, origin.Y, origin.Z
	local alongX, alongY, alongZ = direction.X, direction.Y, direction.Z
	for _, box in boxes do
		local min, max = box.min, box.max
		local along =
			GridRay.span(fromX, fromY, fromZ, alongX, alongY, alongZ, min[1], min[2], min[3], max[1], max[2], max[3])
		if along and (nearest == nil or along < nearest) then
			nearest = along
		end
	end
	return nearest
end

return GridRay
