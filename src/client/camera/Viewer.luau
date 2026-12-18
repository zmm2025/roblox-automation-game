--!strict
-- Where the player is looking from, for what depends on the layer they are in: the lighting, the cave's dressing and
-- the factory drawn around them. Normally that's the camera's focus, the player, rather than the camera itself, which
-- swings up into the layer above or out over the shaft as the player turns and zooms; going by the camera made the
-- lighting cross-fade back and forth as it turned. In a camera shot, such as the breakthrough ride down the shaft,
-- it's the camera.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Store = require("../state/Store")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Viewer = {}

function Viewer.point(): Vector3?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	if Store.cinematic() then
		return camera.CFrame.Position
	end
	-- Roblox's camera keeps its focus on the player, and holds it while something else has the camera for a moment,
	-- such as a drag in build mode.
	return camera.Focus.Position
end

-- The layer of the point, or nil before there is a camera.
function Viewer.layer(): number?
	local point = Viewer.point()
	return if point then WorldConfig.layerOfY(point.Y) else nil
end

return Viewer
