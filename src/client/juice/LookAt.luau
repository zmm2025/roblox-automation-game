--!strict
-- A short push of the camera in towards something, following it as it moves, and back again. A click, a tap, Escape,
-- Space or a gamepad's confirm or cancel button skips it; walking and turning the camera don't (see SkipPress). A
-- wide one, for a rare find's reveal, stays further back, so that the thing has room around it. The HUD is put away
-- meanwhile (Store.hudAway), and is back once the camera is.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CameraHold = require(script.Parent.Parent.camera.CameraHold)
local Clamp = require(script.Parent.Parent.camera.Clamp)
local FindScene = require(script.Parent.Parent.camera.FindScene)
local FindShot = require(script.Parent.Parent.camera.FindShot)
local Ride = require(script.Parent.Parent.factory.Ride)
local SeeThrough = require(script.Parent.Parent.camera.SeeThrough)
local SkipPress = require(script.Parent.SkipPress)
local Store = require("../state/Store")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local LookAt = {}

-- Going in, staying, and coming back.
local IN_SECONDS = 0.5
local OUT_SECONDS = 0.45
-- How far from the thing the camera stops, at least; how much higher than it, and higher again for when something is in
-- the way lower down; and how wide it sees. Close, and wide.
type Framing = { near: number, heights: { number }, field: number }
local CLOSE: Framing = { near = 11, heights = { 6, 11, 17 }, field = 50 }
local WIDE: Framing = { near = 21, heights = { 8, 14, 22 }, field = 62 }
-- How quickly the camera follows the thing, out of 1 a frame at 60 frames a second.
local FOLLOW = 0.2
-- How long it takes to move to a better place beside the thing, when that isn't going where it was thought to.
local MOVE_SECONDS = 0.9
-- How far off its way the thing is by then, and how near a Splitter it has been and how far from it it is now.
local OFF_STUDS = 5
local FORK_STUDS, PAST_STUDS = 1.5, 2.5
-- The way ahead is worked out for this much longer than the camera stays, since a line can speed up.
local SPARE_SECONDS = 0.3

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

-- The space that everything about the thing's way is worked out in: its plot's, with heights from its floor. Off the
-- plots, where there is nothing around it, any will do.
type Space = { plotIndex: number, floor: number, isPlot: boolean }

local function spaceOf(at: Vector3): Space
	local plotIndex, floor = WorldConfig.locate(at)
	return { plotIndex = plotIndex or 1, floor = floor or 1, isPlot = plotIndex ~= nil }
end

local function toPlot(space: Space, at: Vector3): (number, number, number)
	local x, y, z = WorldConfig.worldToPlotXYZ(space.plotIndex, at)
	return x, y + (space.floor - 1) * WorldConfig.FLOOR_HEIGHT, z
end

local function toWorld(space: Space, x: number, y: number, z: number): Vector3
	local lower = (space.floor - 1) * WorldConfig.FLOOR_HEIGHT
	return Vector3.new(WorldConfig.plotToWorldXYZ(space.plotIndex, x, y - lower, z))
end

-- Where to stand for a ride: see FindShot. What's still in the way fades while it plays.
local function choose(
	space: Space,
	ride: Ride.Ride,
	framing: Framing,
	from: Vector3,
	now: FindShot.Shot?
): FindShot.Shot
	local size = (workspace.CurrentCamera :: Camera).ViewportSize
	local lens: FindShot.Framing = {
		near = framing.near,
		heights = framing.heights,
		view = math.tan(math.rad(framing.field) / 2),
		shape = if size.Y > 0 then size.X / size.Y else 16 / 9,
	}
	local scene: FindShot.Scene = { buildings = {}, loose = {} }
	if space.isPlot then
		local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, point in ride.points do
			local at = toWorld(space, point.x, point.y, point.z)
			low, high = low:Min(at), high:Max(at)
		end
		local character = Players.LocalPlayer.Character
		scene = FindScene.around(
			space.plotIndex,
			space.floor,
			(low + high) / 2,
			(high - low).Magnitude / 2 + FindShot.reach(lens),
			if character then { character } else {}
		)
	end
	local x, y, z = toPlot(space, from)
	local room = if space.isPlot then Clamp.room(1) else nil
	return (FindShot.choose(ride, scene, room, lens, { x = x, y = y, z = z }, now))
