-- Turns the sound of the place itself off for a multiplayer test, before it starts, and back on after it. Runs in Edit
-- mode: the Studios of the test load a copy of the place as it is then. test-multiplayer puts a line in front of this
-- that sets `mode` to "add" or "remove".
--
-- The mixer's mute alone would come too late for a Studio that starts with its sound on. This is a second layer: every
-- sound group and sound in the place is at volume 0, and a script goes along that runs before the game's own. It puts
-- every sound group the game makes under one at volume 0 (a group's volume multiplies what is under it, whatever volume
-- the game then gives its own), and every sound without a group in it.
--
-- It hears of a new sound only after the step that made it, as the place's signals are deferred. The game's own sounds
-- are in its groups by then. Roblox's character script plays a sound in the very step it makes it, whenever a character
-- appears, and those have no group. So the script first moves the client's ears far away from everything in the world.

local NAME = "TestSilence"
local VOLUME = "TestSilenceVolume"

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ServerScriptService = game:GetService("ServerScriptService")
local SoundService = game:GetService("SoundService")

local SOURCE = [[
local SoundService = game:GetService("SoundService")
-- First of all, before there is a character. Only a client has ears to move.
pcall(function()
	SoundService:SetListener(Enum.ListenerType.CFrame, CFrame.new(0, 1e6, 0))
end)
local silence = SoundService:WaitForChild("TestSilence")
local function hush(instance)
	if instance:IsA("Sound") then
		if instance.SoundGroup == nil then
			instance.SoundGroup = silence
		end
	elseif instance:IsA("SoundGroup") then
		if instance ~= silence and not instance:IsDescendantOf(silence) then
			instance.Parent = silence
		end
	elseif instance:IsA("AudioPlayer") then
		instance.Volume = 0
	end
end
-- Some of what Roblox itself keeps in the game may not be touched by a script. That mustn't stop the rest.
game.DescendantAdded:Connect(function(instance)
	pcall(hush, instance)
end)
for _, instance in game:GetDescendants() do
	pcall(hush, instance)
end
]]

local PLACES = { ReplicatedFirst, ServerScriptService, SoundService }

-- What an earlier test left behind goes in any case.
for _, parent in PLACES do
	local old = parent:FindFirstChild(NAME)
	if old then
		old:Destroy()
	end
end
for _, instance in game:GetDescendants() do
	local volume = instance:GetAttribute(VOLUME)
	if volume then
		(instance :: any).Volume = volume
		instance:SetAttribute(VOLUME, nil)
	end
end
-- selene: allow(undefined_variable)
if mode == "remove" then
	return "The place has its sound again."
end

for _, instance in game:GetDescendants() do
	if instance:IsA("SoundGroup") or instance:IsA("Sound") or instance:IsA("AudioPlayer") then
		instance:SetAttribute(VOLUME, instance.Volume)
		instance.Volume = 0
	end
end
local silence = Instance.new("SoundGroup")
silence.Name = NAME
silence.Volume = 0
silence.Parent = SoundService
for className, parent in { LocalScript = ReplicatedFirst, Script = ServerScriptService } :: { [string]: Instance } do
	local script = Instance.new(className) :: any
	script.Name = NAME
	script.Source = SOURCE
	script.Parent = parent
end

-- Nothing is taken on trust.
for _, instance in game:GetDescendants() do
	if instance:IsA("SoundGroup") or instance:IsA("Sound") or instance:IsA("AudioPlayer") then
		assert(instance.Volume == 0, `{instance:GetFullName()} still has its sound`)
	end
end
for _, parent in PLACES do
	assert(parent:FindFirstChild(NAME), `{parent.Name} has no {NAME}`)
end
return "The place is silent."
