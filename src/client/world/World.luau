--!strict
-- Starts the client's side of the world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CaveProps = require(script.Parent.CaveProps)
local FloorGrid = require(script.Parent.FloorGrid)
local LayerLighting = require(script.Parent.LayerLighting)
local PoolFlight = require(script.Parent.PoolFlight)
local Spinners = require(script.Parent.Spinners)
local WorldEffects = require(script.Parent.WorldEffects)

local World = {}

function World.start()
	local remotes = ReplicatedStorage:WaitForChild("WorldRemotes")
	local onLayer = WorldEffects.start(remotes:WaitForChild("LiftRode") :: RemoteEvent)
	LayerLighting.start(onLayer)
	FloorGrid.start()
	CaveProps.start()
	Spinners.start()
	PoolFlight.start(remotes:WaitForChild("PoolLaunched") :: RemoteEvent)
end

return World
