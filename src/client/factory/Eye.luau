--!strict
-- Where the player is looking from.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- How far the camera goes before what is near it is worked out again.
local STEP_STUDS = 4

local Eye = {
	position = Vector3.zero,
	floor = 1,
	-- Goes up when the camera has moved enough to matter.
	epoch = 1,
}

function Eye.update()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local position = camera.CFrame.Position
	local floor = WorldConfig.layerOfY(position.Y)
	if floor ~= Eye.floor or (position - Eye.position).Magnitude > STEP_STUDS then
		Eye.position = position
		Eye.floor = floor
		Eye.epoch += 1
	end
end

return Eye
