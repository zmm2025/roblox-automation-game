--!strict
-- Reads how much power the player's factory has from the client's copy of the simulation, for the meter and the
-- machines' lights. When it first reaches the most it can, a surge runs across the floor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Parent.factory.Colors)
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Machines = require(script.Parent.Parent.factory.Machines)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local PowerWatch = {}

local CHECK_SECONDS = 0.25
-- The rings of the surge: how many, how far apart in time, and how big the first is, in studs.
local RINGS = 5
local RING_SECONDS = 0.18
local RING_STUDS = 30
-- The middle of a floor, in cells.
local MIDDLE = WorldConfig.FLOOR_SIZE / WorldConfig.CELL / 2 - 0.5

-- How many steps the meter rises in, from nothing to the most.
local STEPS = 4

-- Whether the power was at its most when last looked at, and whether it has surged since the player joined.
local wasFull = false
local hasSurged = false
-- The meter's step when last looked at.
local lastStep = 0

-- Rings of light run out across a floor, with sparks along them. `color` is "#rrggbb".
function PowerWatch.pulse(plotIndex: number, floor: number, hex: string)
	local middle = WorldConfig.cellToWorld(plotIndex, floor, MIDDLE, MIDDLE).Position + Vector3.yAxis
	local color = Colors.glow(hex)
	for ring = 1, RINGS do
		task.delay((ring - 1) * RING_SECONDS, function()
			Effects.ring(middle, color, RING_STUDS * ring)
			for spoke = 1, 8 do
				local angle = spoke / 8 * 2 * math.pi
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) * RING_STUDS * ring * 0.5
				Effects.burst(middle + out, color, 6, true)
			end
		end)
	end
end

-- A ring of light runs out across the floor the player stands on, with sparks along it.
function PowerWatch.surge(plotIndex: number, floor: number)
	PowerWatch.pulse(plotIndex, floor, Visuals.surge)
	Cues.play("PowerSurge")
	Store.surge()
	Store.toast(Strings.power.surge, "rare", "bolt")
end

-- Whether a plot has a Generator, so that the meter can say it needs fuel.
local function hasGenerator(plotIndex: number): boolean
	local found = false
	SimClient.world():forEachBuilding(plotIndex, function(building)
		found = found or building.typeId == "generator"
	end)
	return found
end

local function check()
	local plotIndex = SimClient.localPlot()
	if plotIndex == nil or not SimClient.isSubscribed(plotIndex) then
		return
	end
	local boost, most = SimClient.world():power(plotIndex)
	-- Only once there's a Generator: before that, the meter would only be clutter.
	Store.setPower(if boost > 0 or hasGenerator(plotIndex) then { boost = boost, max = most } else nil)
	Machines.setPower(if most > 0 then boost / most else 0)
	local step = if most > 0 then math.floor(math.min(boost, most) * STEPS / most) else 0
	if step > lastStep and step < STEPS then
		Cues.play("PowerUp")
	end
	lastStep = step
	local isFull = most > 0 and boost >= most
	if isFull and not wasFull and not hasSurged then
		hasSurged = true
		PowerWatch.surge(plotIndex, Store.currentFloor())
	end
	wasFull = isFull
end

function PowerWatch.start()
	task.spawn(function()
		while true do
			check()
			task.wait(CHECK_SECONDS)
		end
	end)
end

return PowerWatch
