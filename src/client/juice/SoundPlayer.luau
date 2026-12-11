--!strict
-- Plays the sound of everything in Cues and FactoryView.cue: see content/Sounds. MachineSound, Ambience and Music play
-- the sounds that go on and on.

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Cues = require("../play/Cues")
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Mixer = require(script.Parent.Mixer)
local SoundAssets = require(ReplicatedStorage.Shared.content.SoundAssets)
local Sounds = require(ReplicatedStorage.Shared.content.Sounds)

local SoundPlayer = {}

-- The most of one cue at once.
local MOST_VOICES = 4
local VOICE_SECONDS = 0.5
-- Either side of a sound's own pitch.
local PITCH = 0.06
-- One note, and how long until a sound that climbs starts again from the bottom.
local NOTE = 2 ^ (1 / 12)
local CLIMB_NOTES = 14
local CLIMB_SECONDS = 1.2
-- How long a cut-short sound takes to fade.
local FADE = TweenInfo.new(0.12, Enum.EasingStyle.Linear)
-- How far off something in the world can be heard.
local REACH_STUDS = 130

type Voice = { at: number, notes: number, recent: { number } }

local voices: { [string]: Voice } = {}
local silent: { [string]: boolean } = {}

-- The SoundId of an asset in SoundAssets.
function SoundPlayer.soundId(asset: string): string
	return `rbxassetid://{SoundAssets[asset].id}`
end

local function playLayer(layer: Sounds.Layer, group: SoundGroup, pitch: number, parent: Instance)
	local speed = layer.speed * pitch
	local sound = Instance.new("Sound")
	sound.SoundId = SoundPlayer.soundId(layer.asset)
	sound.Volume = layer.volume
	sound.PlaybackSpeed = speed
	sound.SoundGroup = group
	sound.RollOffMaxDistance = REACH_STUDS
	sound.RollOffMinDistance = 24
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.Parent = parent
	sound:Play()
	local length = layer.length
	if length then
		task.delay(math.max(length - FADE.Time, 0), function()
			if sound.Parent then
				TweenService:Create(sound, FADE, { Volume = 0 }):Play()
			end
		end)
	end
	-- Long enough for the whole sound, whether or not it has loaded yet.
	Debris:AddItem(sound, (length or SoundAssets[layer.asset].seconds / speed) + 0.5)
end

-- Where a sound comes from: a place in the world, or everywhere.
local function sourceAt(position: Vector3?, seconds: number): Instance
	local camera = workspace.CurrentCamera
	if position == nil or camera == nil then
		return SoundService
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "Sound"
	attachment.Position = position
	attachment.Parent = workspace.Terrain
	Debris:AddItem(attachment, seconds)
	return attachment
end

-- How long a cue lasts, at its own pitch.
local function lengthOf(sound: Sounds.Sound): number
	local longest = 0
	for _, layer in sound.layers do
		local seconds = layer.length or SoundAssets[layer.asset].seconds / layer.speed
		longest = math.max(longest, (layer.delay or 0) + seconds)
	end
	return longest + 0.5
end

function SoundPlayer.play(name: string, position: Vector3?)
	local sound = Sounds[name]
	if sound == nil then
		silent[name] = true
		return
	end
	local camera = workspace.CurrentCamera
	if position and camera and (position - camera.CFrame.Position).Magnitude > REACH_STUDS then
		return
	end
	local now = os.clock()
	local voice = voices[name]
	if voice == nil then
		voice = { at = -math.huge, notes = 0, recent = {} }
		voices[name] = voice
	end
	if now - voice.at < (sound.gap or 0) then
		return
	end
	for index = #voice.recent, 1, -1 do
		if now - voice.recent[index] > VOICE_SECONDS then
			table.remove(voice.recent, index)
		end
	end
	if #voice.recent >= MOST_VOICES then
		return
	end
	voice.notes = if now - voice.at < CLIMB_SECONDS then math.min(voice.notes + 1, CLIMB_NOTES) else 0
	voice.at = now
	table.insert(voice.recent, now)

	local pitch = if sound.climbs then NOTE ^ voice.notes else 1
	if not sound.steady then
		pitch *= 1 + (math.random() * 2 - 1) * PITCH
	end
	local group = Mixer.group(sound.group)
	local parent = sourceAt(position, lengthOf(sound) / pitch)
	for _, layer in sound.layers do
		if layer.delay and layer.delay > 0 then
			task.delay(layer.delay, playLayer, layer, group, pitch, parent)
		else
			playLayer(layer, group, pitch, parent)
		end
	end
end

-- The cues that have come up with nothing to play.
function SoundPlayer.silent(): { string }
	local names = {}
	for name in silent do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- Starts loading every cue's sounds, so the first of each isn't late. Nothing waits for it.
local function preload()
	local seen: { [string]: boolean } = {}
	local sounds: { Instance } = {}
	for _, sound in Sounds do
		for _, layer in sound.layers do
			if not seen[layer.asset] then
				seen[layer.asset] = true
				local instance = Instance.new("Sound")
				instance.SoundId = SoundPlayer.soundId(layer.asset)
				table.insert(sounds, instance)
			end
		end
	end
	ContentProvider:PreloadAsync(sounds)
	for _, instance in sounds do
		instance:Destroy()
	end
end

function SoundPlayer.start()
	Mixer.start()
	Cues.played:Connect(SoundPlayer.play)
	FactoryView.cue:Connect(SoundPlayer.play)
	task.spawn(preload)
end

return SoundPlayer
