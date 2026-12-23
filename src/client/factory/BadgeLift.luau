--!strict
-- How much higher than usual a badge over a machine has to float so that no part of the machine hides it from where
-- the camera is. From above, nothing can; from below the machine's top, the near edge of a high part can cover a badge
-- that stands just on top, so it rises until the sight line clears that edge. No Roblox APIs, so the tests run it under
-- Lune.

type Position = { X: number, Y: number, Z: number }
type Box = { min: { number }, max: { number } }

local BadgeLift = {}

-- How far over a part's top edge the sight line to the badge's foot passes.
BadgeLift.CLEAR = 0.3
-- The most it rises, for a camera right up against the machine.
BadgeLift.MOST = 8

-- How much higher than `foot` the badge's foot has to be, seen from `camera`. Both are in the space of one of the
-- machine's models, `boxes` being its hit shape (see HitShapes); the badge stands over the model's origin.
function BadgeLift.over(camera: Position, boxes: { Box }, foot: number): number
	local need = foot
	local away = math.sqrt(camera.X * camera.X + camera.Z * camera.Z)
	for _, box in boxes do
		local edge = box.max[2] + BadgeLift.CLEAR
		if camera.Y < edge then
			-- How far the camera is, across the floor, from the nearest point of the box.
			local dx = math.max(box.min[1] - camera.X, 0, camera.X - box.max[1])
			local dz = math.max(box.min[3] - camera.Z, 0, camera.Z - box.max[3])
			local near = math.sqrt(dx * dx + dz * dz)
			if near < 0.01 then
				need = math.huge
			elseif near < away then
				-- The line from the camera to the foot passes over the near edge.
				need = math.max(need, camera.Y + (edge - camera.Y) * away / near)
			end
		end
	end
	return math.clamp(need - foot, 0, BadgeLift.MOST)
end

-- How high a model stands over a square of floor `half` studs either side of `x`, `z`, by its hit shape, in its own
-- space: nil when none of it does. A mark there is drawn just over this, where it can be seen.
function BadgeLift.topOver(boxes: { Box }, x: number, z: number, half: number): number?
	local top: number? = nil
	for _, box in boxes do
		local over = box.min[1] < x + half and box.max[1] > x - half and box.min[3] < z + half and box.max[3] > z - half
		if over and (top == nil or box.max[2] > top) then
			top = box.max[2]
		end
	end
	return top
end

-- One of a building's models, as seen from a cell: its hit shape, the cell's middle in the model's own space, and how
-- high the model's origin is over the cell's floor.
export type Standing = { boxes: { Box }, x: number, z: number, base: number }

-- How high what stands on a cell reaches over its floor, from the building's models: only those that start on this
-- floor, below `reach`, count, so a Lift's tube and its top on another floor don't. Nil when nothing does, or when it
-- reaches higher than `most`, as a Lift's tube up to the ceiling does: no mark over it could be seen.
function BadgeLift.topOn(models: { Standing }, half: number, reach: number, most: number): number?
	local top: number? = nil
	for _, model in models do
		if model.base > -0.01 and model.base < reach then
			local over = BadgeLift.topOver(model.boxes, model.x, model.z, half)
			if over then
				top = math.max(top or 0, over + model.base)
			end
		end
	end
	return if top and top <= most then top else nil
end

return BadgeLift
