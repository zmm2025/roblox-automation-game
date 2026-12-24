--!strict
-- The time in a camera scene, in seconds since it began. In a Studio playtest, setting the SceneHold attribute on
-- `workspace` to a number stops the scene at that second until the attribute changes, so that a capture can be taken of
-- the same moment every time. Things the scene has set off, such as a Star Beacon growing, go on by themselves.

local RunService = game:GetService("RunService")

local HOLD = "SceneHold"

local SceneClock = {}

function SceneClock.new(): () -> number
	local startedAt = os.clock()
	if not RunService:IsStudio() then
		return function()
			return os.clock() - startedAt
		end
	end
	return function()
		local now = os.clock() - startedAt
		local hold: any = workspace:GetAttribute(HOLD)
		if type(hold) == "number" and now > hold then
			-- The time spent held never counts.
			startedAt += now - hold
			return hold
		end
		return now
	end
end

return SceneClock
