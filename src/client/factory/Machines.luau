--!strict
-- Brings the machines near the player to life: their moving parts, their lights, the marker over one that is stuck, and
-- the pulsing fuel icon over a Generator that has run out.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingModel = require(script.Parent.BuildingModel)
local Icons = require(ReplicatedStorage.Shared.Icons)
local Colors = require(script.Parent.Colors)
local Effects = require(script.Parent.Effects)
local Eye = require(script.Parent.Eye)
local Motion = require(script.Parent.Motion)
local Pieces = require(script.Parent.Pieces)
local PlotView = require(script.Parent.PlotView)
local Pops = require(script.Parent.Pops)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

type Building = PlotView.Building

type Machine = {
	plotIndex: number,
	-- The status shown, and the one that will be if it lasts.
	status: string,
	nextStatus: string,
	nextTicks: number,
	-- How far through a craft it was a tick ago and is now, out of 1,000.
	progressBefore: number,
	progress: number,
	-- How fast it's running, from 0 to 1.
	power: number,
	angle: number,
	-- The brightness its lights were last set to.
	glow: number,
	-- Brightens for a moment, from 0 to 1.
	flash: number,
	slammed: boolean,
	marker: BasePart?,
	fuel: BillboardGui?,
	-- How many ticks it has been looked at, so that nothing is shown before its status is known.
	ticked: number,
}

local Machines = {}

local REACH_STUDS = 120
-- A status has to last this many ticks to be shown.
local STATUS_TICKS = 3
local EASE = 5
local GLOW_STEP = 0.04
local IDLE_GLOW = 0.3
local BLOCKED_GLOW = 0.55
-- How much brighter, and how much faster, a working machine gets at the most power. It goes up in steps.
local POWER_GLOW = 0.45
local POWER_SPIN = 0.6
local POWER_STEPS = 4

-- The share of the most power that the player's factory has, in steps.
local powerShare = 0

-- How much faster each plot's floors run than usual, from a Hyper Vein or Overdrive. Floor 0 is every floor.
local boosts: { [number]: { [number]: number } } = {}
-- A boosted machine flickers brighter, and throws a spark now and then.
local BOOST_GLOW = 0.5
local BOOST_SPARK_SECONDS = 0.7
local BOOST_SPARK = Color3.fromHex("#9ffcff")

local HIDDEN = CFrame.new(0, 10_000, 0)
local MARKER_SIZE = Vector3.new(1.4, 1.4, 1.4)
-- A Generator with nothing to burn says so.
local FUEL_ART = Visuals.needsFuel
local EMPTY = { IdleNoInput = true, WrongItem = true }

local near: { Building } = {}
local folder: Instance? = nil
local spareMarkers: { BasePart } = {}
local spareFuel: { BillboardGui } = {}
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local moved = 0

local function newMarker(): BasePart
	local part = Pieces.block(MARKER_SIZE, Colors.of(Visuals.blocked), Enum.Material.Neon)
	part.Name = "Blocked"
	part.Parent = folder
	return part
end

local function newFuel(): BillboardGui
	local anchor = Instance.new("Attachment")
	anchor.Name = "NeedsFuel"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "NeedsFuel"
	gui.LightInfluence = 0
	gui.MaxDistance = REACH_STUDS
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	gui.Size = UDim2.fromScale(FUEL_ART.studs, FUEL_ART.studs)
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.Size = UDim2.fromScale(1, 1)
	ring.BackgroundColor3 = Color3.fromHex("#2a1440")
	ring.BackgroundTransparency = 0.15
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Color = Colors.of(FUEL_ART.color)
	stroke.Thickness = 3
	stroke.Parent = ring
	ring.Parent = gui
	local art = Icons.get(FUEL_ART.icon)
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.86, 0.86)
	icon.Image = art.Image
	icon.ImageRectOffset = art.ImageRectOffset
	icon.ImageRectSize = art.ImageRectSize
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = ring
	gui.Parent = folder
	return gui
end

local function hideFuel(machine: Machine)
	local fuel = machine.fuel
	if fuel then
		machine.fuel = nil
		fuel.Enabled = false
		table.insert(spareFuel, fuel)
	end
end

