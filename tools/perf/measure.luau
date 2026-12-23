-- Measures the client for 20 seconds from each view, in a Studio playtest with the FrameProbe attribute on:
--   node tools/studio/cli.mjs exec --dm Client --file tools/perf/measure.luau --timeout 200000
-- The views are in workspace's PerfViews attribute, such as "floor,top,minimal" (the default "floor,top"):
--   floor     on the floor in workspace's PerfFloor attribute (2 when unset) of the player's plot, with the camera
--             following the character
--   top       from the Top Level, looking down the shaft
--   minimal   as floor, with Visual FX on Minimal
-- Returns JSON: for each view, frame times, what each system took a frame, the engine's own readings, counts and memory.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local SECONDS = tonumber(workspace:GetAttribute("PerfSeconds")) or 20
local probe = Players.LocalPlayer:WaitForChild("FrameProbe", 5) :: BindableFunction
assert(probe, "no FrameProbe: set workspace's FrameProbe attribute before starting the playtest")

local ENGINE = { "HeartbeatTimeMs", "PhysicsStepTimeMs", "RenderCPUFrameTime", "RenderGPUFrameTime", "FrameTime" }

local function engineReading(name: string): number?
	local ok, value = pcall(function()
		return (Stats :: any)[name]
	end)
	return if ok and type(value) == "number" then value else nil
end

local function counts(): { [string]: number }
	local result = {
		workspace = 0,
		playerGui = 0,
		parts = 0,
		anchoredParts = 0,
		unanchoredParts = 0,
		particleEmitters = 0,
		enabledEmitters = 0,
		beams = 0,
		trails = 0,
		lights = 0,
		enabledLights = 0,
		highlights = 0,
		surfaceGuis = 0,
		billboardGuis = 0,
		enabledBillboards = 0,
		guiObjects = 0,
		visibleGuiObjects = 0,
		sounds = 0,
		playingSounds = 0,
	}
	local seen = 0
	local function visit(list: { Instance }, key: string)
		for _, instance in list do
			result[key] += 1
			seen += 1
			if seen % 4000 == 0 then
				task.wait()
			end
			if instance:IsA("BasePart") then
				result.parts += 1
				if (instance :: BasePart).Anchored then
					result.anchoredParts += 1
				else
					result.unanchoredParts += 1
				end
			elseif instance:IsA("ParticleEmitter") then
				result.particleEmitters += 1
				if (instance :: ParticleEmitter).Enabled then
					result.enabledEmitters += 1
				end
			elseif instance:IsA("Beam") then
				result.beams += 1
			elseif instance:IsA("Trail") then
				result.trails += 1
			elseif instance:IsA("Light") then
				result.lights += 1
				if (instance :: Light).Enabled then
					result.enabledLights += 1
				end
			elseif instance:IsA("Highlight") then
				result.highlights += 1
			elseif instance:IsA("SurfaceGui") then
				result.surfaceGuis += 1
			elseif instance:IsA("BillboardGui") then
				result.billboardGuis += 1
				if (instance :: BillboardGui).Enabled then
					result.enabledBillboards += 1
				end
			elseif instance:IsA("GuiObject") then
				result.guiObjects += 1
				if (instance :: GuiObject).Visible then
					result.visibleGuiObjects += 1
				end
			elseif instance:IsA("Sound") then
				result.sounds += 1
				if (instance :: Sound).IsPlaying then
					result.playingSounds += 1
				end
			end
		end
	end
	visit(workspace:GetDescendants(), "workspace")
	visit(Players.LocalPlayer.PlayerGui:GetDescendants(), "playerGui")
	return result
end

local function memory(): { [string]: number }
	local result: { [string]: number } = { total = Stats:GetTotalMemoryUsageMb() }
	for _, tag in Enum.DeveloperMemoryTag:GetEnumItems() do
		local mb = Stats:GetMemoryUsageMbForTag(tag)
		if mb >= 1 then
			result[tag.Name] = mb
		end
	end
	return result
end

