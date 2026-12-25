--!strict
-- When a machine is in the way of the camera. One that the camera is inside goes altogether. One that hides a good part
-- of the player fades to a ghost, and one so near the camera that it takes up a large part of the view in front of the
-- player, or hides them from close by, to a faint trace. Any other stays solid, however near the player it stands. Each
-- fade lasts a little past where it began, so that a camera resting at its edge doesn't make it flicker. No Roblox
-- APIs, so the tests run it under Lune.

export type Box = { min: { number }, max: { number } }
export type Fade = "none" | "ghost" | "trace" | "gone"
-- A point: across, up and along, in whatever space the box is in.
export type Point = { number }
-- How a machine stands to the player's view: how much of the player it hides, and how much of the screen it takes up in
-- front of them, each from 0 to 1.
export type Way = { hides: number, fills: number }
-- How it stands to the line from the camera to what a shot is of.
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
-- How much of the player a machine hides before it fades, and how little of them for that to end.
Lens.HIDES_ENTER = 0.4
Lens.HIDES_LEAVE = 0.15
-- The same for how much of the screen it takes up in front of them.
Lens.FILLS_ENTER = 0.3
Lens.FILLS_LEAVE = 0.2
-- How long a machine that is in the way no more stays faded, in seconds.
Lens.HOLD = 0.35
-- How long one that was just put down stays solid, unless it hides the player completely: it lands, and is looked at.
Lens.LANDING = 2.5
-- Nothing nearer than this in front of the camera is drawn.
local NEAR = 0.5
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

-- Whether a line from one point to another goes through a box, or ends in it.
function Lens.crosses(box: Box, from: Point, to: Point): boolean
	local enter, leave = 0, 1
	for axis = 1, 3 do
		local at, step = from[axis], to[axis] - from[axis]
		local low, high = box.min[axis], box.max[axis]
		if math.abs(step) < 1e-6 then
			if at < low or at > high then
				return false
			end
		else
			local a, b = (low - at) / step, (high - at) / step
			enter = math.max(enter, math.min(a, b))
			leave = math.min(leave, math.max(a, b))
			if enter > leave then
				return false
			end
		end
	end
	return true
end

-- How much of the screen a box takes up in front of the player, from 0 to 1, by the rectangle round it. `corners` are its
-- eight, in the camera's space with the third number how far in front of it: each differs from the ones 1, 2 and 4
-- places on in one direction. What is further off than `depth` isn't in front of the player. `wide` and `high` are how
-- far the view reaches to each side and up, one stud in front of the camera.
function Lens.fills(corners: { Point }, depth: number, wide: number, high: number): number
	local left, right, bottom, top = 1, -1, 1, -1
	local function add(x: number, y: number, away: number)
		local across, up = x / (away * wide), y / (away * high)
		left, right = math.min(left, across), math.max(right, across)
		bottom, top = math.min(bottom, up), math.max(top, up)
	end
	if depth <= NEAR then
		return 0
	end
	for index, corner in corners do
		if corner[3] >= NEAR and corner[3] <= depth then
			add(corner[1], corner[2], corner[3])
		end
		for _, on in { 1, 2, 4 } do
			-- Each edge once, where it goes through the nearest and the furthest that count.
			if (index - 1) // on % 2 == 1 then
				continue
			end
			local other = corners[index + on]
			for _, plane in { NEAR, depth } do
				if (corner[3] - plane) * (other[3] - plane) < 0 then
					local share = (plane - corner[3]) / (other[3] - corner[3])
					add(corner[1] + (other[1] - corner[1]) * share, corner[2] + (other[2] - corner[2]) * share, plane)
				end
			end
		end
	end
	left, right = math.max(left, -1), math.min(right, 1)
	bottom, top = math.max(bottom, -1), math.min(top, 1)
	return math.max(right - left, 0) * math.max(top - bottom, 0) / 4
end

-- What a machine does now in the player's own view, from what it did a moment ago, how far the camera is from it and how
-- it is in the way. `isLanding` is whether it was just put down.
function Lens.view(was: Fade, distance: number, way: Way, isLanding: boolean): Fade
	if distance <= (if was == "gone" then Lens.LEAVE else Lens.ENTER) then
		return "gone"
	end
	if isLanding and way.hides < 1 then
		return "none"
	end
	local isTrace = was == "trace" or was == "gone"
	if way.fills >= (if isTrace then Lens.FILLS_LEAVE else Lens.FILLS_ENTER) and not isLanding then
		return "trace"
	elseif way.hides >= (if was == "none" then Lens.HIDES_ENTER else Lens.HIDES_LEAVE) then
		return if distance <= (if isTrace then Lens.FILL_LEAVE else Lens.FILL_ENTER) then "trace" else "ghost"
	end
	return "none"
end

local ORDER: { [Fade]: number } = { none = 0, ghost = 1, trace = 2, gone = 3 }

-- Whether one fade shows less of a machine than another.
function Lens.isMore(fade: Fade, other: Fade): boolean
	return ORDER[fade] > ORDER[other]
end

-- What a machine does now in a shot of something, from what it did a moment ago, how far the camera is from it, and how
-- it stands to the line from the camera to that: beside it, close enough to hide some of them, or right across it.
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
