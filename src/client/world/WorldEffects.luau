--!strict
-- Keeps the world moving: the pulse of everything tagged WorldPulse, what floats in each layer's air, and the lift's
-- whoosh.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Comfort = require("../state/Comfort")
local Eye = require("../factory/Eye")
local InView = require("./InView")
local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local FrameProbe = require("../FrameProbe")

local WorldEffects = {}

local PULSE_TAG = "WorldPulse"
local PULSE_SECONDS = 1.6
-- How much of a pulse there is between two heights, so it reads as energy running up.
local PULSE_STUDS = 60
local PULSE_STEP = 1 / 20
-- What a pulse brightens towards. Full white would bloom too much.
local BRIGHT = Color3.new():Lerp(Color3.new(1, 1, 1), Visuals.glowBrightness)

-- The colour each pulsing part was built with, or has been given since.
local colors: { [BasePart]: Color3 } = {}
-- Where each pulsing part is and how far it reaches from there, for telling whether it could be on screen. They are
-- the floors and walls of the world, so they stay put, but for a Core that grows: that gives its parts a new colour
-- too, which looks at them again. The slack covers a part that bobs or turns.
type Shape = { position: Vector3, radius: number }
local shapes: { [BasePart]: Shape } = {}
local SLACK_STUDS = 4
-- After the camera jumps or turns this far between two steps, as it does when it cuts to another view, every part is
-- given its colour once, so that nothing shows the colour it had when it was last on screen.
local JUMP_STUDS = 16
local TURN_COSINE = math.cos(math.rad(8))

local function shapeOf(part: BasePart): Shape
	return { position = part.Position, radius = part.Size.Magnitude / 2 + SLACK_STUDS }
end

-- Gives a pulsing part another colour to pulse from.
function WorldEffects.setPulseColor(part: BasePart, color: Color3)
	if colors[part] then
		colors[part] = color
		shapes[part] = shapeOf(part)
	end
	part.Color = color
end

local function startPulses()
	local function add(instance: Instance)
		if instance:IsA("BasePart") then
			colors[instance] = instance.Color
			shapes[instance] = shapeOf(instance)
		end
	end
	for _, instance in CollectionService:GetTagged(PULSE_TAG) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(PULSE_TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(PULSE_TAG):Connect(function(instance)
		colors[instance :: BasePart] = nil
		shapes[instance :: BasePart] = nil
	end)

	local elapsed = 0
	local lastEye, lastLook = Vector3.zero, Vector3.zero
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.WorldEffects", function(dt)
		elapsed += dt
		if elapsed < PULSE_STEP then
			return
		end
		elapsed = 0
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Eye.position
		local look = Eye.look
		local everything = (eye - lastEye).Magnitude > JUMP_STUDS or look:Dot(lastLook) < TURN_COSINE
		lastEye, lastLook = eye, look
		local clock = os.clock() / PULSE_SECONDS
		for part, color in colors do
			-- One that can't be on screen keeps its colour until it could be. Its colour depends only on the time, so it
			-- is right again from the next step on.
			local shape = shapes[part]
			local from = shape.position - eye
			if not everything and not InView.could(from:Dot(look), from.Magnitude, shape.radius, Eye.cone) then
				continue
			end
			local wave = math.sin((clock - shape.position.Y / PULSE_STUDS) * 2 * math.pi)
			if wave >= 0 then
				part.Color = color:Lerp(BRIGHT, wave * 0.6)
			else
				part.Color = color:Lerp(Color3.new(), -wave * 0.3)
			end
		end
	end))
end

-- What floats in the air around the camera: dust in the mine, spores in the hollow, glints in the rift, embers in the
-- furnace, sparks in the vault and stars in the core. Returns a function that sets it for a layer.
local function startAir(): (layer: number) -> ()
	local part = Instance.new("Part")
	part.Name = "Air"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(90, 40, 90)

	local air = Instance.new("ParticleEmitter")
	air.LightEmission = 1
	air.SpreadAngle = Vector2.new(180, 180)
	air.Parent = part
	part.Parent = workspace

	RunService.Heartbeat:Connect(FrameProbe.wrap("world.WorldEffects", function()
		local camera = workspace.CurrentCamera
		if camera then
			part.CFrame = CFrame.new(camera.CFrame.Position)
		end
	end))
	return function(layer)
		local look = LayerPalettes[layer].air
		air.Color = ColorSequence.new(Color3.fromHex(look.from), Color3.fromHex(look.to))
		air.Rate = look.rate
		air.Lifetime = NumberRange.new(look.life[1], look.life[2])
		air.Speed = NumberRange.new(look.speed[1], look.speed[2])
		air.Acceleration = Vector3.new(0, look.rise, 0)
		air.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, look.size),
			NumberSequenceKeypoint.new(1, 0),
		})
		air.Orientation = if look.streak > 0
			then Enum.ParticleOrientation.VelocityParallel
			else Enum.ParticleOrientation.FacingCamera
		air.Squash = NumberSequence.new(-look.streak)
		air.RotSpeed = NumberRange.new(-look.turn, look.turn)
		air.Rotation = NumberRange.new(0, if look.turn > 0 then 360 else 0)
	end
end

-- A short rush of speed when the lift takes the player somewhere.
local function whoosh(floor: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local flash = Instance.new("ColorCorrectionEffect")
	flash.Brightness = 0.3
	flash.TintColor = Color3.fromHex(LayerPalettes[floor].glow):Lerp(Color3.new(1, 1, 1), 0.5)
	flash.Parent = Lighting
	local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fade = TweenService:Create(flash, info, { Brightness = 0, TintColor = Color3.new(1, 1, 1) })
	fade.Completed:Once(function()
		flash:Destroy()
	end)
	fade:Play()

	if Comfort.still() then
		return
	end
	camera.FieldOfView = 100
	TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		FieldOfView = 70,
	}):Play()
end

-- Returns a function to call with the layer whenever it changes.
function WorldEffects.start(liftRode: RemoteEvent): (layer: number) -> ()
	startPulses()
	liftRode.OnClientEvent:Connect(whoosh)
	return startAir()
end

return WorldEffects