-- Made and destroyed (or put in and taken out) each second, by watching Workspace and PlayerGui, with the most common
-- kinds and where they went: the class and the first folder or model under Workspace or PlayerGui.
local function churn(seconds: number): { [string]: any }
	local added, removed = 0, 0
	local kinds: { [string]: number } = {}
	local function where(instance: Instance): string
		local top = instance
		while top.Parent and top.Parent ~= workspace and top.Parent ~= Players.LocalPlayer.PlayerGui do
			top = top.Parent
		end
		return `{instance.ClassName} in {top.Name}`
	end
	local function add(instance: Instance)
		added += 1
		local key = where(instance)
		kinds[key] = (kinds[key] or 0) + 1
	end
	local watching = {
		workspace.DescendantAdded:Connect(add),
		workspace.DescendantRemoving:Connect(function()
			removed += 1
		end),
		Players.LocalPlayer.PlayerGui.DescendantAdded:Connect(add),
		Players.LocalPlayer.PlayerGui.DescendantRemoving:Connect(function()
			removed += 1
		end),
	}
	task.wait(seconds)
	for _, connection in watching do
		connection:Disconnect()
	end
	local list = {}
	for key, count in kinds do
		table.insert(list, { key = key, perSecond = count / seconds })
	end
	table.sort(list, function(a, b)
		return a.perSecond > b.perSecond
	end)
	local most = {}
	for i = 1, math.min(8, #list) do
		most[list[i].key] = list[i].perSecond
	end
	return { addedPerSecond = added / seconds, removedPerSecond = removed / seconds, most = most }
end

local function measure(name: string): any
	local camera = workspace.CurrentCamera
	local holding: RBXScriptConnection? = nil
	if name == "top" then
		-- Standing at the edge of the Top Level, looking down past the floors.
		local view = CFrame.lookAt(Vector3.new(0, 70, 150), Vector3.new(0, -160, 0))
		camera.CameraType = Enum.CameraType.Scriptable
		holding = RunService.RenderStepped:Connect(function()
			camera.CFrame = view
		end)
	else
		-- The middle of the floor. The character's own client moves it, so this is seen by the server too.
		local player = Players.LocalPlayer
		local plot = player:GetAttribute("PlotIndex")
		local floor = tonumber(workspace:GetAttribute("PerfFloor")) or 2
		if plot and player.Character then
			player.Character:PivotTo(WorldConfig.cellToWorld(plot, floor, 12, 12) + Vector3.new(0, 6, 0))
		end
	end
	local visualFx = probe:Invoke("get", "visualFx")
	if name == "minimal" then
		probe:Invoke("set", "visualFx", 3)
	end
	task.wait(2)

	local engine: { [string]: number } = {}
	local samples = 0
	probe:Invoke("reset")
	local churned
	local sampling = task.spawn(function()
		churned = churn(SECONDS)
	end)
	local began = os.clock()
	while os.clock() - began < SECONDS do
		task.wait(0.5)
		samples += 1
		for _, reading in ENGINE do
			local value = engineReading(reading)
			if value then
				engine[reading] = (engine[reading] or 0) + value
			end
		end
	end
	while churned == nil do
		task.wait(0.1)
	end
	local _ = sampling
	local report = HttpService:JSONDecode(probe:Invoke("report"))
	for reading, total in engine do
		engine[reading] = total / samples
	end
	report.engine = engine
	report.churn = churned
	report.counts = counts()
	report.counts.worldPulse = #game:GetService("CollectionService"):GetTagged("WorldPulse")
	report.memory = memory()
	report.view = name
	report.factory = HttpService:JSONDecode(probe:Invoke("factory"))

	if holding then
		holding:Disconnect()
		camera.CameraType = Enum.CameraType.Custom
	end
	if name == "minimal" then
		-- Back to what it was: the mixer saves its settings.
		probe:Invoke("set", "visualFx", visualFx)
	end
	return report
end

local views = string.split(tostring(workspace:GetAttribute("PerfViews") or "floor,top"), ",")
local results = {}
for _, name in views do
	table.insert(results, measure(name))
end
return HttpService:JSONEncode(results)
