--!strict
-- Starts the client's side of the world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CaveProps = require(script.Parent.CaveProps)
local CoreTier = require(script.Parent.CoreTier)
local EventStage = require(script.Parent.EventStage)
local FloorGrid = require(script.Parent.FloorGrid)
local FloorSurface = require(script.Parent.FloorSurface)
local LayerLighting = require(script.Parent.LayerLighting)
local LedgeGate = require(script.Parent.LedgeGate)
local PadGlow = require(script.Parent.PadGlow)
local PadView = require("../camera/PadView")
local PoolFlight = require(script.Parent.PoolFlight)
local Signs = require(script.Parent.Signs)
local Spinners = require(script.Parent.Spinners)
local StarBeacons = require(script.Parent.StarBeacons)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local WorldEffects = require(script.Parent.WorldEffects)

local World = {}

function World.start()
	local remotes = ReplicatedStorage:WaitForChild("WorldRemotes")
	local liftRode = remotes:WaitForChild("LiftRode") :: RemoteEvent
	local onLayer = WorldEffects.start(liftRode)
	PadView.start(liftRode)
	LayerLighting.start(onLayer)
	FloorGrid.start()
	FloorSurface.start()
	CaveProps.start()
	PadGlow.start()
	Spinners.start()
	StarBeacons.start()
	CoreTier.start()
	EventStage.start()
	PoolFlight.start(remotes:WaitForChild("PoolLaunched") :: RemoteEvent)
	LedgeGate.start()
	-- Put back on their deepest open floor after landing on a layer they haven't opened.
	local keptOut = remotes:WaitForChild("KeptOut") :: RemoteEvent
	keptOut.OnClientEvent:Connect(function(layer: number)
		Store.toast(Text.fill(Strings.travel.keptOut, { layer = layer }), "warning", "lock")
	end)
	Signs.start()
end

return World
