--!strict
-- Plays the sound of everything in Cues and FactoryView.cue: see content/Sounds. Nothing else in the game plays any.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Cues = require("../play/Cues")
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Sounds = require(ReplicatedStorage.Shared.content.Sounds)

local SoundPlayer = {}

local GROUPS = { "Music", "Effects", "Machines" }
-- The most of one cue at once.
local MOST_VOICES = 4
local VOICE_SECONDS = 0.5
-- Either side of a sound's own pitch.
local PITCH = 0.06
-- One note, and how long until a sound that climbs starts again from the bottom.
local NOTE = 2 ^ (1 / 12)
local CLIMB_NOTES = 14
local CLIMB_SECONDS = 1.2
local LONGEST_SECONDS = 5
-- How far off something in the world can be heard.
local REACH_STUDS = 130

type Voice = { at: number, notes: number, recent: { number } }

local groups: { [string]: SoundGroup } = {}
local voices: { [string]: Voice } = {}
local silent: { [string]: boolean } = {}

local function playLayer(layer: Sounds.Layer, group: SoundGroup, pitch: number, parent: Instance)
	local sound = Instance.new("Sound")
	sound.SoundId = layer.id
	sound.Volume = layer.volume
	sound.PlaybackSpeed = layer.speed * pitch
	sound.SoundGroup = group
	sound.RollOffMaxDistance = REACH_STUDS
	sound.RollOffMinDistance = 24
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, layer.length or LONGEST_SECONDS)
end

-- Where a sound comes from: a place in the world, or everywhere.
local function sourceAt(position: Vector3?): Instance
	local camera = workspace.CurrentCamera
	if position == nil or camera == nil then
		return SoundService
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "Sound"
	attachment.Position = position
	attachment.Parent = workspace.Terrain
	Debris:AddItem(attachment, LONGEST_SECONDS)
	return attachment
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
	local parent = sourceAt(position)
	for _, layer in sound.layers do
		if layer.delay and layer.delay > 0 then
			task.delay(layer.delay, playLayer, layer, groups[sound.group], pitch, parent)
		else
			playLayer(layer, groups[sound.group], pitch, parent)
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

function SoundPlayer.start()
	for _, name in GROUPS do
		local group = Instance.new("SoundGroup")
		group.Name = name
		group.Parent = SoundService
		groups[name] = group
	end
	Cues.played:Connect(SoundPlayer.play)
	FactoryView.cue:Connect(SoundPlayer.play)
end

return SoundPlayer
