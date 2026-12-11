--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SimDebug = require(script.Parent.sim.SimDebug)
local SimService = require(script.Parent.sim.SimService)
local Version = require(ReplicatedStorage.Shared.sim.Version)
local World = require(script.Parent.world.World)

-- In an order where each only needs the ones before it. `init` is for listening to the others; `start` is for doing
-- things.
local services: { { init: () -> (), start: () -> () } } = { SimService :: any, SimDebug }

for _, service in services do
	service.init()
end
World.start()
for _, service in services do
	service.start()
end

print(`[Deepbelt] server boot ok (sim {Version})`)
