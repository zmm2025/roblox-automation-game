--!strict
-- Starts the server's side of the world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LiftService = require(script.Parent.LiftService)
local PlotService = require(script.Parent.PlotService)
local PoolService = require(script.Parent.PoolService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local World = {}

local function remoteEvent(name: string, parent: Instance): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = parent
	return event
end

function World.start()
	local remotes = Instance.new("Folder")
	remotes.Name = "WorldRemotes"
	local liftRode = remoteEvent("LiftRode", remotes)
	local travelTo = remoteEvent("TravelTo", remotes)
	local poolLaunched = remoteEvent("PoolLaunched", remotes)
	local keptOut = remoteEvent("KeptOut", remotes)
	remotes.Parent = ReplicatedStorage

	PlotService.start(WorldBuilder.build())
	LiftService.start(liftRode, travelTo, keptOut)
	PoolService.start(poolLaunched)
end

return World
