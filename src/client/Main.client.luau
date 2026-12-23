--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Before anything it measures starts.
require("./FrameProbe").start()

-- The title first, so that it's on screen while everything else starts and the player's things load.
local Opening = require("./opening/Opening")
Opening.start()

local App = require("./ui/App")
local BuildClient = require("./sim/BuildClient")
local BuildMode = require("./build/BuildMode")
local CameraClamp = require("./camera/Clamp")
local Demo = require("./ui/Demo")
local FactoryDemo = require("./factory/DemoSource")
local FactoryView = require("./factory/FactoryView")
local Guide = require("./guide/Guide")
local Inspect = require("./build/Inspect")
local Juice = require("./juice/Juice")
local Play = require("./play/Play")
local SeeThrough = require("./camera/SeeThrough")
local SimClient = require("./sim/SimClient")
local SimDebugClient = require("./sim/SimDebugClient")
local Version = require(ReplicatedStorage.Shared.sim.Version)
local World = require("./world/World")

-- In an order where each only needs the ones before it. `init` is for listening to the others; `start` is for doing
-- things.
local services: { { init: () -> (), start: () -> () } } = { SimClient :: any, BuildClient, SimDebugClient, Play }

for _, service in services do
	service.init()
end
App.start()
Demo.start()
World.start()
if not FactoryDemo.start() then
	FactoryView.start(SimClient :: any)
end
BuildMode.start()
Inspect.start()
Juice.start()
SeeThrough.start()
CameraClamp.start()
Guide.start()
for _, service in services do
	service.start()
end

print(`[Deepbelt] client boot ok (sim {Version})`)
