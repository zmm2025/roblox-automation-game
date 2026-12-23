--!strict
-- Whether something could be on the screen, for skipping work on what can't be seen. No Roblox APIs, so the tests run
-- it under Lune.

local InView = {}

-- Whether anything within `radius` studs of a point could be on the screen. `along` is how far the point is in front of
-- the camera (its offset from the camera dotted with the look vector), `studs` how far it is from the camera, and
-- `cone` the cosine of the widest angle from the look vector that can be seen (Eye.cone, which has a margin for the
-- camera turning). It says no only when all of it is outside that angle.
function InView.could(along: number, studs: number, radius: number, cone: number): boolean
	if studs <= radius then
		return true
	end
	local angle = math.acos(math.clamp(along / studs, -1, 1))
	return angle <= math.acos(math.clamp(cone, -1, 1)) + math.asin(radius / studs)
end

return InView
