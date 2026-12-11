--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Version = require(ReplicatedStorage:WaitForChild("Shared").sim.Version)

print(`[Deepbelt] client boot ok (sim {Version})`)
