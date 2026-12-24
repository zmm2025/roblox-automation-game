--!strict
-- Draws every factory. Call start with where the factories come from, which is SimClient or anything else like Source.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Belts = require(script.Parent.Belts)
local BuildingModel = require(script.Parent.BuildingModel)
local Colors = require(script.Parent.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Effects = require(script.Parent.Effects)
local Eye = require(script.Parent.Eye)
local FloorProps = require(script.Parent.FloorProps)
local GridRay = require(script.Parent.GridRay)
local Items = require(script.Parent.Items)
local Kinds = require(script.Parent.Kinds)
local LanePath = require(script.Parent.LanePath)
local Layout = require(script.Parent.Layout)
local Machines = require(script.Parent.Machines)
local Mouths = require(script.Parent.Mouths)
local PlotView = require(script.Parent.PlotView)
local Pops = require(script.Parent.Pops)
local QualityTier = require(script.Parent.QualityTier)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Source = require(script.Parent.Source)
local SpareOutlets = require(script.Parent.SpareOutlets)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Variants = require(script.Parent.Variants)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

export type Stats = {
	-- Items being drawn, and parts made for items so far.
	items: number,
	parts: number,
	-- Parts moved each frame to draw them.
	moving: number,
	-- Milliseconds each frame to move the items, and each tick to work out where they go.
	itemMs: number,
	tickMs: number,
	-- The longest that moving the items took lately.
	worstItemMs: number,
	-- Milliseconds each frame for everything, the items too.
	frameMs: number,
	buildings: number,
	belts: number,
	tier: number,
	auto: boolean,
}

-- A building that is about to be placed.
export type Foreseen = { info: Types.BuildingInfo, look: Layout.Look, upgraded: boolean }

local FactoryView = {}

-- Fires with (plotIndex, itemId, variantId, value, worldPosition) for each item sold on a simulated plot.
FactoryView.sold = Signal.new() :: any
-- Fires with (name, worldPosition) when there is something to hear: "Place", "Remove" or "Upgrade".
FactoryView.cue = Signal.new() :: any

-- Forces a quality on workspace: 1, 2, 3 or "auto".
local QUALITY_ATTRIBUTE = "FactoryQuality"
local START_TIER = 2
-- The most often that what is near the camera is worked out again, in seconds.
local NEAR_SECONDS = 0.25
local CORE_SECONDS = 1
local PULSE_STUDS = 160
local PLAIN = "none"
local GHOST_TRANSPARENCY = 0.35
-- Belt ghosts are solid: through a see-through one, the ends of each cell's belt show as dark lines across a dragged
-- run, where a solid run reads as one belt.
local SOLID_GHOSTS: { [string]: boolean } = { belt = true }
-- Between one building and the next, when several are placed at once, and for all of them at the most.
local WAVE_STEP_SECONDS = 0.018
local WAVE_SECONDS = 0.22

local source: Source.Source? = nil
local folder: Folder? = nil
local views: { [number]: PlotView.PlotView } = {}
-- Plots just loaded. A bridge can look different once the simulation has run a tick.
local settling: { [number]: boolean } = {}
local connections: { any } = {}
-- Models faded out altogether, as the camera is inside them. The pointer goes through them.
local gone: { [Instance]: boolean } = {}

local quality = QualityTier.new(START_TIER, #Visuals.quality)
local isAuto = true

local itemMs, tickMs, worstItemMs, frameMs = 0, 0, 0, 0
local seenEpoch, seenVersion = -1, -1
local nearAt, coreAt = 0, 0

local hooks: PlotView.Hooks = {
	cue = function(name, position)
		FactoryView.cue:Fire(name, position)
	end,
	disturbed = Items.disturb,
}

-- Sparks in the tube's colour as an item goes up a Tube Launcher: at the mouth under its hood, and at the top of its
-- glass as it shoots off. As one drops out of a Catcher: at the top of its glass, and at the mouth of its funnel.
local MOUTH = Vector3.yAxis * LanePath.TUBE_TOP
local CAP = Vector3.yAxis * LanePath.TUBE_CAP
Items.whoosh = function(cell: Vector3, config: number)
	local color = Colors.glow(Visuals.channels[Settings.channel(config)])
	Effects.burst(cell + MOUTH, color, 3)
	Effects.burst(cell + CAP, color, 5)
	FactoryView.cue:Fire("TubeLaunch", cell + MOUTH)
end
Items.caught = function(cell: Vector3, config: number)
	local color = Colors.glow(Visuals.channels[Settings.channel(config)])
	Effects.burst(cell + CAP, color, 3)
	Effects.burst(cell + MOUTH, color, 3)
	FactoryView.cue:Fire("TubeCatch", cell + MOUTH)
end

local function applyQuality()
	local art = Visuals.quality[quality.tier]
	Items.setMost(art.items)
	Effects.setRate(art.bursts)
	seenEpoch = -1
end

-- Plots ---------------------------------------------------------------------------------------------------------------

-- Plots that aren't simulated are put in this world, only to see how their buildings fit together.
local still = Sim.new(Content)

local function buildStill(plotIndex: number, floors: number, layout: { Types.LayoutBuilding })
	still:removePlot(plotIndex)
	still:addPlot(plotIndex, 0)
	if floors > 1 then
		still:apply(plotIndex, { kind = "UnlockFloor", floor = floors })
	end
	still:apply(plotIndex, { kind = "LoadLayout", buildings = layout })
	still:stepPlot(plotIndex)
end

local function hide(plotIndex: number)
	local view = views[plotIndex]
	if view then
		views[plotIndex] = nil
		settling[plotIndex] = nil
		Items.remove(plotIndex)
		PlotView.destroy(view)
		still:removePlot(plotIndex)
	end
end

-- Draws a plot, or brings it up to date.
local function show(plotIndex: number)
	local from = source :: Source.Source
	local info = from.plotInfo(plotIndex)
	if info == nil then
		hide(plotIndex)
		return
	end
	local isLive = from.isSubscribed(plotIndex)
	if not isLive then
		buildStill(plotIndex, info.unlockedFloors, from.layout(plotIndex))
	end
	local world = if isLive then from.world() else still
	local view = views[plotIndex]
	if view == nil then
		view = PlotView.new(plotIndex, folder :: Folder, world, hooks)
		views[plotIndex] = view
	end
	PlotView.load(view, world, isLive)
	if isLive then
		settling[plotIndex] = true
		Items.add(plotIndex, view.layout)
	else
		settling[plotIndex] = nil
		Items.remove(plotIndex)
	end
end

local function showSale(view: PlotView.PlotView, event: any)
	local seller: number = event.seller
	local position = Items.arrival(view.plotIndex, seller) or PlotView.mouth(view, seller)
	if position == nil then
		return
	end
	local isRare = event.variant ~= PLAIN
	local art = if isRare then Visuals.variants[event.variant] else nil
	local at = position + Vector3.yAxis
	if art then
		local color = Colors.of(art.color)
		Effects.burst(at, color, art.burst, true)
		-- A soft pool of its colour on the floor, never a ring with an edge.
		Effects.glow(position, color, 10)
	else
		Effects.burst(at, Colors.of(Visuals.items[event.item].color), 5)
	end
	if seller < 0 then
		local floor = view.floors[-seller]
		if floor then
			FloorProps.sold(floor, if event.variant == "none" then 1 else 3)
		end
	else
		local building = PlotView.find(view, seller)
		if building then
			Machines.sold(building)
		end
	end
	FactoryView.sold:Fire(view.plotIndex, event.item, event.variant, event.value, position)
end

local function ticked(plotIndex: number, events: { Types.Event })
	local view = views[plotIndex]
	if view == nil or not view.live then
		return
	end
	local world = (source :: Source.Source).world()
	if settling[plotIndex] then
		settling[plotIndex] = nil
		PlotView.load(view, world, true)
	else
		PlotView.apply(view, world, events)
	end
	local startedAt = os.clock()
	Items.tick(plotIndex, world)
	tickMs += ((os.clock() - startedAt) * 1000 - tickMs) * 0.1
	FrameProbe.add("sim.SimClient/factoryTick/items", startedAt)
	local began = FrameProbe.mark()
	Machines.tick(world, plotIndex)
	FrameProbe.add("sim.SimClient/factoryTick/machines", began)
	for _, event in events do
		if event.kind == "Sold" then
			showSale(view, event)
		end
	end
end

-- Frames --------------------------------------------------------------------------------------------------------------

local function alphaOf(plotIndex: number): number
	return (source :: Source.Source).renderAlpha(plotIndex)
end

local function frame(dt: number)
	local now = os.clock()
	Eye.update(dt)

	local version = 0
	for _, view in views do
		version += view.version
	end
	if version ~= seenVersion or (Eye.epoch ~= seenEpoch and now - nearAt > NEAR_SECONDS) then
		seenVersion = version
		seenEpoch = Eye.epoch
		nearAt = now
		local began = FrameProbe.mark()
		Machines.refresh(views)
		Belts.refresh(views, Visuals.quality[quality.tier].belts)
		FrameProbe.add("factory.FactoryView/refresh", began)
	end

	if now - coreAt > CORE_SECONDS then
		coreAt = now
		worstItemMs *= 0.8
		for _, view in views do
			for _, floor in view.floors do
				FloorProps.findCore(floor)
			end
		end
	end
	for _, view in views do
		local floor = view.floors[Eye.floor]
		if floor and (floor.mouth - Eye.position).Magnitude < PULSE_STUDS then
			FloorProps.pulse(floor, now, dt)
		end
	end

	local began = FrameProbe.mark()
	Pops.frame(now)
	FrameProbe.add("factory.FactoryView/pops", began)
	began = FrameProbe.mark()
	Machines.frame(now, dt, alphaOf)
	FrameProbe.add("factory.FactoryView/machines", began)
	began = FrameProbe.mark()
	Belts.frame(dt)
	FrameProbe.add("factory.FactoryView/belts", began)
	began = FrameProbe.mark()
	Variants.frame(now)
	FrameProbe.add("factory.FactoryView/variants", began)
	local startedAt = os.clock()
	Items.frame(now, alphaOf)
	local took = (os.clock() - startedAt) * 1000
	itemMs += (took - itemMs) * 0.05
	worstItemMs = math.max(worstItemMs, took)
	FrameProbe.add("factory.FactoryView/items", startedAt)
	began = FrameProbe.mark()
	Effects.frame(now, dt)
	FrameProbe.add("factory.FactoryView/effects", began)
	frameMs += ((os.clock() - now) * 1000 - frameMs) * 0.05

	if isAuto and QualityTier.update(quality, dt) then
		applyQuality()
	end
end

-- Settings and readings -----------------------------------------------------------------------------------------------

-- Draws more or fewer things: 1 to 3, or "auto" to go by how smoothly the game runs.
function FactoryView.setQuality(tier: number | "auto")
	isAuto = tier == "auto"
	if type(tier) == "number" then
		quality = QualityTier.new(math.clamp(tier // 1, 1, #Visuals.quality), #Visuals.quality)
	end
	applyQuality()
end

function FactoryView.stats(): Stats
	local items, parts, moving = Items.stats()
	local buildings = 0
	for _, view in views do
		for _ in view.buildings do
			buildings += 1
		end
	end
	return {
		items = items,
		parts = parts,
		moving = moving,
		itemMs = itemMs,
		tickMs = tickMs,
		worstItemMs = worstItemMs,
		frameMs = frameMs,
		buildings = buildings,
		belts = Belts.count(),
		tier = quality.tier,
		auto = isAuto,
	}
end

-- For mining ----------------------------------------------------------------------------------------------------------

-- Shakes an ore node as if it was hit from somewhere, and returns where the hit lands. `index` is its place in the
-- content.
function FactoryView.hitNode(plotIndex: number, floor: number, index: number, from: Vector3): Vector3?
	local view = views[plotIndex]
	local props = view and view.floors[floor]
	if props == nil then
		return nil
	end
	FloorProps.hit(props, index, from)
	return FloorProps.nodeTop(props, index)
end

-- Shows `done` of a Geode's `total` cracks as it's cracked by hand.
function FactoryView.crackNode(plotIndex: number, floor: number, index: number, done: number, total: number)
	local view = views[plotIndex]
	local props = view and view.floors[floor]
	if props then
		FloorProps.crack(props, index, done, total)
	end
end

-- Makes an ore node's glow breathe in `color`, for a Hyper Vein, or stops it with nil.
function FactoryView.chargeNode(plotIndex: number, floor: number, index: number, color: Color3?)
	local view = views[plotIndex]
	local props = view and view.floors[floor]
	if props then
		FloorProps.charge(props, index, color)
	end
end

-- What is drawn of a plot, if it is.
function FactoryView.view(plotIndex: number): PlotView.PlotView?
	return views[plotIndex]
end

-- Where a floor's Core takes things in.
function FactoryView.coreMouth(plotIndex: number, floor: number): Vector3?
	local view = views[plotIndex]
	local props = view and view.floors[floor]
	return props and props.mouth
end

-- For build mode ------------------------------------------------------------------------------------------------------

-- The plot, floor, x and z of the cell that a ray points at, or nil. Only finds floors that are open.
function FactoryView.cellFromRay(ray: Ray): (number?, number?, number?, number?)
	local function floorsOf(plotIndex: number): number
		local view = views[plotIndex]
		return if view then #view.floors else 0
	end
	return GridRay.cell(WorldConfig :: any, floorsOf, ray.Origin :: any, ray.Direction :: any)
end

-- The model of a building on a simulated plot. A different one replaces it when the building starts to look different.
function FactoryView.buildingModel(plotIndex: number, id: number): Model?
	local view = views[plotIndex]
	local building = if view then PlotView.find(view, id) else nil
	return if building then building.drawn.model else nil
end

-- What is drawn of a building on a simulated plot.
function FactoryView.building(plotIndex: number, id: number): PlotView.Building?
	local view = views[plotIndex]
	return if view then PlotView.find(view, id) else nil
end

-- What is drawn ahead of time at a place, by its key, for a building that is on its way (see FactoryView.foresee).
function FactoryView.early(plotIndex: number, key: number): BuildingModel.BuildingModel?
	local view = views[plotIndex]
	local early = if view then view.early[key] else nil
	return if early then early.drawn else nil
end

-- Whether a building has been taken down for a change that is on its way, so that something else may stand there soon.
function FactoryView.isAway(plotIndex: number, id: number): boolean
	local view = views[plotIndex]
	return view ~= nil and view.gone[id] ~= nil
end

-- Marks a building's model as faded out altogether, or not any more: until it's back, the pointer goes through it.
function FactoryView.setGone(model: Instance, isGone: boolean)
	if isGone then
		gone[model] = true
	else
		gone[model] = nil
	end
end

-- Where a ghost of a building goes, to PivotTo.
function FactoryView.ghostFrame(
	plotIndex: number,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number
): CFrame
	return BuildingModel.origin(plotIndex, typeId, floor, x, z, rot)
end

-- A see-through copy of a building that nothing can touch. Has no parent: the caller puts it somewhere and destroys it.
-- It comes already turned, so pivot it to ghostFrame. `look` is for a belt or a bridge, `drop` for a lift: 1 when it
-- goes down a floor, and -1 when it goes up, and `config` for a sorter's item or a tube's channel.
function FactoryView.ghost(
	typeId: string,
	rot: number,
	tier: number,
	look: Layout.Look?,
	drop: number?,
	config: number?
): Model
	local drawn = BuildingModel.new({
		typeId = typeId,
		tier = tier,
		look = look or { bend = "straight", turn = rot, downFrom = {}, up = false, key = "" },
		origin = CFrame.identity,
		drop = drop,
		config = config,
	})
	local solid = SOLID_GHOSTS[Kinds.of[typeId]] == true
	-- Every way in shows at full strength on a ghost.
	Mouths.wake(drawn.model, true)
	for _, part in drawn.parts do
		-- The ways in and out stay bright, so that which way it faces can't be missed.
		local isOpening = part:GetAttribute(Mouths.ATTRIBUTE) == true and part.Material == Enum.Material.Neon
		if part.Transparency < 1 then
			part.Transparency = if isOpening or solid then 0 else GHOST_TRANSPARENCY
		end
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
	end
	drawn.model.WorldPivot = CFrame.identity
	return drawn.model
end

-- The building on a simulated plot's floor that a ray meets first, and how far along in lengths of its direction.
function FactoryView.buildingFromRay(plotIndex: number, floor: number, ray: Ray): (number?, number)
	local view = views[plotIndex]
	if view == nil or not view.live then
		return nil, math.huge
	end
	local building, along = PlotView.hit(view, floor, ray, gone)
	return if building then building.id else nil, along
end

-- Draws a change to a simulated plot before it has happened: `removed` are the ids of buildings that go, and `placed`
-- the ones that come. Returns a function to call once it has happened, or won't.
function FactoryView.foresee(plotIndex: number, removed: { number }, placed: { Foreseen }): () -> ()
	local view = views[plotIndex]
	if view == nil or not view.live then
		return function() end
	end
	local covered: { [number]: boolean } = {}
	for _, building in placed do
		covered[PlotView.key(building.info.floor, building.info.x, building.info.z)] = true
	end
	for _, id in removed do
		local building = PlotView.find(view, id)
		PlotView.vanish(view, id, building ~= nil and covered[building.key] == true)
	end
	local over = false
	for i, building in placed do
		local function appear()
			if not over and views[plotIndex] == view then
				PlotView.foresee(view, building.info, building.look, building.upgraded)
			end
		end
		if i == 1 then
			appear()
		else
			-- One after another along a line.
			task.delay(math.min((i - 1) * WAVE_STEP_SECONDS, WAVE_SECONDS * (i - 1) / (#placed - 1)), appear)
		end
	end
	return function()
		over = true
		if views[plotIndex] ~= view then
			return
		end
		for _, building in placed do
			PlotView.forget(view, PlotView.key(building.info.floor, building.info.x, building.info.z))
		end
		for _, id in removed do
			PlotView.unvanish(view, id)
		end
	end
end

-- Starting and stopping ------------------------------------------------------------------------------------------------

function FactoryView.start(from: Source.Source)
	assert(source == nil, "the factory view has already started")
	source = from
	local root = Instance.new("Folder")
	root.Name = "Factories"
	root.Parent = workspace
	folder = root

	local shared = Instance.new("Folder")
	shared.Name = "Shared"
	shared.Parent = root
	Eye.update(0)
	Effects.start(shared)
	Belts.start(shared)
	Variants.start(shared)
	Items.start(shared)
	Machines.start(shared)
	SpareOutlets.start()

	local function readQuality()
		local wanted: any = workspace:GetAttribute(QUALITY_ATTRIBUTE)
		FactoryView.setQuality(if type(wanted) == "number" then wanted else "auto")
	end
	readQuality()
	connections = {
		from.plotAdded:Connect(show),
		from.plotRemoved:Connect(hide),
		from.snapshotLoaded:Connect(show),
		from.layoutChanged:Connect(function(plotIndex)
			if not from.isSubscribed(plotIndex) then
				show(plotIndex)
			end
		end),
		from.ticked:Connect(FrameProbe.wrap("sim.SimClient/factoryTick", ticked)),
		workspace:GetAttributeChangedSignal(QUALITY_ATTRIBUTE):Connect(readQuality),
		RunService.PreRender:Connect(FrameProbe.wrap("factory.FactoryView", frame)),
	}
	for plotIndex = 1, WorldConfig.PLOT_COUNT do
		show(plotIndex)
	end
	-- Belts joined from the side lose a rail once the cut ones are made.
	BuildingModel.prepareCuts(function()
		if source == from then
			for _, view in views do
				PlotView.load(view, view.world, view.live)
			end
		end
	end)
end

function FactoryView.stop()
	if source == nil then
		return
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for plotIndex = 1, WorldConfig.PLOT_COUNT do
		hide(plotIndex)
	end
	Pops.stop()
	Items.stop()
	Variants.stop()
	Machines.stop()
	Belts.stop()
	Effects.stop()
	if folder then
		folder:Destroy()
	end
	table.clear(gone)
	folder = nil
	source = nil
end

return FactoryView
