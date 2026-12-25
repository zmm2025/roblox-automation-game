--!strict
-- A short push of the camera in towards something, following it as it moves, and back again. A click, a tap, Escape,
-- Space or a gamepad's confirm or cancel button skips it; walking and turning the camera don't (see SkipPress). A
-- wide one, for a rare find's reveal, stays further back, so that the thing has room around it and nothing big beside
-- it, such as the Core, fills the shot. The HUD is put away meanwhile (Store.hudAway), and is back once the camera is.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CameraHold = require(script.Parent.Parent.camera.CameraHold)
local Clearing = require(script.Parent.Parent.camera.Clearing)
local SeeThrough = require(script.Parent.Parent.camera.SeeThrough)
local SkipPress = require(script.Parent.SkipPress)
local ShotChoice = require(script.Parent.Parent.camera.ShotChoice)
local Store = require("../state/Store")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local LookAt = {}

-- Going in, staying, and coming back.
local IN_SECONDS = 0.5
local OUT_SECONDS = 0.45
-- How far from the thing the camera stops, how much higher than it, and higher again for when a machine is in the way
-- lower down; and how wide it sees. Close, and wide.
type Framing = { near: number, above: number, high: number, field: number }
local CLOSE: Framing = { near = 11, above = 6, high = 11, field = 50 }
local WIDE: Framing = { near = 21, above = 8, high = 14, field = 62 }
-- Turns tried, in degrees, to find a side with nothing in the way: from where the camera was first.
local TURNS = { 0, 45, -45, 90, -90, 135, -135, 180 }
-- How far from the thing a ray starts, to miss the thing and its glow.
local SKIP_STUDS = 3
-- Buildings can't be hit by rays, so their parts are looked at one by one: those no bigger than this can't hide much,
-- and a line passing this close to one counts as going through it.
local SMALL_STUDS = 2.2
local MARGIN_STUDS = 0.6
-- How quickly the camera follows the thing, out of 1 a frame at 60 frames a second.
local FOLLOW = 0.2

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

-- The parts of the buildings around `target`, which rays go straight through.
local function buildingParts(target: Vector3, reach: number): { BasePart }
	local found: { BasePart } = {}
	local plotIndex, floor = WorldConfig.locate(target)
	local factories = workspace:FindFirstChild("Factories")
	local plot = factories and plotIndex and factories:FindFirstChild(`Plot{plotIndex}`)
	local level = plot and floor and plot:FindFirstChild(`Floor{floor}`)
	if level == nil then
		return found
	end
	for _, part in level:GetDescendants() do
		if
			part:IsA("BasePart")
			and part.Transparency < 0.9
			and math.max(part.Size.X, part.Size.Y, part.Size.Z) > SMALL_STUDS
			and (part.Position - target).Magnitude < reach + part.Size.Magnitude / 2
		then
			table.insert(found, part)
		end
	end
	return found
end

-- Which way to look from, flat, and how high: the side the camera was on if nothing is in the way, or else the nearest
-- side that's clear, or else the one with the least in the way (see Clearing). What's still in the way fades while it
-- plays.
local function chooseSide(target: Vector3, from: Vector3, framing: Framing): (Vector3, number)
	local away = from - target
	local flat = Vector3.new(away.X, 0, away.Z)
	local base = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local character = Players.LocalPlayer.Character
	local skip: { Instance } = if character then { character } else {}
	params.FilterDescendantsInstances = skip
	local reach = framing.near + framing.high
	-- Buildings can't be hit by rays, and the Core's intake can be around the thing, which a ray from inside misses.
	local parts = buildingParts(target, reach)
	for _, part in Clearing.nearParts(target, reach, SMALL_STUDS, skip) do
		table.insert(parts, part)
	end
	local sides: { { direction: Vector3, above: number } } = {}
	local counts: { number } = {}
	for _, above in { framing.above, framing.high } do
		for _, turn in TURNS do
			local direction = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(base)
			local eye = target + direction * framing.near + Vector3.yAxis * above
			local count = Clearing.count(target, { eye }, params, parts, MARGIN_STUDS, SKIP_STUDS)
			table.insert(sides, { direction = direction, above = above })
			table.insert(counts, count)
			if count == 0 then
				return direction, above
			end
		end
	end
	local side = sides[ShotChoice.pick(counts) or 1]
	return side.direction, side.above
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
-- stays on where it was last. `wide` stays further back, and `onBack` is called as the camera starts to come back.
-- Returns at once; does nothing if one is playing already.
function LookAt.play(follow: () -> Vector3?, seconds: number, wide: boolean?, onBack: (() -> ())?)
	local camera = workspace.CurrentCamera
	local first = follow()
	if playing or camera == nil or first == nil then
		return
	end
	playing = true
	skipped = false
	local fieldBefore = CameraHold.field()
	local from = camera.CFrame
	local target = first
	local smoothTarget = first
	local framing = if wide then WIDE else CLOSE
	local direction, above = chooseSide(first, from.Position, framing)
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
			smoothTarget = smoothTarget:Lerp(target, 1 - (1 - FOLLOW) ^ (dt * 60))

			-- Where the camera looks from, close in, on the side chosen at the start.
			local close = CFrame.lookAt(smoothTarget + direction * framing.near + Vector3.yAxis * above, smoothTarget)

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
			camera.CFrame = from:Lerp(close, amount)
			SeeThrough.aim(if amount > 0.05 then smoothTarget else nil)
			camera.FieldOfView = fieldBefore + (framing.field - fieldBefore) * amount
			fadeCharacter(math.min(amount * 1.5, 1))
		end)
	)
end

return LookAt
