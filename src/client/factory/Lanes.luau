--!strict
-- Turns routes into places in the world.

local LanePath = require(script.Parent.LanePath)

-- Evenly spaced frames along the way across a cell. Frames face the way things are going.
export type Path = {
	frames: { CFrame },
	steps: number,
	-- Steps per lane unit.
	rate: number,
}

local Lanes = {}

-- `cell` is the middle of the cell the lane starts on, facing north.
function Lanes.path(route: LanePath.Route, cell: CFrame, length: number): Path
	local points = LanePath.points(route)
	local frames = table.create(#points)
	for i, point in points do
		frames[i] = cell
			* CFrame.lookAlong(
				Vector3.new(point.x, point.y, point.z),
				Vector3.new(point.faceX, point.faceY, point.faceZ)
			)
	end
	local steps = #points - 1
	return { frames = frames, steps = steps, rate = steps / length }
end

-- The frame at a position on a lane, in lane units.
function Lanes.at(path: Path, pos: number): CFrame
	local along = pos * path.rate
	local step = math.min(along // 1, path.steps - 1)
	return path.frames[step + 1]:Lerp(path.frames[step + 2], along - step)
end

return Lanes
