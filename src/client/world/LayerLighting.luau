--!strict
-- Lights the cave for the layer the player is in, fading between layers. It goes by the player, not the camera, which
-- swings up into the layer above as it turns and zooms: going by the camera made the whole cave's light cross-fade back
-- and forth as the player looked around. In a camera shot it's the camera (see camera/Viewer).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local Viewer = require(script.Parent.Parent.camera.Viewer)
local FrameProbe = require("../FrameProbe")

local LayerLighting = {}

local FADE = TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local INSTANT = TweenInfo.new(0)

local function effect<T>(className: string): T
	local instance = Instance.new(className :: any)
	instance.Name = `Layer{className}`
	instance.Parent = Lighting
	return instance :: any
end

-- `onLayer` runs with the layer at the start and whenever it changes.
function LayerLighting.start(onLayer: ((layer: number) -> ())?)
	local atmosphere: Atmosphere = effect("Atmosphere")
	local bloom: BloomEffect = effect("BloomEffect")
	local grade: ColorCorrectionEffect = effect("ColorCorrectionEffect")
	bloom.Size = 24
	bloom.Threshold = 1
	atmosphere.Offset = 0
	atmosphere.Glare = 0
	atmosphere.Haze = 1

	local current = 0
	local function show(layer: number)
		local info = if current == 0 then INSTANT else FADE
		current = layer
		local preset = LayerPalettes[layer].lighting
		TweenService:Create(Lighting, info, {
			Ambient = Color3.fromHex(preset.ambient),
			OutdoorAmbient = Color3.fromHex(preset.outdoorAmbient),
			Brightness = preset.brightness,
			ExposureCompensation = preset.exposure,
		}):Play()
		TweenService:Create(atmosphere, info, {
			Color = Color3.fromHex(preset.haze),
			Decay = Color3.fromHex(preset.hazeDecay),
			Density = preset.hazeDensity,
		}):Play()
		TweenService:Create(grade, info, {
			TintColor = Color3.fromHex(preset.tint),
			Saturation = preset.saturation,
			Contrast = preset.contrast,
		}):Play()
		TweenService:Create(bloom, info, { Intensity = preset.bloom }):Play()
		if onLayer then
			onLayer(layer)
		end
	end

	RunService.Heartbeat:Connect(FrameProbe.wrap("world.LayerLighting", function()
		local layer = Viewer.layer()
		if layer and layer ~= current then
			show(layer)
		end
	end))
end

return LayerLighting
