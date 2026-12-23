--!strict
-- Measures what each of the client's per-frame loops costs, for finding what to make cheaper. Only in Studio, and only
-- when `workspace` has the FrameProbe attribute set to true before the playtest starts. Otherwise `wrap` hands back the
-- function it was given and `mark` and `add` do nothing, so the game pays nothing for it.
--
-- A Studio script reads it through the FrameProbe BindableFunction it puts under the local player:
--   probe:Invoke("reset")    starts counting again from now
--   probe:Invoke("report")   what was counted since, as a JSON string
--   probe:Invoke("factory")  what the factory view draws, as a JSON string
--   probe:Invoke("get", "visualFx")      a setting as it is now
--   probe:Invoke("set", "visualFx", 3)   changes a setting, as the Settings screen does, which saves it
--
-- A name with a slash in it, such as "factory/items", is part of the name before the slash and counted in it too.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FrameProbe = {}

-- In a pcall because the tests stand in for RunService without IsStudio.
local _, on = pcall(function(): boolean
	return RunService:IsStudio() and workspace:GetAttribute("FrameProbe") == true
end)
on = on == true

type Tally = { total: number, calls: number, worst: number }

local tallies: { [string]: Tally } = {}
local frames: { number } = {}
local startedAt = os.clock()

local function count(name: string, seconds: number)
	local tally = tallies[name]
	if tally == nil then
		tally = { total = 0, calls = 0, worst = 0 }
		tallies[name] = tally
	end
	tally.total += seconds
	tally.calls += 1
	if seconds > tally.worst then
		tally.worst = seconds
	end
end

-- `run`, timed under `name` each time it is called.
function FrameProbe.wrap<A...>(name: string, run: (A...) -> ()): (A...) -> ()
	if not on then
		return run
	end
	return function(...: A...)
		local began = os.clock()
		run(...)
		count(name, os.clock() - began)
	end
end

-- The time now, to hand to `add` when a part of a loop is done.
function FrameProbe.mark(): number
	return if on then os.clock() else 0
end

-- Counts the time since `began` under `name`.
function FrameProbe.add(name: string, began: number)
	if on then
		count(name, os.clock() - began)
	end
end

local function percentile(sorted: { number }, share: number): number
	if #sorted == 0 then
		return 0
	end
	return sorted[math.clamp(math.ceil(#sorted * share), 1, #sorted)]
end

local function report(): string
	local seconds = os.clock() - startedAt
	local frameCount = #frames
	local sorted = table.clone(frames)
	table.sort(sorted)
	local sum = 0
	for _, dt in frames do
		sum += dt
	end
	local systems = {}
	for name, tally in tallies do
		systems[name] = {
			-- Milliseconds a frame, on average over every frame.
			perFrame = if frameCount > 0 then tally.total * 1000 / frameCount else 0,
			calls = tally.calls,
			worst = tally.worst * 1000,
		}
	end
	return HttpService:JSONEncode({
		seconds = seconds,
		frames = frameCount,
		frameMean = if frameCount > 0 then sum * 1000 / frameCount else 0,
		frameP95 = percentile(sorted, 0.95) * 1000,
		frameP99 = percentile(sorted, 0.99) * 1000,
		frameWorst = (sorted[#sorted] or 0) * 1000,
		systems = systems,
	})
end

function FrameProbe.start()
	if not on then
		return
	end
	RunService.Heartbeat:Connect(function(dt: number)
		table.insert(frames, dt)
	end)
	local probe = Instance.new("BindableFunction")
	probe.Name = "FrameProbe"
	probe.OnInvoke = function(command: string, key: string?, value: any): any
		if (command == "get" or command == "set") and key then
			-- Here and not at the top: the mixer is measured too, so it needs this first.
			local Mixer = require("./juice/Mixer") :: any
			local volumes = table.clone(Mixer.volumes())
			if command == "get" then
				return volumes[key]
			end
			volumes[key] = value
			Mixer.set(volumes)
			return true
		elseif command == "reset" then
			table.clear(tallies)
			table.clear(frames)
			startedAt = os.clock()
			return true
		elseif command == "report" then
			return report()
		elseif command == "factory" then
			-- What the factory view draws: items, buildings and its own timings.
			return HttpService:JSONEncode((require("./factory/FactoryView") :: any).stats())
		end
		return nil
	end
	probe.Parent = Players.LocalPlayer
end

return FrameProbe
