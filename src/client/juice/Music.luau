--!strict
-- Music, quietly: the tracks in a shuffled order, with silence between them, ducking under the loudest moments.
-- Nothing waits for a track to load or to end.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Cues = require("../play/Cues")
local Mixer = require(script.Parent.Mixer)
local SoundAssets = require(ReplicatedStorage.Shared.content.SoundAssets)
local SoundPlayer = require(script.Parent.SoundPlayer)
local Soundscape = require(ReplicatedStorage.Shared.content.Soundscape)
local FrameProbe = require("../FrameProbe")

local Music = {}

local SETTINGS = Soundscape.music

local sound: Sound? = nil
local order: { string } = {}
-- When the next track starts, and when the one playing should be over, by os.clock.
local nextAt = 0
local endsAt = math.huge
local level = 0
local fading = false

-- A new order, which doesn't start with the track that just played.
local function shuffle(last: string?)
	order = table.clone(SETTINGS.tracks)
	for index = #order, 2, -1 do
		local other = math.random(index)
		order[index], order[other] = order[other], order[index]
	end
	if #order > 1 and order[#order] == last then
		order[1], order[#order] = order[#order], order[1]
	end
end

local function playNext(now: number)
	local playing = sound :: Sound
	if #order == 0 then
		shuffle(nil)
	end
	local track = table.remove(order) :: string
	if #order == 0 then
		shuffle(track)
	end
	playing.SoundId = SoundPlayer.soundId(track)
	playing.TimePosition = 0
	playing:Play()
	level = 0
	fading = false
	-- The length in SoundAssets, in case the track never loads and never ends.
	endsAt = now + SoundAssets[track].seconds
	nextAt = math.huge
end

local function rest(now: number)
	endsAt = math.huge
	nextAt = now + SETTINGS.leastGap + math.random() * (SETTINGS.mostGap - SETTINGS.leastGap)
end

local function frame(dt: number)
	local playing = sound :: Sound
	local now = os.clock()
	if now >= nextAt then
		playNext(now)
	elseif now >= endsAt - SETTINGS.fadeSeconds and not fading then
		fading = true
	end
	local step = dt / SETTINGS.fadeSeconds
	local target = if fading or not playing.Playing then 0 else 1
	if level ~= target then
		local gap = target - level
		level = if math.abs(gap) <= step then target else level + math.sign(gap) * step
		playing.Volume = SETTINGS.volume * level
	end
	if fading and level == 0 and endsAt ~= math.huge then
		playing:Stop()
		rest(now)
	end
end

function Music.start()
	local made = Instance.new("Sound")
	made.Name = "MusicTrack"
	made.Volume = 0
	made.SoundGroup = Mixer.group("Music")
	made.Parent = SoundService
	made.Ended:Connect(function()
		if endsAt ~= math.huge then
			rest(os.clock())
		end
	end)
	sound = made
	nextAt = os.clock() + SETTINGS.firstGap
	Cues.played:Connect(function(name: string)
		local seconds = SETTINGS.ducks[name]
		if seconds then
			Mixer.duck(seconds)
		end
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("juice.Music", frame))
end

return Music
