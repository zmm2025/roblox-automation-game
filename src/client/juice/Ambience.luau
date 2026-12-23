--!strict
-- The sound of the cave the camera is in: a bed of loops for each layer, fading into the next layer's as the camera
-- moves between them. It plays in Effects, so turning the music off keeps the cave.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Mixer = require(script.Parent.Mixer)
local SoundPlayer = require(script.Parent.SoundPlayer)
local Soundscape = require(ReplicatedStorage.Shared.content.Soundscape)
local Store = require(script.Parent.Parent.state.Store)
local Viewer = require(script.Parent.Parent.camera.Viewer)
local FrameProbe = require("../FrameProbe")

local Ambience = {}

local SETTINGS = Soundscape.ambience

type Bed = { sounds: { Sound }, volumes: { number }, loops: { Soundscape.Loop }, level: number }

-- When a loop that rests between times through may play again, by sound.
local restUntil: { [Sound]: number } = {}

local beds: { [number]: Bed } = {}
local current = 0

local function bedOf(layer: number): Bed?
	local bed = beds[layer]
	local loops = SETTINGS.layers[layer]
	if bed == nil and loops then
		local made: Bed = { sounds = {}, volumes = {}, loops = {}, level = 0 }
		for index, loop in loops do
			local sound = Instance.new("Sound")
			sound.Name = `Ambience{layer}_{index}`
			sound.SoundId = SoundPlayer.soundId(loop.asset)
			sound.PlaybackSpeed = loop.speed
			sound.Looped = loop.rest == nil
			sound.Volume = 0
			sound.SoundGroup = Mixer.group("Effects")
			sound.Parent = SoundService
			if loop.rest then
				local rest = loop.rest
				sound.Ended:Connect(function()
					restUntil[sound] = os.clock() + rest
				end)
			end
			table.insert(made.sounds, sound)
			table.insert(made.volumes, loop.volume)
			table.insert(made.loops, loop)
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
	local title = Store.opening()
	local now = os.clock()
	for layer, bed in beds do
		local target = if layer == current then 1 else 0
		local gap = target - bed.level
		bed.level = if math.abs(gap) <= step then target else bed.level + math.sign(gap) * step
		for index, sound in bed.sounds do
			local loop = bed.loops[index]
			local quiet = title and loop.notOnTitle == true
			sound.Volume = if quiet then 0 else bed.volumes[index] * bed.level * duck
			if bed.level > 0 and not quiet and not sound.Playing and now >= (restUntil[sound] or 0) then
				sound.TimePosition = if loop.rest then 0 else math.random() * 3
				sound:Play()
			elseif (bed.level == 0 or quiet) and sound.Playing then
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
	RunService.Heartbeat:Connect(FrameProbe.wrap("juice.Ambience", frame))
end

return Ambience
