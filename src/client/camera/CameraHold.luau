--!strict
-- Who has the player's camera, for whatever takes it from them for a while: a drag in build mode, a look at a find, a
-- cinematic. Each may begin while another has it, so the last to take it is the only one that gives it back.
--   CameraHold.take("finale")
--   CameraHold.give("finale")

local CameraHold = {}

export type Holder = "drag" | "look" | "breakthrough" | "finale"

local holder: Holder? = nil

-- Takes the camera, from whoever has it.
function CameraHold.take(by: Holder)
	holder = by
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
end

-- Gives the camera back to the player. Does nothing when something else has taken it since, or it was given back
-- already.
function CameraHold.give(by: Holder)
	if holder == by then
		holder = nil
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end

return CameraHold
