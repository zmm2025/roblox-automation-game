--!strict
-- Measures how loud each sound in SoundAssets is: plays each one at volume 1 and samples its PlaybackLoudness (0 to
-- 1000) twice a frame, for its whole length or the first few seconds of a long one. In a playtest, with the game muted
-- in the Windows mixer (Roblox still measures what it would play):
--
--   node tools/studio/cli.mjs exec --dm Client --file tests/studio/loudness.luau --timeout 600000
--   node tools/studio/cli.mjs console --grep Loudness
--
-- PlaybackLoudness only moves on every few hundredths of a second, so one play of a short sound gets a handful of
-- readings, and whether one of them falls on its loudest moment is luck. So every sound is played several times at once,
-- each started a frame after the last, and a short one more often. Its peak is the loudest reading of them all, `middle`
-- is the middle one of the plays' own peaks (what a single play is likely to give), and its mean is over every reading.
-- All of it is done twice, and the last lines say how far the two runs differ.
--
-- Prints a line for each sound and run, then the table to paste into tests/studio/SoundLoudness.luau, from both runs
-- together, which the unit tests check the cues against. To measure only some, set the attribute LoudnessOnly on
-- workspace to their names with spaces between. Not part of the built place.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local SoundAssets = require(ReplicatedStorage.Shared.content.SoundAssets)

local RUNS = 2
-- Long sounds, such as the music, are measured over their start only.
local MOST_SECONDS = 4
-- A sound no longer than this is short: it is played more often, and with nothing else going on.
local SHORT_SECONDS = 1.5
local PLAYS = { short = 16, long = 3 }
-- How many long sounds are measured at once.
local TOGETHER = 4
-- A sample this quiet is silence before or after the sound, and doesn't count towards its mean.
local SILENT = 1

type Play = { sound: Sound, peak: number }
type Reading = { peak: number, middle: number, sum: number, count: number }
type Job = { key: string, plays: { Play }, seconds: number, sum: number, count: number }

local function middleOf(values: { number }): number
	local sorted = table.clone(values)
	table.sort(sorted)
	local half = #sorted // 2
	return if #sorted % 2 == 1 then sorted[half + 1] else (sorted[half] + sorted[half + 1]) / 2
end

local function newJob(key: string): Job
	local asset = SoundAssets[key]
	local plays: { Play } = {}
	for index = 1, if asset.seconds <= SHORT_SECONDS then PLAYS.short else PLAYS.long do
		local sound = Instance.new("Sound")
		sound.Name = `Loudness_{key}_{index}`
		sound.SoundId = `rbxassetid://{asset.id}`
		sound.Volume = 1
		sound.Parent = SoundService
		plays[index] = { sound = sound, peak = 0 }
	end
	return { key = key, plays = plays, seconds = math.min(asset.seconds, MOST_SECONDS), sum = 0, count = 0 }
end

-- Plays some sounds together, each of them several times, and reads them all until the last has ended.
local function measure(keys: { string }): { [string]: Reading }
	local jobs: { Job } = {}
	local all: { Instance } = {}
	local longest, most = 0, 0
	for _, key in keys do
		local job = newJob(key)
		table.insert(jobs, job)
		longest, most = math.max(longest, job.seconds), math.max(most, #job.plays)
		for _, play in job.plays do
			table.insert(all, play.sound)
		end
	end
	ContentProvider:PreloadAsync(all)
	local function read()
		for _, job in jobs do
			for _, play in job.plays do
				local level = play.sound.PlaybackLoudness
				play.peak = math.max(play.peak, level)
				if level > SILENT then
					job.sum += level
					job.count += 1
				end
			end
		end
	end
	local reading = RunService.Heartbeat:Connect(read)
	for index = 1, most do
		for _, job in jobs do
			local play = job.plays[index]
			if play then
				play.sound:Play()
			end
		end
		RunService.RenderStepped:Wait()
		read()
	end
	local last = os.clock()
	while os.clock() - last < longest + 0.1 do
		RunService.RenderStepped:Wait()
		read()
	end
	reading:Disconnect()
	local readings: { [string]: Reading } = {}
	for _, job in jobs do
		local peaks: { number } = {}
		for index, play in job.plays do
			peaks[index] = play.peak
			play.sound:Destroy()
		end
		readings[job.key] =
			{ peak = math.max(table.unpack(peaks)), middle = middleOf(peaks), sum = job.sum, count = job.count }
	end
	return readings
end

local wanted: { [string]: boolean }? = nil
local only = workspace:GetAttribute("LoudnessOnly")
if type(only) == "string" and only ~= "" then
	local names: { [string]: boolean } = {}
	for _, name in string.split(only, " ") do
		names[name] = true
	end
	wanted = names
end

local keys: { string } = {}
for key in SoundAssets do
	if wanted == nil or (wanted :: { [string]: boolean })[key] then
		table.insert(keys, key)
	end
end
table.sort(keys)

-- What is measured at once: each short sound by itself, and the long ones a few together.
local batches: { { string } } = {}
local waiting: { string } = {}
for _, key in keys do
	if SoundAssets[key].seconds <= SHORT_SECONDS then
		table.insert(batches, { key })
	else
		table.insert(waiting, key)
		if #waiting == TOGETHER then
			table.insert(batches, waiting)
			waiting = {}
		end
	end
end
if #waiting > 0 then
	table.insert(batches, waiting)
end

local lines: { string } = {}
local function say(line: string)
	print(`[Loudness] {line}`)
	table.insert(lines, line)
end

local runs: { { [string]: Reading } } = {}
for run = 1, RUNS do
	local found: { [string]: Reading } = {}
	for _, batch in batches do
		for key, reading in measure(batch) do
			found[key] = reading
		end
		task.wait(0.1)
	end
	runs[run] = found
	for _, key in keys do
		local one = found[key]
		local mean = one.sum / math.max(one.count, 1)
		say(
			string.format(
				"run %d %s peak %.0f middle %.0f mean %.1f samples %d",
				run,
				key,
				one.peak,
				one.middle,
				mean,
				one.count
			)
		)
	end
end

-- How far apart the runs are, as a share of the louder of the two, by the statistic.
local function spread(of: (Reading) -> number, name: string)
	local shares: { number } = {}
	local worst, worstKey = 0, ""
	for _, key in keys do
		local low, high = math.huge, 0
		for _, found in runs do
			low, high = math.min(low, of(found[key])), math.max(high, of(found[key]))
		end
		local share = if high > 0 then (high - low) / high else 0
		table.insert(shares, share)
		if share > worst then
			worst, worstKey = share, key
		end
	end
	say(
		string.format(
			"spread of %s: middle %.1f%%, most %.1f%% (%s)",
			name,
			middleOf(shares) * 100,
			worst * 100,
			worstKey
		)
	)
end
if #keys > 0 then
	spread(function(one)
		return one.peak
	end, "peak")
	spread(function(one)
		return one.middle
	end, "middle")
	spread(function(one)
		return one.sum / math.max(one.count, 1)
	end, "mean")
end

local rows: { string } = {}
for _, key in keys do
	local peak, sum, count = 0, 0, 0
	for _, found in runs do
		peak = math.max(peak, found[key].peak)
		sum += found[key].sum
		count += found[key].count
	end
	table.insert(rows, string.format("\t%s = { peak = %.0f, mean = %.0f },", key, peak, sum / math.max(count, 1)))
end
print(`[Loudness] table\n{table.concat(rows, "\n")}`)
return table.concat(lines, "\n") .. "\n" .. table.concat(rows, "\n")