-- Over the Generator, pulsing like the stuck marker bobs.
local function showFuel(building: Building, machine: Machine, now: number)
	local fuel = machine.fuel
	if fuel == nil then
		fuel = table.remove(spareFuel) or newFuel()
		machine.fuel = fuel
	end
	local gui = fuel :: BillboardGui
	gui.Enabled = true
	local drawn = building.drawn
	local anchor = gui.Adornee :: Attachment
	anchor.WorldPosition = (drawn.origin * CFrame.new(0, drawn.height + FUEL_ART.studs * 0.7, 0)).Position
	local beat = 0.5 + 0.5 * math.sin(now * 6 + building.key)
	local studs = FUEL_ART.studs * (0.9 + 0.2 * beat)
	gui.Size = UDim2.fromScale(studs, studs)
	local ring = gui:FindFirstChild("Ring") :: Frame
	ring.BackgroundTransparency = 0.35 - 0.25 * beat
end

local function hideMarker(machine: Machine)
	local marker = machine.marker
	if marker then
		machine.marker = nil
		marker.CFrame = HIDDEN
		table.insert(spareMarkers, marker)
	end
end

local function machineOf(building: Building, plotIndex: number): Machine
	local machine: Machine? = building.machine
	if machine == nil then
		local isSeller = building.kind == "seller"
		machine = {
			plotIndex = plotIndex,
			status = if isSeller then "Working" else "IdleNoInput",
			nextStatus = "",
			nextTicks = 0,
			progressBefore = 0,
			progress = 0,
			power = if isSeller then 1 else 0,
			angle = 0,
			glow = 1,
			flash = 0,
			slammed = true,
			marker = nil,
			fuel = nil,
			ticked = 0,
		}
		building.machine = machine
	end
	return machine :: Machine
end

-- Picks the machines to animate again.
function Machines.refresh(views: { [number]: PlotView.PlotView })
	local before = near
	near = {}
	local chosen: { [any]: boolean } = {}
	for _, view in views do
		if view.live then
			for _, building in view.buildings do
				local kind = building.kind
				if
					(kind == "drill" or kind == "machine" or kind == "generator" or kind == "seller")
					and building.floor == Eye.floor
					and (building.centre - Eye.position).Magnitude <= REACH_STUDS
				then
					local machine = machineOf(building, view.plotIndex)
					chosen[machine] = true
					table.insert(near, building)
				end
			end
		end
	end
	for _, building in before do
		if building.machine and not chosen[building.machine] then
			hideMarker(building.machine)
			hideFuel(building.machine)
		end
	end
end

-- The machines being brought to life, for MachineSound to hear. Read it; don't change it. Each one's `machine` has its
-- `status`, its `power` from 0 to 1, and its `progress` through a craft out of 1,000.
function Machines.near(): { Building }
	return near
end

-- Looks at what the machines of one plot are doing, once a tick.
function Machines.tick(world: Sim.World, plotIndex: number)
	for _, building in near do
		local machine: Machine = building.machine
		if machine.plotIndex == plotIndex and building.kind ~= "seller" then
			local status: string, progress = world:view(plotIndex, building.id)
			machine.ticked += 1
			machine.progressBefore = machine.progress
			machine.progress = progress
			if status == machine.status then
				machine.nextTicks = 0
			elseif status == machine.nextStatus then
				machine.nextTicks += 1
				if machine.nextTicks >= STATUS_TICKS then
					machine.status = status
					machine.nextTicks = 0
				end
			else
				machine.nextStatus = status
				machine.nextTicks = 1
			end
		end
	end
end

-- How much of the most power the factory has, from 0 to 1.
function Machines.setPower(share: number)
	powerShare = math.floor(math.clamp(share, 0, 1) * POWER_STEPS) / POWER_STEPS
end

-- Makes a plot's drills and machines look `times` as fast: on one floor, or on all of them with floor 0. 1 is usual.
function Machines.setBoost(plotIndex: number, floor: number, times: number)
	local plot = boosts[plotIndex] or {}
	boosts[plotIndex] = plot
	plot[floor] = if times ~= 1 then times else nil
end

local function boostOf(plotIndex: number, floor: number): number
	local plot = boosts[plotIndex]
	if plot == nil then
		return 1
	end
	return (plot[floor] or 1) * (plot[0] or 1)
end

-- Makes a machine light up for a moment.
function Machines.flash(building: Building)
	if building.machine then
		building.machine.flash = 1
	end
end

-- The same way round as BulkMoveTo takes it.
local function move(part: BasePart, frame: CFrame)
	moved += 1
	parts[moved] = part
	frames[moved] = frame
end

local function setGlow(building: Building, machine: Machine, level: number)
	if math.abs(level - machine.glow) < GLOW_STEP then
		return
	end
	machine.glow = level
	for _, glow in building.drawn.glows do
		glow.part.Color = if level <= 1
			then Colors.scale(glow.color, level)
			else glow.color:Lerp(Color3.new(1, 1, 1), math.min(level - 1, 1))
	end
