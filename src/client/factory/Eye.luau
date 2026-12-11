--!strict
-- Where the player is looking from.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- How far the camera goes before what is near it is worked out again.
local STEP_STUDS = 4
-- Added around the screen, for the camera turning.
local MARGIN = math.rad(8)

-- Moving parts costs the most of anything here, so one that is far away or slow is moved less often: whenever it would
-- have gone this far across the screen, in radians.
local STEP_RADIANS = 0.0045
local MOST_FRAMES = 5
-- One that can't be seen still has to be about where it should when the camera turns.
local UNSEEN_FRAMES = 6
-- Nearer than this, part of something could be on screen when its middle isn't.
local NEAR_STUDS = 12

local frameSeconds = 1 / 60

local Eye = {
	position = Vector3.zero,
	look = -Vector3.zAxis,
	floor = 1,
	-- The cosine of the widest angle from the look vector that could be on the screen.
	cone = 0,
	-- Goes up when the camera has moved enough to matter.
	epoch = 1,
}

-- How many frames apart to move something that goes so many studs a second.
function Eye.framesBetween(position: Vector3, speed: number): number
	local from = position - Eye.position
	local studs = from.Magnitude
	if studs > NEAR_STUDS and from:Dot(Eye.look) < Eye.cone * studs then
		return UNSEEN_FRAMES
	end
	return math.clamp(STEP_RADIANS * studs // (speed * frameSeconds + 0.001), 1, MOST_FRAMES)
end

function Eye.update(dt: number)
	frameSeconds += (math.min(dt, 0.1) - frameSeconds) * 0.05
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local position = camera.CFrame.Position
	local size = camera.ViewportSize
	local corner = math.atan(math.tan(math.rad(camera.FieldOfView / 2)) * math.sqrt(1 + (size.X / size.Y) ^ 2))
	Eye.look = camera.CFrame.LookVector
	Eye.cone = math.cos(math.min(corner + MARGIN, math.pi))
	local floor = WorldConfig.layerOfY(position.Y)
	if floor ~= Eye.floor or (position - Eye.position).Magnitude > STEP_STUDS then
		Eye.position = position
		Eye.floor = floor
		Eye.epoch += 1
	end
end

return Eye
