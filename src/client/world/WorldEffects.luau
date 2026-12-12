--!strict
-- Keeps the world moving: the pulse of everything tagged WorldPulse, dust in the air, and the lift's whoosh.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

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

-- Gives a pulsing part another colour to pulse from.
function WorldEffects.setPulseColor(part: BasePart, color: Color3)
	if colors[part] then
		colors[part] = color
	end
	part.Color = color
end

local function startPulses()
	local function add(instance: Instance)
		if instance:IsA("BasePart") then
			colors[instance] = instance.Color
		end
	end
	for _, instance in CollectionService:GetTagged(PULSE_TAG) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(PULSE_TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(PULSE_TAG):Connect(function(instance)
		colors[instance :: BasePart] = nil
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < PULSE_STEP then
			return
		end
		elapsed = 0
		local clock = os.clock() / PULSE_SECONDS
		for part, color in colors do
			local wave = math.sin((clock - part.Position.Y / PULSE_STUDS) * 2 * math.pi)
			if wave >= 0 then
				part.Color = color:Lerp(BRIGHT, wave * 0.6)
			else
				part.Color = color:Lerp(Color3.new(), -wave * 0.3)
			end
		end
	end)
end

-- Glowing dust around the camera. Returns a function that recolours it for a layer.
local function startDust(): (layer: number) -> ()
	local part = Instance.new("Part")
	part.Name = "Dust"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(90, 40, 90)

	local dust = Instance.new("ParticleEmitter")
	dust.LightEmission = 1
	dust.Lifetime = NumberRange.new(4, 7)
	dust.Rate = 26
	dust.Speed = NumberRange.new(0.5, 2)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	dust.Parent = part
	part.Parent = workspace

	RunService.Heartbeat:Connect(function()
		local camera = workspace.CurrentCamera
		if camera then
			part.CFrame = CFrame.new(camera.CFrame.Position)
		end
	end)
	return function(layer)
		local palette = LayerPalettes[layer]
		dust.Color = ColorSequence.new(Color3.fromHex(palette.glow), Color3.fromHex(palette.accent))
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

	if GuiService.ReducedMotionEnabled then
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
	return startDust()
end

return WorldEffects
