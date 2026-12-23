--!strict
-- Shakes the camera. Does nothing for players who have asked for less motion.

local RunService = game:GetService("RunService")
local Comfort = require("../state/Comfort")
local FrameProbe = require("../FrameProbe")

local Shake = {}

-- How much of a shake is gone each second.
local CALM = 1.9
-- The most it turns and moves the camera.
local MOST_RADIANS = math.rad(2.6)
local MOST_STUDS = 0.55
local SPEED = 24

local strength = 0
-- A rumble that goes on for a while.
local rumble = 0
-- The camera as it was before it was last shaken, and after.
local before: CFrame? = nil
local after: CFrame? = nil

local function noise(clock: number, seed: number): number
	return math.clamp(math.noise(clock * SPEED, seed) * 2, -1, 1)
end

local function frame(dt: number)
	strength = math.max(strength - CALM * dt, 0)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	-- Whatever moves the camera usually has by now. If not, it still has the last shake on it.
	if before and camera.CFrame == after then
		camera.CFrame = before
	end
	before, after = nil, nil
	local amount = math.max(strength, rumble) ^ 2
	if amount <= 0.0005 or Comfort.still() then
		return
	end
	local clock = os.clock()
	before = camera.CFrame
	camera.CFrame *= CFrame.new(noise(clock, 1) * MOST_STUDS * amount, noise(clock, 2) * MOST_STUDS * amount, 0) * CFrame.Angles(
		noise(clock, 3) * MOST_RADIANS * amount,
		noise(clock, 4) * MOST_RADIANS * amount,
		noise(clock, 5) * MOST_RADIANS * amount * 0.6
	)
	after = camera.CFrame
end

-- Shakes the camera: 0.2 is a nudge, and 1 is as much as it gets. Less, or none, at a lower Visual FX level.
function Shake.add(amount: number)
	strength = math.min(math.max(strength, amount * Comfort.shake()), 1)
end

-- Keeps the camera rumbling, until it's set to 0.
function Shake.setRumble(amount: number)
	rumble = math.clamp(amount * Comfort.shake(), 0, 1)
end

function Shake.start()
	-- After everything that moves the camera.
	RunService:BindToRenderStep(
		"DeepbeltShake",
		Enum.RenderPriority.Camera.Value + 10,
		FrameProbe.wrap("juice.Shake", frame)
	)
end

return Shake
