--!strict
-- The simulation's debug overlay, and the client's side of SimDebug. Does nothing in a live server.
--
-- Set the SimOverlay attribute on workspace to show the overlay. These commands come through SimDebug:
--   "stats"                          what the local simulations are doing
--   "resync", plot                   fetches a plot again
--   "corrupt", plot                  makes a local plot go wrong, which the next hash should notice
--   "request", commands, plot?       a build request; returns whether it was accepted, and the reason
--   "flood", count, command          many build requests at once; returns how many of each answer came back
--   "known"                          the plots this client knows the owner of

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BuildClient = require(script.Parent.BuildClient)
local SimClient = require(script.Parent.SimClient)

local OVERLAY = "SimOverlay"
local REFRESH_SECONDS = 0.2

local SimDebugClient = {}

-- Buildings and items in a plot's local simulation.
local function contents(plotIndex: number): (number, number)
	local world = SimClient.world()
	local buildings, items = 0, 0
	world:forEachBuilding(plotIndex, function()
		buildings += 1
	end)
	world:forEachItem(plotIndex, nil, function()
		items += 1
	end)
	return buildings, items
end

local function describe(): string
	local stats = SimClient.stats()
	local lines = {
		string.format(
			"%s  server tick %.1f  shown %.1f  delay %d  resyncs %d",
			Players.LocalPlayer.Name,
			stats.serverTick or 0,
			stats.tick or 0,
			stats.delay,
			stats.resyncs
		),
	}
	for plotIndex, plot in stats.plots do
		if plot.tick then
			local buildings, items = contents(plotIndex)
			local check = plot.lastCheck
			local result = "no hash yet"
			if check then
				local verdict = if check.mine == check.server then "OK" else "DIFFERENT"
				result = string.format("hash %08x @%d %s", check.mine, check.tick, verdict)
			end
			table.insert(
				lines,
				string.format(
					"plot %d%s  tick %d  %s  (%d ok, %d bad)  resyncs %d  %d buildings  %d items",
					plotIndex,
					if plotIndex == SimClient.localPlot() then "*" else "",
					plot.tick,
					result,
					plot.matches,
					plot.mismatches,
					plot.resyncs,
					buildings,
					items
				)
			)
		else
			table.insert(lines, `plot {plotIndex}  waiting for a snapshot`)
		end
	end
	return table.concat(lines, "\n")
end

local function buildOverlay(): TextLabel
	local gui = Instance.new("ScreenGui")
	gui.Name = OVERLAY
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	gui.Enabled = false

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0, 1)
	label.Position = UDim2.new(0, 8, 1, -8)
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.3
	label.Font = Enum.Font.Code
	label.TextSize = 14
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = gui

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return label
end

local function runOverlay()
	local label = buildOverlay()
	local gui = label.Parent :: ScreenGui
	while true do
		gui.Enabled = workspace:GetAttribute(OVERLAY) == true
		if gui.Enabled then
			label.Text = describe()
		end
		task.wait(REFRESH_SECONDS)
	end
end

-- The stats as lists, because tables with number keys can't be passed back.
local function statsForServer(): any
	local stats = SimClient.stats()
	local plots = {}
	for plotIndex, plot in stats.plots do
		local entry: any = table.clone(plot)
		entry.plot = plotIndex
		if plot.tick then
			entry.buildings, entry.items = contents(plotIndex)
		end
		table.insert(plots, entry)
	end
	local result: any = table.clone(stats)
	result.plots = plots
	return result
end

local commands: { [string]: (...any) -> ...any } = {
	stats = statsForServer,
	resync = SimClient.resync,
	corrupt = function(plotIndex: number)
		SimClient.world():apply(plotIndex, { kind = "SetSpeed", permille = 1777 })
	end,
	request = function(list: { any }, plotIndex: number?)
		return BuildClient.batch(list, plotIndex):await()
	end,
	flood = function(count: number, command: any)
		local requests = {}
		for _ = 1, count do
			table.insert(requests, BuildClient.batch({ command }))
		end
		local answers: { [string]: number } = {}
		for _, request in requests do
			local _, reason = request:await()
			answers[reason] = (answers[reason] or 0) + 1
		end
		return answers
	end,
	known = function()
		local list = {}
		for plotIndex = 1, 6 do
			if SimClient.plotInfo(plotIndex) then
				table.insert(list, plotIndex)
			end
		end
		return list
	end,
}

-- Adds a command of another module's.
function SimDebugClient.add(name: string, handler: (...any) -> ...any)
	commands[name] = handler
end

function SimDebugClient.init() end

function SimDebugClient.start()
	if not RunService:IsStudio() then
		return
	end
	task.spawn(runOverlay)
	local remote = ReplicatedStorage:WaitForChild("SimDebugClient") :: RemoteFunction
	remote.OnClientInvoke = function(command: string, ...)
		return commands[command](...)
	end
end

return SimDebugClient
