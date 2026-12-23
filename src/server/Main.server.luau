--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeaconService = require(script.Parent.play.BeaconService)
local EconomyService = require(script.Parent.play.EconomyService)
local EventService = require(script.Parent.play.EventService)
local FactoryService = require(script.Parent.play.FactoryService)
local LeaderboardService = require(script.Parent.play.LeaderboardService)
local LuckService = require(script.Parent.play.LuckService)
local MiningService = require(script.Parent.play.MiningService)
local OfflineService = require(script.Parent.play.OfflineService)
local PlayDebug = require(script.Parent.play.PlayDebug)
local PlayerData = require(script.Parent.play.PlayerData)
local ProgressService = require(script.Parent.play.ProgressService)
local RecoreService = require(script.Parent.play.RecoreService)
local RushService = require(script.Parent.play.RushService)
local SettingsService = require(script.Parent.play.SettingsService)
local SimDebug = require(script.Parent.sim.SimDebug)
local SimService = require(script.Parent.sim.SimService)
local VeinService = require(script.Parent.play.VeinService)
local Version = require(ReplicatedStorage.Shared.sim.Version)
local World = require(script.Parent.world.World)

-- In an order where each only needs the ones before it. `init` is for listening to the others; `start` is for doing
-- things.
local services: { { init: () -> (), start: () -> () } } = {
	SimService :: any,
	FactoryService,
	EconomyService,
	OfflineService,
	ProgressService,
	RecoreService,
	BeaconService,
	VeinService,
	MiningService,
	RushService,
	EventService,
	LuckService,
	SettingsService,
	LeaderboardService,
	SimDebug,
	PlayDebug,
	-- Last, because the others hear about each player from it.
	PlayerData,
}

for _, service in services do
	service.init()
end
World.start()
for _, service in services do
	service.start()
end

print(`[Deepbelt] server boot ok (sim {Version})`)
