--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Version = require(ReplicatedStorage.Shared.sim.Version)
local World = require(script.Parent.world.World)

World.start()

print(`[Deepbelt] server boot ok (sim {Version})`)
