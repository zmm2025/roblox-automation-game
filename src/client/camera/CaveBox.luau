--!strict
-- The room the camera may be in on a floor: from rock wall to rock wall, between the floor and the slab over it, and
-- open to the shaft. Everything is in a plot's own space, in studs. No Roblox APIs, so the tests run it under Lune.

export type Room = {
	-- The build grid's size, and how far the rock walls stand out from it at the back and the sides.
	size: number,
	wall: number,
	-- The floor's surface and the underside of the slab over it.
	bottom: number,
	top: number,
	-- How near the camera may come to any of them.
	margin: number,
}

local CaveBox = {}

-- Whether a point is in a floor's cave, as far across as the rock walls: on the build grid or in the gallery round it.
-- Nothing past the open edge counts, as that is the shaft.
function CaveBox.holds(room: Room, x: number, z: number): boolean
	return x >= -room.wall and x <= room.size + room.wall and z >= -room.wall and z < room.size
end

-- Where the camera goes so that it stays in the room: moved straight back in from whichever wall, floor or ceiling it
-- went past. Out over the shaft it is free. Returns the same point when it's inside.
function CaveBox.clamp(room: Room, x: number, y: number, z: number): (number, number, number)
	if z >= room.size then
		return x, y, z
	end
	local reach = room.wall - room.margin
	return math.clamp(x, -reach, room.size + reach),
		math.clamp(y, room.bottom + room.margin, room.top - room.margin),
		math.max(z, -reach)
end

return CaveBox
