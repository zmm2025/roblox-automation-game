-- Measures the client for 20 seconds from each view, in a Studio playtest with the FrameProbe attribute on:
--   node tools/studio/cli.mjs exec --dm Client --file tools/perf/measure.luau --timeout 200000
-- The views are in workspace's PerfViews attribute, such as "floor,top,minimal" (the default "floor,top"):
--   floor     on a floor of the player's plot, with the camera following the character
--   top       from the Top Level, looking down the shaft
--   minimal   as floor, with Visual FX on Minimal
--   hover     the pointer resting on one machine of the floor, so its card is up: move the mouse to the middle of the
--             screen first (cli mouse move)
--   walk      walking a lap of the floor
-- A number after the name is the floor, such as "floor5"; without one it is workspace's PerfFloor, or 2.
-- Returns JSON: for each view, frame times, what each system took a frame, the engine's own readings, counts and memory,
-- and what the hover card did: how much of the time it was up, what it was about, and how many Instances and property
-- changes it made a second.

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

-- What the hover card does until `stop` is called: see the top of this file.
local function watchCard(): () -> { [string]: any }
	local gui = Players.LocalPlayer.PlayerGui
	local card = gui:FindFirstChild("InspectCard", true) :: Frame?
	if card == nil then
		return function()
			return { found = false }
		end
	end
	local made, changed, frames, up = 0, 0, 0, 0
	local titles: { [string]: boolean } = {}
	local title = (card :: any).Head.Names.Title :: TextLabel
	local began = os.clock()
	local watching = {
		card.DescendantAdded:Connect(function()
			made += 1
		end),
		RunService.Heartbeat:Connect(function()
			frames += 1
			if card.Visible then
				up += 1
				titles[title.Text] = true
			end
		end),
	}
	for _, instance in card:GetDescendants() do
		table.insert(
			watching,
			instance.Changed:Connect(function()
				changed += 1
			end)
		)
	end
	return function()
		for _, connection in watching do
			connection:Disconnect()
		end
		local seconds = os.clock() - began
		local list = {}
		for text in titles do
			table.insert(list, text)
		end
		table.sort(list)
		return {
			found = true,
			upShare = up / math.max(frames, 1),
			madePerSecond = made / seconds,
			changesPerSecond = changed / seconds,
			titles = list,
		}
	end
end

-- The machine drawn on a floor that is nearest its middle, so the same one is picked every time.
local function machineOn(plot: number, floor: number): Model
	local middle = WorldConfig.cellToWorld(plot, floor, 12, 12).Position
	local best, bestDistance: Model?, number = nil, math.huge
	for _, folder in workspace:GetDescendants() do
		if
			folder:IsA("Folder")
			and folder.Name == `Floor{floor}`
			and folder.Parent
			and folder.Parent.Name == `Plot{plot}`
		then
			for _, model in folder:GetChildren() do
				if model:IsA("Model") and (model.Name == "forge" or model.Name == "assembler") then
					local at = model:GetPivot().Position
					-- The little that breaks a tie keeps two just as near from taking turns.
					local distance = (at - middle).Magnitude + at.X * 1e-4 + at.Z * 1e-5
					if distance < bestDistance then
						best, bestDistance = model, distance
					end
				end
			end
		end
	end
	assert(best, `no Forge or Crafter is drawn on floor {floor}`)
	return best
end

local function measure(view: string): any
	local camera = workspace.CurrentCamera
	local holding: RBXScriptConnection? = nil
	local name, digits = string.match(view, "^(%a+)(%d*)$")
	assert(name, `no view {view}`)
	local player = Players.LocalPlayer
	local plot = player:GetAttribute("PlotIndex") :: number
	local floor = tonumber(digits) or tonumber(workspace:GetAttribute("PerfFloor")) or 2
	local character = player.Character :: Model
	if name == "hover" then
		local pivot = machineOn(plot, floor):GetPivot()
		local target = pivot.Position + Vector3.yAxis * 3
		-- From the south, clear of the machine, with the character out of the way behind the camera.
		local facing = WorldConfig.floorOrigin(plot, floor).Rotation
		local from = target + facing * Vector3.new(0, 15, 12)
		character:PivotTo(CFrame.new(pivot.Position + facing * Vector3.new(0, 3, 26)))
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(from, target)
		task.wait(0.5)
		-- Turned so that the ray through the pointer, wherever it is, goes through the machine.
		local mouse = game:GetService("UserInputService"):GetMouseLocation()
		local along = camera.CFrame:VectorToObjectSpace(camera:ViewportPointToRay(mouse.X, mouse.Y).Direction)
		local still = CFrame.lookAt(from, target) * CFrame.lookAt(Vector3.zero, along):Inverse()
		holding = RunService.RenderStepped:Connect(function()
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = still
		end)
	elseif name == "walk" then
		-- Round the floor at a walk, by the clock, so it is the same lap every time whatever stands in the way.
		local corners = { { 4, 4 }, { 19, 4 }, { 19, 19 }, { 4, 19 } }
		local side = 15 * WorldConfig.CELL
		local began = os.clock()
		holding = RunService.Heartbeat:Connect(function()
			local gone = (os.clock() - began) * 16 % (side * 4)
			local leg = gone // side
			local a, b = corners[leg + 1], corners[(leg + 1) % 4 + 1]
			local from = WorldConfig.cellToWorld(plot, floor, a[1], a[2]).Position
			local to = WorldConfig.cellToWorld(plot, floor, b[1], b[2]).Position
			local at = from:Lerp(to, gone % side / side) + Vector3.yAxis * 3
			character:PivotTo(CFrame.lookAt(at, at + to - from))
			local root = character.PrimaryPart
			if root then
				root.AssemblyLinearVelocity = (to - from).Unit * 16
			end
		end)
	elseif name == "top" then
		-- Standing at the edge of the Top Level, looking down past the floors.
		local view = CFrame.lookAt(Vector3.new(0, 90, 40), Vector3.new(0, -250, 0))
		camera.CameraType = Enum.CameraType.Scriptable
		holding = RunService.RenderStepped:Connect(function()
			camera.CFrame = view
		end)
	else
		-- The middle of the floor. The character's own client moves it, so this is seen by the server too.
		if plot and character then
			character:PivotTo(WorldConfig.cellToWorld(plot, floor, 12, 12) + Vector3.new(0, 6, 0))
		end
	end
	local visualFx = probe:Invoke("get", "visualFx")
	if name == "minimal" then
		probe:Invoke("set", "visualFx", 3)
	end
	task.wait(2)

	local engine: { [string]: number } = {}
	local samples = 0
	local cardOf = watchCard()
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
	report.card = cardOf()
	report.churn = churned
	report.counts = counts()
	report.counts.worldPulse = #game:GetService("CollectionService"):GetTagged("WorldPulse")
	report.memory = memory()
	report.view = view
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

-- A pretend phone is told apart by what it is measured as.
local label = tostring(workspace:GetAttribute("PerfLabel") or "")
local views = string.split(tostring(workspace:GetAttribute("PerfViews") or "floor,top"), ",")
local results = {}
for _, name in views do
	local result = measure(name)
	result.view = label .. result.view
	table.insert(results, result)
end
return HttpService:JSONEncode(results)
