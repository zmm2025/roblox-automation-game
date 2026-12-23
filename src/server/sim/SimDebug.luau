--!strict
-- Ways for a Studio test to drive the simulation. Does nothing in a live server.
--
-- Invoke ServerStorage.SimDebug with a command's name and its arguments:
--   "build", player, layout name              asks for a DebugLayouts factory, or a list, as if the player had
--   "status", player, floor, x, z             what the building on a cell of their plot is doing, and since which tick
--   "state"                                   what the server's simulation is doing
--   "client", player, command, ...            runs one of SimDebugClient's commands on a player's client
--   "probe", "start" | "stop" | "read"        measures where the server's time goes between frames (FrameProbe);
--                                             the ProbeFrames attribute on workspace starts it with the server

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local DebugLayouts = require(script.Parent.DebugLayouts)
local FrameProbe = require(script.Parent.FrameProbe)
local PlotService = require(script.Parent.Parent.world.PlotService)
local SimService = require(script.Parent.SimService)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Wire = require(ReplicatedStorage.Shared.net.Wire)

local SimDebug = {}

-- How many of each item every plot has sold, by plot index.
local sold: { [number]: { [string]: number } } = {}

local function countSold(plotIndex: number, stats: Types.Stats)
	if next(stats.soldCount) == nil then
		return
	end
	local counts = sold[plotIndex] or {}
	sold[plotIndex] = counts
	for item, variants in stats.soldCount do
		for _, count in variants do
			counts[item] = (counts[item] or 0) + count
		end
	end
end

-- The names of the DebugLayouts factories, in order.
function SimDebug.layouts(): { string }
	local names = {}
	for name in DebugLayouts do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- Asks for a DebugLayouts factory, or a list of buildings, as if a player had. False when there is none of that name.
function SimDebug.build(player: Player, name: string | { Types.LayoutBuilding }): boolean
	local layout: { Types.LayoutBuilding }? = if type(name) == "table" then name else DebugLayouts[name :: string]
	if layout == nil then
		return false
	end
	local wire = Wire.new(Content)
	local actions = {}
	for _, building in layout do
		local command = table.clone(building) :: any
		command.kind = "Place"
		table.insert(actions, wire:pack(command) :: Wire.Command)
	end
	SimService.request(player, { requestId = 0, plot = PlotService.getPlot(player) or 0, actions = actions })
	return true
end

-- Lists rather than tables with number keys, because those can't be passed back.
local function state(): any
	local stats = SimService.stats()
	local world = SimService.world()
	local plots = {}
	for plotIndex, hash in stats.hashes do
		local items = 0
		world:forEachItem(plotIndex, nil, function()
			items += 1
		end)
		table.insert(plots, {
			plot = plotIndex,
			hashTick = hash.tick,
			hash = hash.hash,
			subscribers = hash.subscribers,
			buildings = #world:layout(plotIndex),
			items = items,
			floors = world:floors(plotIndex),
			snapshotBytes = buffer.len(world:snapshot(plotIndex)),
			sold = sold[plotIndex] or {},
		})
	end
	return {
		tick = stats.tick,
		skippedTicks = stats.skippedTicks,
		tickMs = stats.tickSeconds * 1000,
		slowestTickMs = stats.slowestTickSeconds * 1000,
		refusals = SimService.refusals(),
		plots = plots,
	}
end

local remote: RemoteFunction? = nil

-- Shows a line on a player's screen, for a debug command's answer.
function SimDebug.tell(player: Player, text: string)
	if remote then
		task.spawn(function()
			pcall(function()
				(remote :: RemoteFunction):InvokeClient(player, "tell", text)
			end)
		end)
	end
end

function SimDebug.init() end

function SimDebug.start()
	if not RunService:IsStudio() then
		return
	end
	-- Set in Edit mode, it measures from the very start of each playtest.
	if workspace:GetAttribute("ProbeFrames") == true then
		FrameProbe.start()
	end
	SimService.statsDrained:Connect(countSold)
	Players.PlayerRemoving:Connect(function(player)
		sold[PlotService.getPlot(player) or 0] = nil
	end)

	local made = Instance.new("RemoteFunction")
	made.Name = "SimDebugClient"
	made.Parent = ReplicatedStorage
	remote = made

	local commands: { [string]: (...any) -> any } = {
		build = SimDebug.build,
		state = state,
		status = function(player: Player, floor: number, x: number, z: number)
			local plotIndex = PlotService.getPlot(player) or 0
			local building = SimService.world():buildingAt(plotIndex, floor, x, z)
			local status = if building then SimService.world():view(plotIndex, building.id) else "None"
			return { status = status, tick = SimService.tick(), clock = os.clock() }
		end,
		client = function(player: Player, ...)
			return made:InvokeClient(player, ...)
		end,
		probe = function(action: string)
			if action == "start" then
				FrameProbe.start()
			elseif action == "stop" then
				FrameProbe.stop()
			end
			return FrameProbe.read()
		end,
	}
	local debugFunction = Instance.new("BindableFunction")
	debugFunction.Name = "SimDebug"
	debugFunction.OnInvoke = function(command: string, ...)
		return commands[command](...)
	end
	debugFunction.Parent = ServerStorage
end

return SimDebug
