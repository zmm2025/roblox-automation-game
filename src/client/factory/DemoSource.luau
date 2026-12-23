--!strict
-- Runs a made-up factory on the player's plot, to see the factory view working without the server's. Only runs in
-- Studio, when Workspace has a "FactoryDemo" attribute. Invoke workspace.FactoryDemoControl to look into it or push it
-- around: see `controls`.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local FactoryView = require(script.Parent.FactoryView)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Showcase = require(script.Parent.Showcase)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Source = require(script.Parent.Source)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local DemoSource = {}

local ATTRIBUTE = "FactoryDemo"
local CONTROL = "FactoryDemoControl"
local TICK = 1 / Grid.TICKS_PER_SECOND
-- Long enough for the belts to fill up.
local HEAD_START_TICKS = 1500
-- After a hitch, the most ticks to catch up on.
local MOST_TICKS = 5
-- One drill makes something rare this often.
local VARIANT_SECONDS = 0.7
local VARIANTS = { "shiny", "golden", "shiny", "prismatic", "shiny", "golden", "voidheart" }

local function run(plotIndex: number)
	-- The same factory stands still on the next plot, as one that isn't simulated.
	local neighbour = plotIndex % WorldConfig.PLOT_COUNT + 1
	local isPresent = { [plotIndex] = true, [neighbour] = true }
	local speed = 1
	local elapsed = 0

	local world = Sim.new(Content)
	world:addPlot(plotIndex, 7)
	world:apply(plotIndex, { kind = "UnlockFloor", floor = Showcase.floors })
	world:apply(plotIndex, { kind = "LoadLayout", buildings = Showcase.layout() })
	for _ = 1, HEAD_START_TICKS do
		world:stepPlot(plotIndex)
	end
	world:drainStats(plotIndex)

	local source: Source.Source = {
		world = function()
			return world
		end,
		isSubscribed = function(index)
			return index == plotIndex and isPresent[index] == true
		end,
		layout = function(_)
			return world:layout(plotIndex)
		end,
		plotInfo = function(index)
			return if isPresent[index] then { unlockedFloors = Showcase.floors } else nil
		end,
		renderAlpha = function(_)
			return math.min(elapsed / TICK, 1)
		end,
		plotAdded = Signal.new() :: any,
		plotRemoved = Signal.new() :: any,
		snapshotLoaded = Signal.new() :: any,
		ticked = Signal.new() :: any,
		layoutChanged = Signal.new() :: any,
	}
	local function fire(event: any, ...: any)
		event:Fire(...)
	end

	local drills: { number } = {}
	local function findDrills()
		table.clear(drills)
		world:forEachBuilding(plotIndex, function(building: Types.BuildingInfo)
			if building.typeId == "drill" then
				table.insert(drills, building.id)
			end
		end)
	end
	findDrills()

	FactoryView.start(source)

	RunService.PreSimulation:Connect(FrameProbe.wrap("factory.DemoSource", function(dt: number)
		elapsed += dt * speed
		local ticks = 0
		while elapsed >= TICK and ticks < MOST_TICKS do
			elapsed -= TICK
			ticks += 1
			world:stepPlot(plotIndex)
			fire(source.ticked, plotIndex, world:drainStats(plotIndex).events)
		end
		if ticks == MOST_TICKS then
			elapsed = 0
		end
	end))

	local random = Random.new(3)
	task.spawn(function()
		while true do
			task.wait(VARIANT_SECONDS)
			world:apply(plotIndex, {
				kind = "SetNextVariant",
				drillId = drills[random:NextInteger(1, #drills)],
				variant = VARIANTS[random:NextInteger(1, #VARIANTS)],
			})
		end
	end)

	-- Takes the plots away and brings them back, as if from the server.
	local function reload()
		for index in isPresent do
			fire(source.plotRemoved, index)
		end
		world:restore(plotIndex, world:snapshot(plotIndex))
		for index in isPresent do
			fire(source.plotAdded, index)
		end
		fire(source.snapshotLoaded, plotIndex)
		findDrills()
	end

	local controls: { [string]: any } = {
		stats = FactoryView.stats,
		quality = FactoryView.setQuality,
		reload = reload,
		-- Runs a simulation command.
		apply = function(command)
			world:apply(plotIndex, command)
		end,
		buildingAt = function(floor, x, z)
			local building = world:buildingAt(plotIndex, floor, x, z)
			return if building then building.id else nil
		end,
		-- Runs the factory this many times as fast, or 0 to hold it still.
		speed = function(times: number)
			speed = times
		end,
		-- Where the middle of a cell is.
		cell = function(floor, x, z)
			return WorldConfig.cellToWorld(plotIndex, floor, x, z)
		end,
		ghost = function(typeId, rot, tier, floor, x, z)
			local ghost = FactoryView.ghost(typeId, rot, tier)
			ghost:PivotTo(FactoryView.ghostFrame(plotIndex, typeId, floor, x, z, rot))
			ghost.Parent = workspace
			return ghost
		end,
		cellFromRay = function(origin, direction)
			return { FactoryView.cellFromRay(Ray.new(origin, direction)) }
		end,
		stop = FactoryView.stop,
	}
	local control = Instance.new("BindableFunction")
	control.Name = CONTROL
	control.OnInvoke = function(name: string, ...)
		return controls[name](...)
	end
	control.Parent = workspace
end

-- Returns whether it's on.
function DemoSource.start(): boolean
	if not RunService:IsStudio() or workspace:GetAttribute(ATTRIBUTE) == nil then
		return false
	end
	task.spawn(function()
		local player = Players.LocalPlayer
		while player:GetAttribute("PlotIndex") == nil do
			player:GetAttributeChangedSignal("PlotIndex"):Wait()
		end
		run(player:GetAttribute("PlotIndex") :: number)
	end)
	return true
end

return DemoSource
