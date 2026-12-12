--!strict
-- A short push of the camera in towards something, following it as it moves, and back again. Any press skips it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LookAt = {}

-- Going in, staying, and coming back.
local IN_SECONDS = 0.5
local OUT_SECONDS = 0.45
-- How far from the thing the camera stops, and how much higher than it.
local NEAR_STUDS = 11
local ABOVE_STUDS = 6
-- Narrower, for a closer look.
local FIELD_OF_VIEW = 50
-- How quickly the camera follows the thing, out of 1 a frame at 60 frames a second.
local FOLLOW = 0.2

local SKIPS: { [Enum.UserInputType]: boolean } = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.Touch] = true,
	[Enum.UserInputType.Keyboard] = true,
	[Enum.UserInputType.Gamepad1] = true,
}

local playing = false
local skipped = false

-- Fades the player's own character, which is often between the camera and the thing, by `amount` from 0 to 1.
local function fadeCharacter(amount: number)
	local character = Players.LocalPlayer.Character
	if character == nil then
		return
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") or part:IsA("Decal") then
			part.LocalTransparencyModifier = amount
		end
	end
end

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

function LookAt.isPlaying(): boolean
	return playing
end

-- Ends the one that's playing early.
function LookAt.skip()
	skipped = true
end

-- Pushes in towards wherever `follow` says, for `seconds` all told. `follow` returns nil once it's gone, and the camera
-- stays on where it was last. Returns at once; does nothing if one is playing already.
function LookAt.play(follow: () -> Vector3?, seconds: number)
	local camera = workspace.CurrentCamera
	local first = follow()
	if playing or camera == nil or first == nil then
		return
	end
	playing = true
	skipped = false
	local typeBefore, fieldBefore = camera.CameraType, camera.FieldOfView
	local from = camera.CFrame
	local target = first
	local smoothTarget = first
	local startedAt = os.clock()
	local hold = math.max(seconds - IN_SECONDS - OUT_SECONDS, 0.2)
	-- When it began to come back.
	local leaving: number? = nil

	local skip = UserInputService.InputBegan:Connect(function(input: InputObject)
		if SKIPS[input.UserInputType] and input.KeyCode ~= Enum.KeyCode.Thumbstick1 then
			skipped = true
		end
	end)

	camera.CameraType = Enum.CameraType.Scriptable
	local function finish()
		skip:Disconnect()
		RunService:UnbindFromRenderStep("DeepbeltLookAt")
		camera.FieldOfView = fieldBefore
		fadeCharacter(0)
		camera.CameraType = if typeBefore == Enum.CameraType.Scriptable then Enum.CameraType.Custom else typeBefore
		playing = false
	end

	RunService:BindToRenderStep("DeepbeltLookAt", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local now = os.clock() - startedAt
		local seen = follow()
		if seen then
			target = seen
		end
		smoothTarget = smoothTarget:Lerp(target, 1 - (1 - FOLLOW) ^ (dt * 60))

		-- Where the camera looks from, close in: on the way from where it was, a little above.
		local away = from.Position - smoothTarget
		local flat = Vector3.new(away.X, 0, away.Z)
		local direction = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
		local close = CFrame.lookAt(smoothTarget + direction * NEAR_STUDS + Vector3.yAxis * ABOVE_STUDS, smoothTarget)

		if leaving == nil and (skipped or now >= IN_SECONDS + hold) then
			leaving = now
		end
		local amount: number
		if leaving then
			local t = (now - leaving) / OUT_SECONDS
			if t >= 1 then
				camera.CFrame = from
				finish()
				return
			end
			-- Comes back from as far in as it got.
			local reached = smooth(leaving / IN_SECONDS)
			amount = reached * (1 - smooth(t))
		else
			amount = smooth(now / IN_SECONDS)
		end
		camera.CFrame = from:Lerp(close, amount)
		camera.FieldOfView = fieldBefore + (FIELD_OF_VIEW - fieldBefore) * amount
		fadeCharacter(math.min(amount * 1.5, 1))
	end)

	-- If the character goes, so does this.
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(LookAt.skip)
	end
end

return LookAt
