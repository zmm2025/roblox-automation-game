--!strict
-- The three SoundGroups every sound plays in, and how loud the player wants each. Music ducks under the loudest
-- moments; Ambience follows `ducked` to do the same.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Comfort = require("../state/Comfort")
local Net = require(ReplicatedStorage.Net)
local Soundscape = require(ReplicatedStorage.Shared.content.Soundscape)
local Vide = require(ReplicatedStorage.Packages.Vide)
local Volumes = require(ReplicatedStorage.Shared.rules.Volumes)
local FrameProbe = require("../FrameProbe")

export type GroupName = "Music" | "Effects" | "Machines"

local Mixer = {}

local GROUPS: { { name: GroupName, key: Volumes.Group } } = {
	{ name = "Music", key = "music" },
	{ name = "Effects", key = "effects" },
	{ name = "Machines", key = "machines" },
}
-- Waits for the player to stop changing them before saving.
local SAVE_SECONDS = 1.5
-- How fast music goes down, and comes back up, a share of the way each second.
local DUCK_DOWN = 3
local DUCK_UP = 0.5

-- What the player has chosen. Read it in the UI; change it with Mixer.set.
Mixer.volumes = Vide.source(Volumes.new())

local groups: { [string]: SoundGroup? } = {}
local duck, duckUntil = 1, 0
local saveAt: number? = nil
local started = false

local function apply()
	local volumes = Vide.untrack(Mixer.volumes)
	for _, entry in GROUPS do
		local group = groups[entry.name]
		if group then
			local level = Volumes.level(volumes, entry.key)
			group.Volume = if entry.name == "Music" then level * duck else level
		end
	end
end

-- A group to play sounds in.
function Mixer.group(name: GroupName): SoundGroup
	local group = groups[name]
	if group == nil then
		local made = Instance.new("SoundGroup")
		made.Name = name
		made.Parent = SoundService
		groups[name] = made
		apply()
		return made
	end
	return group
end

-- Changes the volumes, and saves them once the player stops.
function Mixer.set(volumes: Volumes.Volumes)
	local clean = Volumes.clean(volumes)
	if Volumes.equal(clean, Vide.untrack(Mixer.volumes)) then
		return
	end
	Mixer.volumes(clean)
	Comfort.set(clean.visualFx)
	apply()
	saveAt = os.clock() + SAVE_SECONDS
end

-- Turns music and ambience down for a while.
function Mixer.duck(seconds: number)
	duckUntil = math.max(duckUntil, os.clock() + seconds)
end

-- How far down they are, from 1 for not at all.
function Mixer.ducked(): number
	return duck
end

function Mixer.start()
	if started then
		return
	end
	started = true
	for _, entry in GROUPS do
		Mixer.group(entry.name)
	end
	Net.Volumes.on(function(message)
		saveAt = nil
		local clean = Volumes.clean(message)
		Mixer.volumes(clean)
		Comfort.set(clean.visualFx)
		apply()
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("juice.Mixer", function(dt: number)
		local now = os.clock()
		local target = if now < duckUntil then Soundscape.music.duckTo else 1
		if duck ~= target then
			local step = dt * (if target < duck then DUCK_DOWN else DUCK_UP)
			duck = if math.abs(target - duck) <= step then target else duck + math.sign(target - duck) * step
			apply()
		end
		if saveAt and now >= saveAt then
			saveAt = nil
			Net.SetVolumes.fire(Vide.untrack(Mixer.volumes))
		end
	end))
end

return Mixer