end

-- Lifts and drops the Geode Cracker's hammer. `alpha` is how far it is from the last tick to the next one.
local function swing(building: Building, machine: Machine, alpha: number)
	local through = machine.progress
	if through < machine.progressBefore then
		-- A new craft started.
		through += 1000
	end
	through = (machine.progressBefore + (through - machine.progressBefore) * alpha) % 1000 / 1000
	local down = Motion.hammer(through) * machine.power
	for _, slider in building.drawn.sliders do
		local at = slider.high + (slider.low - slider.high) * down
		move(slider.part, slider.rest * CFrame.new(slider.axis * at))
	end
	if through < 0.1 then
		if not machine.slammed and machine.power > 0.5 then
			machine.slammed = true
			machine.flash = 1
			Effects.burst(building.drawn.origin * Vector3.new(0, 2.6, 0), Colors.of("#5bffb0"), 9)
		end
	elseif through > 0.5 then
		machine.slammed = false
	end
end

local function showMarker(building: Building, machine: Machine, now: number)
	local marker = machine.marker
	if marker == nil then
		marker = table.remove(spareMarkers) or newMarker()
		machine.marker = marker
	end
	local drawn = building.drawn
	local reach = building.kind == "drill" and 2.6 or 3
	local bob = math.sin(now * 4 + building.key) * 0.3
	local at = drawn.origin
		* BuildingModel.turn(building.rot)
		* CFrame.new(0, drawn.height + 1.6 + bob, -reach)
		* CFrame.Angles(0, now * 2, 0)
		* CFrame.Angles(math.rad(45), 0, math.rad(35.26))
	move(marker :: BasePart, at)
end

function Machines.frame(now: number, dt: number, alphaOf: (plotIndex: number) -> number)
	local last = moved
	moved = 0
	local ease = math.min(dt * EASE, 1)
	for _, building in near do
		local drawn = building.drawn
		if not drawn.destroyed then
			local machine: Machine = building.machine
			local working = machine.status == "Working"
			local boost = if building.kind == "seller" then 1 else boostOf(machine.plotIndex, building.floor)
			machine.power += ((if working then 1 else 0) - machine.power) * ease

			if machine.power > 0.01 and not Pops.has(drawn) then
				local art = Visuals.buildings[building.typeId]
				local spin = art and art.spin or 0
				local speed = spin
					* machine.power
					* (1 + 0.5 * (building.tier - 1))
					* (1 + POWER_SPIN * powerShare)
					* boost
				machine.angle = (machine.angle + speed * dt) % (2 * math.pi)
				for _, spinner in drawn.spinners do
					move(
						spinner.part,
						spinner.spindle * CFrame.fromAxisAngle(spinner.axis, machine.angle) * spinner.back
					)
				end
				if #drawn.sliders > 0 then
					swing(building, machine, alphaOf(machine.plotIndex))
				end
			end

			local blocked = machine.status == "BlockedOutput"
			local resting = if blocked then BLOCKED_GLOW else IDLE_GLOW
			local level = resting + (1 - resting) * machine.power
			if working then
				level += 0.12 * math.sin(now * 5 + building.key) + POWER_GLOW * powerShare
				if boost > 1 then
					level += BOOST_GLOW * (0.75 + 0.25 * math.sin(now * 14 + building.key))
					local beat = (now + building.key * 0.13) % BOOST_SPARK_SECONDS
					if beat < dt then
						Effects.burst(drawn.origin.Position + Vector3.yAxis * (drawn.height + 0.5), BOOST_SPARK, 5)
					end
				end
			end
			if machine.flash > 0 then
				machine.flash = math.max(machine.flash - dt * 5, 0)
				level += 0.8 * machine.flash
			end
			setGlow(building, machine, level)

			if blocked and building.floor == Eye.floor then
				showMarker(building, machine, now)
			else
				hideMarker(machine)
			end
			local empty = building.kind == "generator" and EMPTY[machine.status] and machine.ticked > STATUS_TICKS
			if empty and building.floor == Eye.floor then
				showFuel(building, machine, now)
			else
				hideFuel(machine)
			end
		end
	end
	for i = moved + 1, last do
		parts[i] = nil :: any
		frames[i] = nil :: any
	end
	if moved > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Machines.start(parent: Instance)
	folder = parent
end

function Machines.stop()
	table.clear(near)
	table.clear(boosts)
	table.clear(spareMarkers)
	table.clear(spareFuel)
	table.clear(parts)
	table.clear(frames)
	moved = 0
	folder = nil
end

return Machines
