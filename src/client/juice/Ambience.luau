--!strict
-- The sound of the cave the camera is in: a bed of loops for each layer, fading into the next layer's as the camera
-- moves between them. It plays in Effects, so turning the music off keeps the cave.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Mixer = require(script.Parent.Mixer)
local SoundPlayer = require(script.Parent.SoundPlayer)
local Soundscape = require(ReplicatedStorage.Shared.content.Soundscape)
local Viewer = require(script.Parent.Parent.camera.Viewer)

local Ambience = {}

local SETTINGS = Soundscape.ambience

type Bed = { sounds: { Sound }, volumes: { number }, level: number }

local beds: { [number]: Bed } = {}
local current = 0

local function bedOf(layer: number): Bed?
	local bed = beds[layer]
	local loops = SETTINGS.layers[layer]
	if bed == nil and loops then
		local made: Bed = { sounds = {}, volumes = {}, level = 0 }
		for index, loop in loops do
			local sound = Instance.new("Sound")
			sound.Name = `Ambience{layer}_{index}`
			sound.SoundId = SoundPlayer.soundId(loop.asset)
			sound.PlaybackSpeed = loop.speed
			sound.Looped = true
			sound.Volume = 0
			sound.SoundGroup = Mixer.group("Effects")
			sound.Parent = SoundService
			table.insert(made.sounds, sound)
			table.insert(made.volumes, loop.volume)
		end
		beds[layer] = made
		return made
	end
	return bed
end

local function frame(dt: number)
	-- The player's layer, like the lighting, so the cave's sound doesn't swap as the camera swings about.
	local here = Viewer.layer()
	if here and here ~= current then
		current = here
		bedOf(here)
	end
	local step = dt / SETTINGS.fadeSeconds
	local duck = Mixer.ducked()
	for layer, bed in beds do
		local target = if layer == current then 1 else 0
		local gap = target - bed.level
		bed.level = if math.abs(gap) <= step then target else bed.level + math.sign(gap) * step
		for index, sound in bed.sounds do
			sound.Volume = bed.volumes[index] * bed.level * duck
			if bed.level > 0 and not sound.Playing then
				sound.TimePosition = math.random() * 3
				sound:Play()
			elseif bed.level == 0 and sound.Playing then
				sound:Stop()
			end
		end
	end
end

-- The layer whose cave is heard, and how many loops are playing, for testing.
function Ambience.state(): (number, number)
	local count = 0
	for _, bed in beds do
		for _, sound in bed.sounds do
			if sound.Playing then
				count += 1
			end
		end
	end
	return current, count
end

function Ambience.start()
	RunService.Heartbeat:Connect(frame)
end

return Ambience
