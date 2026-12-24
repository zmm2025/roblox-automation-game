--!strict
-- Brings the machines near the player to life: their moving parts, their lights, the badge over one that has stopped
-- (saying why), the arrow out of its front, the marker where its line stops, and the pulsing fuel icon over a Generator
-- that has run out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BadgeLift = require(script.Parent.BadgeLift)
local BuildingModel = require(script.Parent.BuildingModel)
local Icons = require(ReplicatedStorage.Shared.Icons)
local Colors = require(script.Parent.Colors)
local Effects = require(script.Parent.Effects)
local Eye = require(script.Parent.Eye)
local FirstTrip = require(script.Parent.FirstTrip)
local Motion = require(script.Parent.Motion)
local Pieces = require(script.Parent.Pieces)
local PlotView = require(script.Parent.PlotView)
local Pops = require(script.Parent.Pops)
local Kinds = require(script.Parent.Kinds)
local Preview = require(script.Parent.Parent.build.Preview)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Stall = require(script.Parent.Stall)
local SoftGlow = require(script.Parent.SoftGlow)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Trace = require(script.Parent.Parent.guide.Trace)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local WorldLabels = require("../ui/WorldLabels")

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
	badge: BillboardGui?,
	arrow: { BasePart }?,
	fuel: BillboardGui?,
	-- Its Mk, over an upgraded one in build mode.
	tierTag: BillboardGui?,
	-- How many ticks it has been looked at, so that nothing is shown before its status is known.
	ticked: number,
	-- What it has been doing lately, which says why it has stopped, if it has, and the item that is about.
	watch: Stall.Watch,
	reason: Stall.Reason?,
	item: string?,
	-- On the player's own plot: whether anything takes what it puts out, and where its line stops, as of `tracedTick`.
	taken: boolean?,
	broken: Trace.Break?,
	tracedTick: number,
	-- It says nothing about needing input until this os.clock(), while its first items may still be on their way: it was
	-- put down or joined to a line not long ago. Whether anything fed it when its line was last looked at, if it was.
	quietUntil: number,
	fed: boolean?,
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
-- A working machine's glow breathes this much, this fast in radians a second. Over full brightness a glow goes towards
-- white, and never more than this far, so nothing on the floor flashes white.
local WORK_BREATH, WORK_PULSE = 0.06, 2.5
local MOST_WHITE = 0.3
-- How much a machine lights up when something is sold into it, and when the Geode Cracker's hammer lands.
local SOLD_FLASH = 0.3
local SLAM_FLASH = 0.45

-- The share of the most power that the player's factory has, in steps.
local powerShare = 0

-- How much faster each plot's floors run than usual, from a Hyper Vein or Overdrive. Floor 0 is every floor.
local boosts: { [number]: { [number]: number } } = {}
-- A boosted machine glows brighter, breathing slowly, and throws a spark now and then. It never flickers.
local BOOST_GLOW = 0.3
local BOOST_BREATH = 2.4
local BOOST_SPARK_SECONDS = 0.7
local BOOST_SPARK = Color3.fromHex("#9ffcff")

local HIDDEN = CFrame.new(0, 10_000, 0)
-- How often a stopped machine's line is followed again, in ticks.
local TRACE_TICKS = 10
-- The badge over a stopped machine, in studs, and its icon alone, for a machine that is only suffering from a break
-- marked somewhere else.
local BADGE_STUDS = Vector2.new(9.5, 2)
local ICON_STUDS = 2
-- How much of its spot a badge's picture takes, and of its ring the fuel's.
local BADGE_ART = 0.9
local FUEL_SHARE = 0.86
-- How far over the top of a machine, including hardware, the foot of its status badge floats, at the least: from a
-- camera below the top it floats higher, by riseFor.
local BADGE_LIFT = 0.8
-- The arrow out of the front.
local ARROW_SIZE = Vector3.new(0.45, 0.3, 1.7)
local ARROW_COLOR = Color3.fromHex("#f4ff3b")
-- The soft pool of light where a line stops, across. Wider than a ring was, as its edge fades away.
local BREAK_STUDS = 5
-- The soft square over the top of a machine that stands where a line stops, across, how far over its top, and how
-- see-through its middle and outer circles are: stronger than the floor's, as it lies on bright paint, not the floor.
local OVER_STUDS = 5
local OVER_STRONG = 0.55
local OVER_FAINT = 0.88
local OVER_LIFT = 0.3
-- Taller than any machine: what stands higher, such as a Lift's tube, has no top a mark could be seen on.
local OVER_MOST = 16
local MOST_BREAKS = 4
-- The words over it, in studs. It can be seen from anywhere on the floor, through anything.
local BREAK_LABEL = Vector2.new(9, 1.7)
local BREAK_REACH_STUDS = 400
local BREAK_MIN_PIXELS = 34
-- A Generator with nothing to burn says so.
local FUEL_ART = Visuals.needsFuel
local EMPTY = { IdleNoInput = true, WrongItem = true }

