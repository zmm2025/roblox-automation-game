--!strict
-- What a line from one point to another goes through.

local Sight = {}

-- Whether a line comes within a distance of a point.
function Sight.nears(point: Vector3, distance: number, from: Vector3, to: Vector3): boolean
	local way = to - from
	local length = way:Dot(way)
	local along = if length > 0 then math.clamp((point - from):Dot(way) / length, 0, 1) else 0
	return (from + way * along - point).Magnitude <= distance
end

-- Whether a line goes through a box, or within `margin` of one.
function Sight.meets(frame: CFrame, size: Vector3, from: Vector3, to: Vector3, margin: number): boolean
	local start = frame:PointToObjectSpace(from)
	local way = frame:PointToObjectSpace(to) - start
	local half = size / 2 + Vector3.one * margin
	local enter, leave = 0, 1
	local function clip(at: number, step: number, reach: number)
		if math.abs(step) < 1e-6 then
			if math.abs(at) > reach then
				leave = -1
			end
			return
		end
		local a, b = (-reach - at) / step, (reach - at) / step
		enter = math.max(enter, math.min(a, b))
		leave = math.min(leave, math.max(a, b))
	end
	clip(start.X, way.X, half.X)
	clip(start.Y, way.Y, half.Y)
	clip(start.Z, way.Z, half.Z)
	return enter <= leave
end

return Sight