end

-- Whether the thing has gone another way than was thought: it has come out of a Splitter, or it is well off its way.
local function hasTurned(ride: Ride.Ride, x: number, y: number, z: number, atFork: boolean): (boolean, boolean)
	for _, fork in ride.forks do
		local far = math.abs(fork.x - x) + math.abs(fork.z - z)
		if far < FORK_STUDS then
			return false, true
		elseif atFork and far < PAST_STUDS then
			return false, true
		end
	end
	if atFork then
		return true, false
	end
	for _, point in ride.points do
		if (point.x - x) ^ 2 + (point.y - y) ^ 2 + (point.z - z) ^ 2 < OFF_STUDS ^ 2 then
			return false, false
		end
	end
	return true, false
end

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Which way a camera faces: its turn about the vertical, and how far up it looks.
local function facing(frame: CFrame): (number, number)
	local right = frame.RightVector
	return math.atan2(-right.Z, right.X), math.asin(math.clamp(frame.LookVector.Y, -1, 1))
end

function LookAt.isPlaying(): boolean
	return playing
end

-- Ends the one that's playing early.
function LookAt.skip()
	skipped = true
end

-- Pushes in towards wherever `follow` says, for `seconds` all told. `follow` returns nil once it's gone, and the camera
-- stays on where it was last. `wide` stays further back, and `onBack` is called as the camera starts to come back.
-- `ahead` says where the thing goes in the next so many seconds, or nil when that isn't known: the camera stands where it
-- sees all of that well, and stops going along once the thing is about to go in somewhere. Returns at once; does nothing
-- if one is playing already.
function LookAt.play(
	follow: () -> Vector3?,
	seconds: number,
	wide: boolean?,
	onBack: (() -> ())?,
	ahead: ((seconds: number) -> Ride.Ride?)?
)
	local camera = workspace.CurrentCamera
	local first = follow()
	if playing or camera == nil or first == nil then
		return
	end
	playing = true
	skipped = false
	local fieldBefore = CameraHold.field()
	local from = camera.CFrame
	local fromYaw, fromPitch = facing(from)
	-- How far round the camera has to turn. It keeps to one way round: the shorter way can change while it turns, when
	-- it's about half a turn.
	local turning: number? = nil
	local target = first
	local smoothTarget = first
	local framing = if wide then WIDE else CLOSE
	local space = spaceOf(first)
	local x, y, z = toPlot(space, first)
	local function rideFor(left: number): Ride.Ride?
		return if ahead and space.isPlot then ahead(left + SPARE_SECONDS) else nil
	end
	local ride: Ride.Ride = rideFor(seconds) or { points = { { x = x, y = y, z = z } }, ends = {}, forks = {} }
	local shot = choose(space, ride, framing, from.Position, nil)
	-- The shot before that one, while the camera moves over to it.
	local shotBefore, shotAt = shot, -math.huge
	local atFork = false
	-- What the camera goes along with.
	local alongX, alongY, alongZ = FindShot.anchor(ride, x, y, z)
	-- The Look button is there in Build mode too, which goes on afterwards.
	local wasBuilding = Store.buildActive()
	local startedAt = os.clock()
	local hold = math.max(seconds - IN_SECONDS - OUT_SECONDS, 0.2)
	-- When it began to come back.
	local leaving: number? = nil

	-- Touches that began off the HUD's buttons and the thumbstick: where and when, to tell a tap from a drag.
	local touches: { [InputObject]: { at: Vector3, since: number } } = {}
	local began = UserInputService.InputBegan:Connect(function(input: InputObject, isTaken: boolean)
		if input.UserInputType == Enum.UserInputType.Touch then
			if not isTaken then
				touches[input] = { at = input.Position, since = os.clock() }
			end
		elseif SkipPress.onBegin(input.UserInputType.Name, input.KeyCode.Name) then
			-- Typing in the chat is not a press of Space.
			if not (isTaken and input.KeyCode == Enum.KeyCode.Space) then
				skipped = true
			end
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		local touch = touches[input]
		if touch then
			touches[input] = nil
			if SkipPress.isTap((input.Position - touch.at).Magnitude, os.clock() - touch.since) then
				skipped = true
			end
		end
	end)

	-- If the character goes, so does this.
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local died = if humanoid then humanoid.Died:Once(LookAt.skip) else nil

	CameraHold.take("look")
	Store.looking("there")
	local function finish()
		began:Disconnect()
		ended:Disconnect()
		if died then
			died:Disconnect()
		end
		RunService:UnbindFromRenderStep("DeepbeltLookAt")
		fadeCharacter(0)
		SeeThrough.aim(nil)
		CameraHold.give("look")
		Store.looking(nil)
		playing = false
	end

	RunService:BindToRenderStep(
		"DeepbeltLookAt",
		Enum.RenderPriority.Camera.Value + 1,
		FrameProbe.wrap("juice.LookAt", function(dt: number)
			local now = os.clock() - startedAt
			local seen = follow()
			if seen then
				target = seen
			end
			local nearer = 1 - (1 - FOLLOW) ^ (dt * 60)
			smoothTarget = smoothTarget:Lerp(target, nearer)

			local atX, atY, atZ = toPlot(space, target)
			local moved = smooth((now - shotAt) / MOVE_SECONDS)
			local turn = FindShot.turnBetween(shotBefore.angle, shot.angle)
			local beside: FindShot.Shot = {
				angle = shotBefore.angle + turn * moved,
				near = shotBefore.near + (shot.near - shotBefore.near) * moved,
				above = shotBefore.above + (shot.above - shotBefore.above) * moved,
			}
			local hasLeft
			hasLeft, atFork = hasTurned(ride, atX, atY, atZ, atFork)
			if hasLeft and leaving == nil and moved >= 1 then
				local newRide = rideFor(seconds - now)
				if newRide then
					ride = newRide
					shotBefore, shotAt = beside, now
					shot = choose(space, ride, framing, camera.CFrame.Position, beside)
				end
			elseif hasLeft then
				-- It is still moving over from the last time, and looks again after that.
				atFork = true
			end

			-- Where the camera looks from, close in. It turns to the thing even where it no longer goes along with it.
			local goX, goY, goZ = FindShot.anchor(ride, atX, atY, atZ)
			alongX += (goX - alongX) * nearer
			alongY += (goY - alongY) * nearer
			alongZ += (goZ - alongZ) * nearer
			local eyeX = alongX + math.sin(beside.angle) * beside.near
			local eyeY = alongY + beside.above
			local eyeZ = alongZ + math.cos(beside.angle) * beside.near
			if space.isPlot then
				eyeX, eyeY, eyeZ = FindShot.hold(Clamp.room(1), eyeX, eyeY, eyeZ)
			end
			local close = CFrame.lookAt(toWorld(space, eyeX, eyeY, eyeZ), smoothTarget)

			-- What the player opens meanwhile, with a key or a gamepad, is what they want to see: it has the HUD at once.
			local opened = Store.screen() ~= nil
				or (Store.buildActive() and not wasBuilding)
				or Store.cinematic() ~= nil
			if leaving == nil and (skipped or opened or now >= IN_SECONDS + hold) then
				leaving = now
				Store.looking("back")
				if onBack then
					onBack()
				end
			end
			if opened then
				Store.looking(nil)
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
			local yaw, pitch = facing(close)
			local round = FindShot.turnBetween(turning or 0, yaw - fromYaw) + (turning or 0)
			turning = round
			camera.CFrame = CFrame.new(from.Position:Lerp(close.Position, amount))
				* CFrame.Angles(0, fromYaw + round * amount, 0)
				* CFrame.Angles(fromPitch + (pitch - fromPitch) * amount, 0, 0)
			SeeThrough.aim(if amount > 0.05 then smoothTarget else nil)
			camera.FieldOfView = fieldBefore + (framing.field - fieldBefore) * amount
			fadeCharacter(math.min(amount * 1.5, 1))
		end)
	)
end

return LookAt
