--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local App = require("./ui/App")
local Demo = require("./ui/Demo")
local FactoryDemo = require("./factory/DemoSource")
local Version = require(ReplicatedStorage.Shared.sim.Version)
local World = require("./world/World")

App.start()
Demo.start()
World.start()
FactoryDemo.start()

print(`[Deepbelt] client boot ok (sim {Version})`)
