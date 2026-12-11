--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Version = require(ReplicatedStorage:WaitForChild("Shared").sim.Version)
local World = require(script.Parent.world.World)

World.start()

print(`[Deepbelt] client boot ok (sim {Version})`)
