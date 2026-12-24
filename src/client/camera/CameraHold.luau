--!strict
-- Who has the player's camera, for whatever takes it from them for a while: a drag in build mode, a look at a find, a
-- cinematic. Each may begin while another has it, so it goes back to the player only when nobody has it any more, seeing
-- as wide as it did before the first of them.
--   CameraHold.take("finale")
--   CameraHold.give("finale")

local CameraHold = {}

export type Holder = "drag" | "look" | "breakthrough" | "finale"

local holders: { [Holder]: boolean } = {}
-- How wide it saw before anything moved it. Nil when nothing has. A drag only holds it still, so it has no say: one can
-- begin while the view is still narrowing after a lift ride.
local fieldBefore: number? = nil

-- The player's own field of view, whatever someone who has the camera has made of it.
function CameraHold.field(): number
	return fieldBefore or workspace.CurrentCamera.FieldOfView
end

function CameraHold.take(by: Holder)
	if by ~= "drag" then
		fieldBefore = CameraHold.field()
	end
	holders[by] = true
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
end

-- Does nothing when it was given back already.
function CameraHold.give(by: Holder)
	if not holders[by] then
		return
	end
	holders[by] = nil
	if by ~= "drag" then
		workspace.CurrentCamera.FieldOfView = CameraHold.field()
	end
	if next(holders) == nil then
		fieldBefore = nil
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end

return CameraHold
