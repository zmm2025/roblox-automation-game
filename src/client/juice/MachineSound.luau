--!strict
-- The hum of a running factory: a quiet loop at each of the nearest running machines, a tick when one finishes
-- something, and one bed for the belts that gets louder the more of them run. It only reads what the factory view
-- already worked out, and keeps a few Sounds that it moves from machine to machine.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Belts = require(script.Parent.Parent.factory.Belts)
local Machines = require(script.Parent.Parent.factory.Machines)
local Mixer = require(script.Parent.Mixer)
local SoundPlayer = require(script.Parent.SoundPlayer)
local Soundscape = require(ReplicatedStorage.Shared.content.Soundscape)
local FrameProbe = require("../FrameProbe")

local MachineSound = {}

local SETTINGS = Soundscape.machines
-- How often to pick the machines to hear again.
local CHOOSE_SECONDS = 0.2
-- How far a craft's progress has to fall, out of 1,000, to count as finished.
local DONE_DROP = 200
-- Either side of a loop's own pitch, so that two of a kind don't play in step.
local DRIFT = 0.04

type Voice = {
	sound: Sound,
	attachment: Attachment,
	-- The building it's playing for, or nil while it fades out.
	building: any?,
	level: number,
	target: number,
	volume: number,
}

local voices: { Voice } = {}
local playing: { [any]: Voice } = {}
local progressOf: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local belts: Sound? = nil
local beltLevel = 0
local chosenAt = 0

local function newVoice(): Voice
	local attachment = Instance.new("Attachment")
	attachment.Name = "MachineSound"
	attachment.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = Mixer.group("Machines")
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = SETTINGS.reach
	sound.Parent = attachment
	local voice = { sound = sound, attachment = attachment, building = nil, level = 0, target = 0, volume = 0 }
	table.insert(voices, voice)
	return voice
end

-- A voice that isn't playing for anything, or the quietest one that's fading out.
local function spareVoice(): Voice?
	local best: Voice? = nil
	for _, voice in voices do
		if voice.building == nil and (best == nil or voice.level < best.level) then
			best = voice
		end
	end
	if best == nil and #voices < SETTINGS.most then
		return newVoice()
	end
	return best
end

local function startVoice(voice: Voice, building: any, loop: Soundscape.Loop)
	voice.building = building
	voice.volume = loop.volume
	voice.attachment.Position = building.centre
	local id = SoundPlayer.soundId(loop.asset)
	if voice.sound.SoundId ~= id then
		voice.sound:Stop()
		voice.sound.SoundId = id
	end
	voice.sound.PlaybackSpeed = loop.speed * (1 + (math.random() * 2 - 1) * DRIFT)
	if not voice.sound.Playing then
		voice.level = 0
		voice.sound.TimePosition = math.random() * 4
		voice.sound:Play()
	end
	playing[building] = voice
end

local function stopVoice(voice: Voice)
	if voice.building then
		playing[voice.building] = nil
		voice.building = nil
	end
	voice.target = 0
end

local function choose()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local from = camera.CFrame.Position
	local heard: { { building: any, studs: number } } = {}
	for _, building in Machines.near() do
		local machine = building.machine
		local loop = SETTINGS.loops[building.typeId]
		if machine == nil or loop == nil or building.drawn.destroyed then
			continue
		end
		local studs = (building.centre - from).Magnitude
		local working = machine.status == "Working"
		if working and studs <= SETTINGS.reach then
			table.insert(heard, { building = building, studs = studs })
		end
		local before = progressOf[building]
		progressOf[building] = machine.progress
		if before and working and machine.progress < before - DONE_DROP and playing[building] then
			SoundPlayer.play("MachineDone", building.centre)
		end
	end
	table.sort(heard, function(a, b)
		return a.studs < b.studs
	end)

	local wanted: { [any]: boolean } = {}
	for index = 1, math.min(#heard, SETTINGS.most) do
		wanted[heard[index].building] = true
	end
	for building, voice in table.clone(playing) do
		if not wanted[building] then
			stopVoice(voice)
		end
	end
	for building in wanted do
		local voice = playing[building] or spareVoice()
		if voice == nil then
			continue
		end
		if voice.building ~= building then
			startVoice(voice, building, SETTINGS.loops[building.typeId])
		end
		voice.target = math.clamp(building.machine.power, 0, 1)
	end
end

local function frame(dt: number)
	local now = os.clock()
	if now - chosenAt >= CHOOSE_SECONDS then
		chosenAt = now
		choose()
	end
	local step = dt / SETTINGS.fadeSeconds
	for _, voice in voices do
		if voice.level ~= voice.target then
			local gap = voice.target - voice.level
			voice.level = if math.abs(gap) <= step then voice.target else voice.level + math.sign(gap) * step
			voice.sound.Volume = voice.volume * voice.level
			if voice.level == 0 and voice.building == nil then
				voice.sound:Stop()
			end
		end
	end

	local sound = belts :: Sound
	local target = math.min(Belts.count() / SETTINGS.fullBelts, 1)
	if beltLevel ~= target then
		local gap = target - beltLevel
		beltLevel = if math.abs(gap) <= step then target else beltLevel + math.sign(gap) * step
		sound.Volume = SETTINGS.belts.volume * beltLevel
		if beltLevel > 0 and not sound.Playing then
			sound:Play()
		elseif beltLevel == 0 and sound.Playing then
			sound:Stop()
		end
	end
end

-- How many machine sounds are playing, for testing.
function MachineSound.count(): number
	local count = 0
	for _, voice in voices do
		if voice.sound.Playing then
			count += 1
		end
	end
	return count
end

function MachineSound.start()
	local sound = Instance.new("Sound")
	sound.Name = "Belts"
	sound.SoundId = SoundPlayer.soundId(SETTINGS.belts.asset)
	sound.PlaybackSpeed = SETTINGS.belts.speed
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = Mixer.group("Machines")
	sound.Parent = SoundService
	belts = sound
	RunService.Heartbeat:Connect(FrameProbe.wrap("juice.MachineSound", frame))
end

return MachineSound
