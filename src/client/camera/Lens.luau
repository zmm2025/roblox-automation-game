--!strict
-- When a machine is in the lens: the camera is inside it, or so near behind it that it fills the view. Then it goes
-- altogether; one further off between the camera and the player only fades to a ghost. A machine that has gone stays
-- gone a little past where it went, so that a camera resting at its edge doesn't make it flicker. No Roblox APIs, so
-- the tests run it under Lune.

export type Box = { min: { number }, max: { number } }
export type Fade = "none" | "ghost" | "gone"
export type Between = "no" | "beside" | "across"

local Lens = {}

-- How near the camera comes to a machine before it is as good as inside, and how far it has to go for that to end. Both
-- are small, so that in first person one the player looks at stays, and only one they have walked into goes: machines
-- don't stop anyone.
Lens.ENTER = 0.4
Lens.LEAVE = 0.9
-- The same for a machine that stands between the camera and the player: any nearer and it fills the view.
Lens.FILL_ENTER = 6
Lens.FILL_LEAVE = 7.5
-- In Build, a view that looks down at least this steeply is a top-down one, and stays one until it is this much less
-- steep. Each is how far down the look vector points, from 0 to 1.
Lens.DOWN_ENTER = 0.55
Lens.DOWN_LEAVE = 0.48

-- One box round all of a model's boxes, so that the room between a Drill's legs counts as inside it.
function Lens.hull(boxes: { Box }): Box?
	local first = boxes[1]
	if first == nil then
		return nil
	end
	local low, high = table.clone(first.min), table.clone(first.max)
	for _, box in boxes do
		for axis = 1, 3 do
			low[axis] = math.min(low[axis], box.min[axis])
			high[axis] = math.max(high[axis], box.max[axis])
		end
	end
	return { min = low, max = high }
end

-- How far a point in the model's own space is from a box, 0 inside it.
function Lens.distance(box: Box, x: number, y: number, z: number): number
	local dx = math.max(box.min[1] - x, 0, x - box.max[1])
	local dy = math.max(box.min[2] - y, 0, y - box.max[2])
	local dz = math.max(box.min[3] - z, 0, z - box.max[3])
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- What a machine does now, from what it did a moment ago, how far the camera is from it, and how it stands to the line
-- from the camera to the player: beside it, close enough to hide some of them, or right across it.
function Lens.step(was: Fade, distance: number, between: Between): Fade
	local wasGone = was == "gone"
	if distance <= (if wasGone then Lens.LEAVE else Lens.ENTER) then
		return "gone"
	elseif between == "no" then
		return "none"
	end
	local near = distance <= (if wasGone then Lens.FILL_LEAVE else Lens.FILL_ENTER)
	return if near and between == "across" then "gone" else "ghost"
end

-- Whether a view looks down steeply enough to be a top-down one. `down` is how far down the look vector points.
function Lens.isTopDown(was: boolean, down: number): boolean
	return down >= (if was then Lens.DOWN_LEAVE else Lens.DOWN_ENTER)
end

return Lens
