--!strict
-- Starts the client's side of the world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CaveProps = require(script.Parent.CaveProps)
local CoreTier = require(script.Parent.CoreTier)
local EventStage = require(script.Parent.EventStage)
local FloorGrid = require(script.Parent.FloorGrid)
local LayerLighting = require(script.Parent.LayerLighting)
local PoolFlight = require(script.Parent.PoolFlight)
local Signs = require(script.Parent.Signs)
local Spinners = require(script.Parent.Spinners)
local StarBeacons = require(script.Parent.StarBeacons)
local WorldEffects = require(script.Parent.WorldEffects)

local World = {}

function World.start()
	local remotes = ReplicatedStorage:WaitForChild("WorldRemotes")
	local onLayer = WorldEffects.start(remotes:WaitForChild("LiftRode") :: RemoteEvent)
	LayerLighting.start(onLayer)
	FloorGrid.start()
	CaveProps.start()
	Spinners.start()
	StarBeacons.start()
	CoreTier.start()
	EventStage.start()
	PoolFlight.start(remotes:WaitForChild("PoolLaunched") :: RemoteEvent)
	Signs.start()
end

return World
