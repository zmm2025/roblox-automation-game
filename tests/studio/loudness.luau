--!strict
-- Measures how loud each sound in SoundAssets is: plays each one alone at volume 1 and samples its PlaybackLoudness
-- (0 to 1000) every frame, for its whole length or the first few seconds of a long one. In a playtest, with the game
-- muted in the Windows mixer (Roblox still measures what it would play):
--
--   node tools/studio/cli.mjs exec --dm Client --file tests/studio/loudness.luau
--   node tools/studio/cli.mjs console --grep Loudness
--
-- Prints a line for each sound, then the table to paste into tests/studio/SoundLoudness.luau, which the unit tests
-- check the cues against. Not part of the built place.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local SoundAssets = require(ReplicatedStorage.Shared.content.SoundAssets)

-- Long sounds, such as the music, are measured over their start only.
local MOST_SECONDS = 4
-- A sample this quiet is silence before or after the sound, and doesn't count towards its mean.
local SILENT = 1

local keys: { string } = {}
for key in SoundAssets do
	table.insert(keys, key)
end
table.sort(keys)

local function measure(key: string): (number, number, number)
	local sound = Instance.new("Sound")
	sound.Name = `Loudness_{key}`
	sound.SoundId = `rbxassetid://{SoundAssets[key].id}`
	sound.Volume = 1
	sound.Parent = SoundService
	ContentProvider:PreloadAsync({ sound })
	local peak, sum, count = 0, 0, 0
	local seconds = math.min(if sound.TimeLength > 0 then sound.TimeLength else SoundAssets[key].seconds, MOST_SECONDS)
	sound:Play()
	local started = os.clock()
	while os.clock() - started < seconds + 0.1 do
		RunService.RenderStepped:Wait()
		local level = sound.PlaybackLoudness
		peak = math.max(peak, level)
		if level > SILENT then
			sum += level
			count += 1
		end
	end
	sound:Stop()
	sound:Destroy()
	return peak, if count > 0 then sum / count else 0, count
end

local lines: { string } = {}
local rows: { string } = {}
for _, key in keys do
	local peak, mean, samples = measure(key)
	local line = string.format("[Loudness] %s peak %.0f mean %.0f samples %d", key, peak, mean, samples)
	print(line)
	table.insert(lines, line)
	table.insert(rows, string.format("\t%s = { peak = %.0f, mean = %.0f },", key, peak, mean))
	task.wait(0.2)
end
print(`[Loudness] table\n{table.concat(rows, "\n")}`)
return table.concat(lines, "\n")