local near: { Building } = {}
local folder: Instance? = nil
local spareBadges: { BillboardGui } = {}
local spareArrows: { { BasePart } } = {}
local spareFuel: { BillboardGui } = {}
local spareTags: { BillboardGui } = {}
-- The Mk over an upgraded building in build mode, in studs.
local TAG_STUDS = Vector2.new(3.4, 1.5)
-- `glow` lies on the floor; `over` is a soft square drawn just over the top of what stands on the cell, when something
-- does, since the floor there can't be seen.
type BreakMark = { glow: SoftGlow.Glow, over: SoftGlow.Glow, gui: BillboardGui }
local breakMarks: { BreakMark } = {}
-- The plots as last refreshed, to find what stands where a line stops.
local viewsNow: { [number]: PlotView.PlotView } = {}
-- Where the lines of the player's own stopped machines stop, on the floor in sight, as of the last frame.
export type Shown = { plotIndex: number, floor: number, x: number, z: number, at: Vector3 }
local shownBreaks: { Shown } = {}
-- The models that are faded out of the camera's way, which show the arrow out of their front, and how much of that arrow
-- has gone, from 0 to 1.
local faded: { [Instance]: number? } = {}
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local moved = 0

local function round(parent: Instance, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
end

local function label(name: string, parent: Instance): TextLabel
	local words = Instance.new("TextLabel")
	words.Name = name
	words.BackgroundTransparency = 1
	words.FontFace = Theme.fonts.display
	words.TextColor3 = Color3.new(1, 1, 1)
	words.TextScaled = true
	words.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromHex("#1a0d2b")
	stroke.Thickness = 2
	stroke.Parent = words
	return words
end

-- A pill with an icon on the left and a few words, over a machine that has stopped.
local function newBadge(): BillboardGui
	local anchor = Instance.new("Attachment")
	anchor.Name = "Stalled"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "Stalled"
	gui.LightInfluence = 0
	gui.MaxDistance = REACH_STUDS
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	gui.Size = UDim2.fromScale(BADGE_STUDS.X, BADGE_STUDS.Y)
	-- It stands on its anchor, so that however big it is drawn, it never reaches down into the machine.
	gui.SizeOffset = Vector2.new(0, 0.5)
	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.AnchorPoint = Vector2.new(0.5, 0.5)
	pill.Position = UDim2.fromScale(0.5, 0.5)
	pill.Size = UDim2.fromScale(1, 1)
	pill.BackgroundColor3 = Color3.fromHex("#2a1440")
	pill.BackgroundTransparency = 0.1
	round(pill, UDim.new(1, 0))
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Ring"
	stroke.Thickness = 3
	stroke.Parent = pill
	pill.Parent = gui
	-- The icon: a picture, two bars for a jam, or a mark.
	local spot = Instance.new("Frame")
	spot.Name = "Spot"
	spot.BackgroundTransparency = 0
	spot.Position = UDim2.fromScale(0.02, 0.06)
	spot.Size = UDim2.fromScale(0.2, 0.88)
	round(spot, UDim.new(1, 0))
	spot.Parent = pill
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = spot
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Size = UDim2.fromScale(BADGE_ART, BADGE_ART)
	art.ScaleType = Enum.ScaleType.Fit
	art.Parent = spot
	-- A pause sign: two chunky rounded bars, as wide apart as they are wide.
	for i = 1, 2 do
		local bar = Instance.new("Frame")
		bar.Name = "Bar" .. i
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(if i == 1 then 0.36 else 0.64, 0.5)
		bar.Size = UDim2.fromScale(0.18, 0.54)
		bar.BackgroundColor3 = Color3.fromHex("#2a1440")
		bar.BorderSizePixel = 0
		round(bar, UDim.new(0.4, 0))
		bar.Parent = spot
	end
	-- White with a dark edge, so it reads on the spot's colour.
	local mark = label("Mark", spot)
	mark.Size = UDim2.fromScale(1, 1)
	local words = label("Words", pill)
	words.Position = UDim2.fromScale(0.25, 0.12)
	words.Size = UDim2.fromScale(0.72, 0.76)
	words.TextXAlignment = Enum.TextXAlignment.Left
	gui.Parent = folder
	WorldLabels.add(gui, BADGE_STUDS.X, BADGE_STUDS.Y, WorldLabels.BADGE)
	return gui
end

local function newArrow(): { BasePart }
	local arrow: { BasePart } = {}
	for i = 1, 2 do
		local part = Pieces.block(ARROW_SIZE, ARROW_COLOR, Enum.Material.Neon)
		part.Name = "OutputArrow"
		part.Transparency = 0.1
		part.CFrame = HIDDEN
		part.Parent = folder
		arrow[i] = part
	end
	return arrow
end

-- A soft pool of light on the floor and a few words over it, pulsing, where a line stops. It shows through the Core and
-- the machines in front of it, and has no edge: never a ring with a line round it.
local function newBreak(): BreakMark
	local glow = SoftGlow.new(Colors.of(Visuals.lineBreak))
	local ring = glow.part
	ring.Name = "LineBreak"
	ring.CFrame = HIDDEN
	ring.Parent = folder
	local over = SoftGlow.new(Colors.of(Visuals.lineBreak), SoftGlow.SQUARE, OVER_STRONG, OVER_FAINT)
	over.part.Name = "LineBreakOver"
	over.part.CFrame = HIDDEN
	over.part.Parent = folder
	local gui = Instance.new("BillboardGui")
	gui.Name = "LineBreak"
	gui.LightInfluence = 0
	gui.MaxDistance = REACH_STUDS
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = true
	gui.Adornee = ring
	gui.MaxDistance = BREAK_REACH_STUDS
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	gui.Enabled = false
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Colors.of(Visuals.lineBreak)
	round(back, UDim.new(1, 0))
	back.Parent = gui
	local words = label("Words", back)
	words.Position = UDim2.fromScale(0.05, 0.1)
	words.Size = UDim2.fromScale(0.9, 0.8)
	gui.Parent = folder
	WorldLabels.add(gui, BREAK_LABEL.X, BREAK_LABEL.Y, WorldLabels.BREAK, BREAK_MIN_PIXELS)
	return { glow = glow, over = over, gui = gui }
end

-- How high the top of what stands on a cell is over its floor, or nil when nothing stands there that a mark over it
-- could be seen on. `at` is the cell's middle on its floor.
local function standingOn(plotIndex: number, floor: number, x: number, z: number, at: CFrame): number?
	local view = viewsNow[plotIndex]
	local info = if view then view.world:buildingAt(plotIndex, floor, x, z) else nil
	local building = if view and info then PlotView.find(view, info.id) else nil
	if building == nil then
		return nil
	end
	local drawn = building.drawn
	-- How high the cell's floor is over the building's origin: a Lift's origin can be on its other floor.
	local rise = at.Position.Y - drawn.origin.Position.Y
	local models: { BadgeLift.Standing } = {}
	for _, shape in drawn.shapes do
		local here = (drawn.origin * shape.at):PointToObjectSpace(at.Position)
		table.insert(models, { boxes = shape.boxes, x = here.X, z = here.Z, base = shape.at.Y - rise })
	end
	return BadgeLift.topOn(models, WorldConfig.CELL / 2, WorldConfig.FLOOR_HEIGHT / 2, OVER_MOST)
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
	icon.Position = Icons.centred(FUEL_ART.icon, FUEL_SHARE)
	icon.Size = UDim2.fromScale(FUEL_SHARE, FUEL_SHARE)
	icon.Image = art.Image
	icon.ImageRectOffset = art.ImageRectOffset
	icon.ImageRectSize = art.ImageRectSize
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = ring
	gui.Parent = folder
	WorldLabels.add(gui, FUEL_ART.studs, FUEL_ART.studs, WorldLabels.ICON)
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

-- How much higher than usual the badges over a machine float, so that none of its parts hides them from the camera.
local function riseFor(drawn: BuildingModel.BuildingModel): number
	local camera = workspace.CurrentCamera.CFrame.Position
	local rise = 0
	for _, shape in drawn.shapes do
		local space = drawn.origin * shape.at
		local foot = drawn.crown + BADGE_LIFT - shape.at.Y
		rise = math.max(rise, BadgeLift.over(space:PointToObjectSpace(camera) :: any, shape.boxes, foot))
	end
	return rise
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
	anchor.WorldPosition = (drawn.origin * CFrame.new(0, drawn.crown + riseFor(drawn) + FUEL_ART.studs * 0.7, 0)).Position
	local beat = 0.5 + 0.5 * math.sin(now * 6 + building.key)
	local studs = FUEL_ART.studs * (0.9 + 0.2 * beat)
	WorldLabels.resize(gui, studs, studs)
	local ring = gui:FindFirstChild("Ring") :: Frame
	ring.BackgroundTransparency = 0.35 - 0.25 * beat
end

-- A pill in the Mk's colour with its number, over an upgraded building while the player builds.
local function newTag(): BillboardGui
	local anchor = Instance.new("Attachment")
	anchor.Name = "TierTag"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "TierTag"
	gui.LightInfluence = 0
	gui.MaxDistance = REACH_STUDS
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	round(back, UDim.new(1, 0))
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromHex("#1a0d2b")
	stroke.Thickness = 3
	stroke.Parent = back
	back.Parent = gui
	local words = label("Words", back)
	words.Position = UDim2.fromScale(0.1, 0.1)
	words.Size = UDim2.fromScale(0.8, 0.8)
	gui.Parent = folder
	WorldLabels.add(gui, TAG_STUDS.X, TAG_STUDS.Y, WorldLabels.ICON)
	return gui
end

local function hideTag(machine: Machine)
	local tag = machine.tierTag
	if tag then
		machine.tierTag = nil
		tag.Enabled = false
		table.insert(spareTags, tag)
	end
end

local function showTag(building: Building, machine: Machine)
	local tag = machine.tierTag
	if tag == nil then
		tag = table.remove(spareTags) or newTag()
		machine.tierTag = tag
	end
	local gui = tag :: BillboardGui
	local tier = math.min(building.tier, #Visuals.tierColors)
	if gui:GetAttribute("Tier") ~= tier then
		gui:SetAttribute("Tier", tier)
		local back = gui:FindFirstChild("Back") :: Frame
		back.BackgroundColor3 = Colors.of(Visuals.tierColors[tier]);
		(back:FindFirstChild("Words") :: TextLabel).Text = Strings.tiers.short[building.tier] or ""
	end
	gui.Enabled = true
	local drawn = building.drawn
	local anchor = gui.Adornee :: Attachment
	anchor.WorldPosition = (drawn.origin * CFrame.new(0, drawn.height + riseFor(drawn) + 3.4, 0)).Position
end

local function hideBadge(machine: Machine)
	local badge = machine.badge
	if badge then
		machine.badge = nil
		badge.Enabled = false
		table.insert(spareBadges, badge)
	end
end

local function hideArrow(machine: Machine)
	local arrow = machine.arrow
	if arrow then
		machine.arrow = nil
		for _, part in arrow do
			part.CFrame = HIDDEN
		end
		table.insert(spareArrows, arrow)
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
			badge = nil,
			arrow = nil,
			fuel = nil,
			tierTag = nil,
			ticked = 0,
			watch = Stall.watch(),
			reason = nil,
			item = nil,
			taken = nil,
			broken = nil,
			tracedTick = -TRACE_TICKS,
			quietUntil = 0,
			fed = nil,
		}
		building.machine = machine
	end
	return machine :: Machine
end

-- The layout version of each plot whose lines were last looked at for how soon their machines' first items come.
local tripVersions: { [number]: number } = {}

-- Looks again at how soon the first items of the machines in sight can come, on plots built on since the last look.
local function lookAtLines(views: { [number]: PlotView.PlotView })
	local now = os.clock()
	for _, view in views do
		local unknown = false
		for _, building in near do
			local machine: Machine? = building.machine
			if
				machine
				and machine.plotIndex == view.plotIndex
				and building.kind == "machine"
				and machine.fed == nil
			then
				unknown = true
			end
		end
		if view.live and (unknown or tripVersions[view.plotIndex] ~= view.version) then
			tripVersions[view.plotIndex] = view.version
			local arrivals = FirstTrip.arrivals(Preview.new(view.world, view.plotIndex))
			for _, building in near do
				local machine: Machine? = building.machine
				if machine and machine.plotIndex == view.plotIndex and building.kind == "machine" then
					FirstTrip.hold(machine, building.placedAt, arrivals[building.id], now)
				end
			end
		end
	end
end

-- Picks the machines to animate again.
function Machines.refresh(views: { [number]: PlotView.PlotView })
	viewsNow = views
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
	lookAtLines(views)
	for _, building in before do
		if building.machine and not chosen[building.machine] then
			hideBadge(building.machine)
			hideArrow(building.machine)
			hideFuel(building.machine)
			hideTag(building.machine)
		end
	end
end

-- Says that a building's model is faded out of the camera's way, and how much of the arrow out of its front has gone
-- with it, from 0 to 1, or nil once it isn't faded any more.
function Machines.setFaded(model: Instance, arrowGone: number?)
	faded[model] = arrowGone
end

-- The machines being brought to life, for MachineSound to hear. Read it; don't change it. Each one's `machine` has its
-- `status`, its `power` from 0 to 1, and its `progress` through a craft out of 1,000.
function Machines.near(): { Building }
	return near
end

-- What a drill or machine near the player has been doing lately, if it is near enough to be watched.
function Machines.watchOf(plotIndex: number, id: number): Stall.Watch?
	for _, building in near do
		local machine: Machine? = building.machine
		if machine and machine.plotIndex == plotIndex and building.id == id and machine.ticked > STATUS_TICKS then
			return machine.watch
		end
	end
	return nil
end

local function isOwnPlot(plotIndex: number): boolean
	local player = Players.LocalPlayer
	return player ~= nil and player:GetAttribute("PlotIndex") == plotIndex
end

-- Looks at what the machines of one plot are doing, once a tick.
function Machines.tick(world: Sim.World, plotIndex: number)
	local preview: Preview.Preview? = nil
	for _, building in near do
		local machine: Machine = building.machine
		if machine.plotIndex == plotIndex and building.kind ~= "seller" then
			local status: string, progress, _, _, item: string? = world:view(plotIndex, building.id)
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

			-- Only the player's own lines are followed: that's where they can fix them.
			local stopped = machine.status == "BlockedOutput"
			if stopped and isOwnPlot(plotIndex) then
				if machine.ticked - machine.tracedTick >= TRACE_TICKS then
					machine.tracedTick = machine.ticked
					preview = preview or Preview.new(world, plotIndex)
					local here = (preview :: Preview.Preview):building(building.id)
					local line = here and Trace.follow(preview :: Preview.Preview, here)
					machine.taken = if line then line.taken else nil
					machine.broken = if line then line.broken else nil
				end
			elseif not stopped then
				machine.taken = nil
				machine.broken = nil
				machine.tracedTick = -TRACE_TICKS
			end
			-- The simulation names an item it can't use whatever it is doing, and one it is short of only when idle.
			local idle = status == "IdleNoInput"
			if status == "Working" then
				-- Its first items are here.
				machine.quietUntil = 0
			end
			Stall.step(machine.watch, {
				kind = building.kind,
				status = machine.status,
				working = status == "Working",
				taken = machine.taken,
				refused = if idle then nil else item,
				needs = if idle then item else nil,
				new = os.clock() < machine.quietUntil,
			})
			local shown = machine.ticked > STATUS_TICKS
			machine.reason = if shown then machine.watch.reason else nil
			machine.item = if shown then machine.watch.item else nil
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

-- Something was sold into a machine, such as a Cash Portal: it lights up a little, for a moment.
function Machines.sold(building: Building)
	if building.machine then
		building.machine.flash = math.max(building.machine.flash, SOLD_FLASH)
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
			else glow.color:Lerp(Color3.new(1, 1, 1), math.min(level - 1, MOST_WHITE))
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
			machine.flash = SLAM_FLASH
			Effects.burst(building.drawn.origin * Vector3.new(0, 4.4, -0.47), Colors.of("#5bffb0"), 9)
		end
	elseif through > 0.5 then
		machine.slammed = false
	end
end

local function wordsFor(machine: Machine): string
	local reason: string = machine.reason or ""
	local item = machine.item
	if item and (reason == "needsItem" or reason == "wrongItem") then
		local name = (Strings.status.many :: any)[item] or (Strings.items :: any)[item].name
		return Text.fill((Strings.status :: any)[reason], { item = name })
	end
	return (Strings.status :: any)[reason]
end

-- `compact` draws the icon alone, for a machine that only suffers from a break that is marked where it is.
local function showBadge(building: Building, machine: Machine, now: number, compact: boolean)
	local badge = machine.badge
	if badge == nil then
		badge = table.remove(spareBadges) or newBadge()
		machine.badge = badge
	end
	local gui = badge :: BillboardGui
	-- Only the nearest few, and the one under the pointer, have their words.
	compact = compact or not WorldLabels.wordy(gui)
	local pill = gui:FindFirstChild("Pill") :: Frame
	local spot = pill:FindFirstChild("Spot") :: Frame
	local reason: string = machine.reason or ""
	local item = if reason == "needsItem" or reason == "wrongItem" then machine.item else nil
	local color = if reason == "needsItem" and item
		then Colors.of(Visuals.items[item].color)
		else Colors.of((Visuals.stalls :: any)[reason])
	local key = `{reason}{item or ""}{compact}`
	if gui:GetAttribute("Reason") ~= key then
		gui:SetAttribute("Reason", key)
		local words = pill:FindFirstChild("Words") :: TextLabel
		words.Visible = not compact
		spot.Position = if compact then UDim2.fromScale(0.08, 0.08) else UDim2.fromScale(0.02, 0.06)
		spot.Size = if compact then UDim2.fromScale(0.84, 0.84) else UDim2.fromScale(0.2, 0.88)
		if compact then
			WorldLabels.resize(gui, ICON_STUDS, ICON_STUDS, WorldLabels.ICON)
		else
			WorldLabels.resize(gui, BADGE_STUDS.X, BADGE_STUDS.Y, WorldLabels.BADGE)
		end
		local art = spot:FindFirstChild("Art") :: ImageLabel
		local picture = if reason == "notConnected" then "belt" else item
		art.Visible = picture ~= nil
		if picture then
			local icon = Icons.get(picture)
			art.Position = Icons.centred(picture, BADGE_ART)
			art.Image = icon.Image
			art.ImageRectOffset = icon.ImageRectOffset
			art.ImageRectSize = icon.ImageRectSize
		end
		local jammed = reason == "outputBlocked" or reason == "paused"
		(spot:FindFirstChild("Bar1") :: Frame).Visible = jammed;
		(spot:FindFirstChild("Bar2") :: Frame).Visible = jammed
		local mark = spot:FindFirstChild("Mark") :: TextLabel
		mark.Text = if picture == nil and reason == "noInput" then Strings.status.unknown else ""
		spot.BackgroundColor3 = if picture then Color3.fromHex("#fff6e0") else color;
		(pill:FindFirstChild("Ring") :: UIStroke).Color = color
		words.Text = wordsFor(machine)
	end
	gui.Enabled = true
	local drawn = building.drawn
	local bob = math.sin(now * 3 + building.key) * 0.15
	local anchor = gui.Adornee :: Attachment
	-- Above the highest part of the upgraded machine, and higher from a camera below its top.
	anchor.WorldPosition = (drawn.origin * CFrame.new(0, drawn.crown + BADGE_LIFT + riseFor(drawn) + bob, 0)).Position
	local beat = 0.5 + 0.5 * math.sin(now * 5 + building.key);
	(pill:FindFirstChild("Ring") :: UIStroke).Thickness = 2 + 2 * beat
end

-- Two bars that make a chevron, just past the front of a drill or machine, sliding outwards. `gone` is how much of it
-- has faded out, from 0 to 1.
local function showArrow(building: Building, machine: Machine, now: number, stalled: boolean, gone: number)
	local arrow = machine.arrow
	if arrow == nil then
		arrow = table.remove(spareArrows) or newArrow()
		machine.arrow = arrow
	end
	local _, depth = Kinds.size(building.typeId, 0)
	local slide = (now * 1.6 + building.key * 0.1) % 1
	local reach = depth * WorldConfig.CELL / 2 + 0.6 + slide * 1.2
	local at = building.drawn.origin * BuildingModel.turn(building.rot) * CFrame.new(0, 1.2, -reach)
	local color = if stalled then Colors.of(Visuals.stalls.outputBlocked) else ARROW_COLOR
	local bars = arrow :: { BasePart }
	for _, part in bars do
		if part.Color ~= color then
			part.Color = color
		end
		part.Transparency = 0.1 + 0.6 * slide
		part.LocalTransparencyModifier = gone
	end
	move(bars[1], at * CFrame.new(-0.5, 0, 0) * CFrame.Angles(0, -math.pi / 4, 0))
	move(bars[2], at * CFrame.new(0.5, 0, 0) * CFrame.Angles(0, math.pi / 4, 0))
end

-- The rings where the lines of the stopped machines in sight stop, one to a cell.
local function showBreaks(now: number)
	local shown = 0
	local seen: { [number]: boolean } = {}
	table.clear(shownBreaks)
	for _, building in near do
		local machine: Machine = building.machine
		local broken = machine.broken
		local stopped = machine.reason == "notConnected" or machine.reason == "outputBlocked"
		if broken and stopped and broken.floor == Eye.floor and shown < MOST_BREAKS then
			local key = (broken.floor * 1000 + broken.x) * 1000 + broken.z
			if not seen[key] then
				seen[key] = true
				shown += 1
				local mark = breakMarks[shown] or newBreak()
				breakMarks[shown] = mark
				local beat = 0.5 + 0.5 * math.sin(now * 6)
				local at = WorldConfig.cellToWorld(machine.plotIndex, broken.floor, broken.x, broken.z)
				local studs = BREAK_STUDS * (0.85 + 0.3 * beat)
				-- On the floor, or just over the top of a machine standing there, where it can be seen.
				local top = standingOn(machine.plotIndex, broken.floor, broken.x, broken.z, at)
				local lit, hidden = if top then mark.over else mark.glow, if top then mark.glow else mark.over
				local size = if top then OVER_STUDS * (0.85 + 0.3 * beat) else studs
				lit.part.Size = Vector3.new(size, SoftGlow.THICK, size)
				move(lit.part, at * CFrame.new(0, if top then top + OVER_LIFT else 0.35, 0))
				move(hidden.part, HIDDEN)
				mark.gui.Adornee = lit.part
				local back = mark.gui:FindFirstChild("Back") :: Frame
				local words = back:FindFirstChild("Words") :: TextLabel
				words.Text = (Strings.status.breaks :: any)[broken.kind]
				-- Only the nearest few say what is wrong: the rest keep their ring.
				back.Visible = WorldLabels.wordy(mark.gui)
				mark.gui.Enabled = true
				table.insert(shownBreaks, {
					plotIndex = machine.plotIndex,
					floor = broken.floor,
					x = broken.x,
					z = broken.z,
					at = at.Position,
				})
			end
		end
	end
	for i = shown + 1, #breakMarks do
		local mark = breakMarks[i]
		if mark.gui.Enabled then
			mark.gui.Enabled = false
			move(mark.glow.part, HIDDEN)
			move(mark.over.part, HIDDEN)
		end
	end
end

function Machines.frame(now: number, dt: number, alphaOf: (plotIndex: number) -> number)
	local last = moved
	moved = 0
	local ease = math.min(dt * EASE, 1)
	-- One cause, shown once: where a line on this floor breaks is marked loudly, and the machines only suffering from it
	-- show their icon alone.
	local floorBroken = false
	for _, building in near do
		local machine: Machine = building.machine
		local stopped = machine.reason == "notConnected" or machine.reason == "outputBlocked"
		if stopped and machine.broken and machine.broken.floor == Eye.floor then
			floorBroken = true
			break
		end
	end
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
				level += WORK_BREATH * math.sin(now * WORK_PULSE + building.key) + POWER_GLOW * powerShare
				if boost > 1 then
					level += BOOST_GLOW * (0.8 + 0.2 * math.sin(now * BOOST_BREATH + building.key))
					local beat = (now + building.key * 0.13) % BOOST_SPARK_SECONDS
					-- Not while it says why it has stopped: the sparks would fly through its words.
					if beat < dt and machine.reason == nil then
						Effects.burst(drawn.origin.Position + Vector3.yAxis * (drawn.height + 0.5), BOOST_SPARK, 5)
					end
				end
			end
			if machine.flash > 0 then
				machine.flash = math.max(machine.flash - dt * 3, 0)
				level += machine.flash
			end
			setGlow(building, machine, level)

			local onFloor = building.floor == Eye.floor
			if machine.reason and onFloor then
				local stopped = machine.reason == "notConnected" or machine.reason == "outputBlocked"
				local broken = machine.broken
				local isMarked = stopped and broken ~= nil and broken.floor == Eye.floor
				local compact = isMarked or (machine.reason == "noInput" and floorBroken)
				showBadge(building, machine, now, compact)
			else
				hideBadge(machine)
			end
			local makes = building.kind == "drill" or building.kind == "machine"
			local stalled = machine.reason == "notConnected" or machine.reason == "outputBlocked"
			local arrowGone = faded[drawn.model]
			if makes and onFloor and (stalled or arrowGone or Store.buildActive()) and (arrowGone or 0) < 1 then
				showArrow(building, machine, now, stalled, arrowGone or 0)
			else
				hideArrow(machine)
			end
			-- While building, an upgraded one says its Mk plainly, unless it's saying why it has stopped.
			local tagged = building.tier > 1
				and onFloor
				and building.kind ~= "seller"
				and Store.buildActive()
				and machine.reason == nil
				and isOwnPlot(machine.plotIndex)
			if tagged then
				showTag(building, machine)
			else
				hideTag(machine)
			end
			local empty = building.kind == "generator"
				and EMPTY[machine.status]
				and machine.ticked > STATUS_TICKS
				and machine.reason == nil
			if empty and building.floor == Eye.floor then
				showFuel(building, machine, now)
			else
				hideFuel(machine)
			end
		end
	end
	showBreaks(now)
	for i = moved + 1, last do
		parts[i] = nil :: any
		frames[i] = nil :: any
	end
	if moved > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Where the lines of the player's own stopped machines break, on the floor in sight. Read it; don't change it.
function Machines.breaks(): { Shown }
	return shownBreaks
end

function Machines.start(parent: Instance)
	folder = parent
end

function Machines.stop()
	table.clear(near)
	table.clear(boosts)
	table.clear(spareBadges)
	table.clear(spareArrows)
	table.clear(spareFuel)
	table.clear(spareTags)
	table.clear(breakMarks)
	table.clear(shownBreaks)
	table.clear(parts)
	table.clear(frames)
	moved = 0
	folder = nil
end

return Machines
