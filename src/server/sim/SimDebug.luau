--!strict
-- Ways for a Studio test to drive the simulation. Does nothing in a live server.
--
-- Invoke ServerStorage.SimDebug with a command's name and its arguments:
--   "build", player, layout name              asks for a DebugLayouts factory as if the player had
--   "state"                                   what the server's simulation is doing
--   "client", player, command, ...            runs one of SimDebugClient's commands on a player's client

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local DebugLayouts = require(script.Parent.DebugLayouts)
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

-- Asks for a DebugLayouts factory as if a player had.
function SimDebug.build(player: Player, name: string)
	local wire = Wire.new(Content)
	local actions = {}
	for _, building in DebugLayouts[name] do
		local command = table.clone(building) :: any
		command.kind = "Place"
		table.insert(actions, wire:pack(command) :: Wire.Command)
	end
	SimService.request(player, { requestId = 0, plot = PlotService.getPlot(player) or 0, actions = actions })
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

function SimDebug.init() end

function SimDebug.start()
	if not RunService:IsStudio() then
		return
	end
	SimService.statsDrained:Connect(countSold)
	Players.PlayerRemoving:Connect(function(player)
		sold[PlotService.getPlot(player) or 0] = nil
	end)

	local remote = Instance.new("RemoteFunction")
	remote.Name = "SimDebugClient"
	remote.Parent = ReplicatedStorage

	local commands: { [string]: (...any) -> any } = {
		build = SimDebug.build,
		state = state,
		client = function(player: Player, ...)
			return remote:InvokeClient(player, ...)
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
