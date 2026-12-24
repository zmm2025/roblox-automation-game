--!strict
-- Draws what is built on one plot, and keeps it up to date.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingModel = require(script.Parent.BuildingModel)
local Colors = require(script.Parent.Colors)
local Effects = require(script.Parent.Effects)
local FloorProps = require(script.Parent.FloorProps)
local Footprints = require(script.Parent.Footprints)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local GridRay = require(script.Parent.GridRay)
local Kinds = require(script.Parent.Kinds)
local Layout = require(script.Parent.Layout)
local Openings = require(script.Parent.Openings)
local Pops = require(script.Parent.Pops)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- A building that has been drawn.
export type Building = {
	-- Where it is, as one number.
	key: number,
	-- Changes if the plot is loaded again.
	id: number,
	typeId: string,
	kind: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	-- What it's set to: a Sorter's filter, a tube's channel, or a lift's direction.
	config: number,
	look: Layout.Look,
	-- The same for two that are drawn alike.
	signature: string,
	drawn: BuildingModel.BuildingModel,
	centre: Vector3,
	-- What Machines remembers about it.
	machine: any,
	-- When the player put it down, by os.clock, if they did so since the plot was drawn.
	placedAt: number?,
}

-- A building drawn before it is really there. One that is there already, drawn with its next Level, has the box it stands
-- in, so that the pointer stays on it while the server answers.
type Early = { drawn: BuildingModel.BuildingModel, typeId: string, floor: number, box: Footprints.Box? }

export type PlotView = {
	plotIndex: number,
	folder: Folder,
	floorFolders: { Folder },
	floors: { FloorProps.FloorProps },
	buildings: { [number]: Building },
	-- The key of each building id.
	keys: { [number]: number },
	-- For changes that are on their way: buildings drawn ahead of time, by key, and ones that have been taken down, by id.
	early: { [number]: Early },
	gone: { [number]: Building },
	layout: Layout.View,
	world: Sim.World,
	-- Whether the plot is simulated, so its buildings' ids can be looked up.
	live: boolean,
	-- Goes up with every change.
	version: number,
	-- Where the buildings stand, for the pointer.
	footprints: Footprints.Footprints,
	hooks: Hooks,
}

export type Hooks = {
	-- Something to hear: "Place", "Remove" or "Upgrade".
	cue: (name: string, position: Vector3) -> (),
	-- A building changed, or something beside it did.
	disturbed: (plotIndex: number, id: number) -> (),
}

type Change = "none" | "placed" | "upgraded"

local PlotView = {}

function PlotView.key(floor: number, x: number, z: number): number
	return floor * Grid.CELLS + Grid.cell(x, z)
end

local function keyOf(building: Types.BuildingInfo): number
	return PlotView.key(building.floor, building.x, building.z)
end

function PlotView.new(plotIndex: number, parent: Instance, world: Sim.World, hooks: Hooks): PlotView
	local folder = Instance.new("Folder")
	folder.Name = `Plot{plotIndex}`
	folder.Parent = parent
	local self: PlotView
	self = {
		plotIndex = plotIndex,
		folder = folder,
		floorFolders = {},
		floors = {},
		buildings = {},
		keys = {},
		early = {},
		gone = {},
		layout = {
			at = function(floor, x, z)
				return self.world:buildingAt(plotIndex, floor, x, z)
			end,
			kinds = Kinds.of,
			openings = Openings.of :: any,
			crossing = function(bridge)
				return self.world:crossing(plotIndex, bridge.id)
			end,
		},
		world = world,
		live = false,
		version = 0,
		footprints = Footprints.new(),
		hooks = hooks,
	}
	return self
end

local function setFloors(self: PlotView, count: number)
	for floor = #self.floors + 1, count do
		local folder = Instance.new("Folder")
		folder.Name = `Floor{floor}`
		folder.Parent = self.folder
		self.floorFolders[floor] = folder
		self.floors[floor] = FloorProps.new(self.plotIndex, floor, folder)
	end
	for floor = #self.floors, count + 1, -1 do
		FloorProps.destroy(self.floors[floor])
		self.floorFolders[floor]:Destroy()
		self.floors[floor] = nil
		self.floorFolders[floor] = nil
	end
end

local function erase(self: PlotView, building: Building, animate: boolean)
	self.buildings[building.key] = nil
	self.version += 1
	if animate then
		Pops.removed(building.drawn)
		Effects.dust(building.centre, 6)
		self.hooks.cue("Remove", building.centre)
	else
		BuildingModel.destroy(building.drawn)
	end
end

local function celebrate(
	self: PlotView,
	drawn: BuildingModel.BuildingModel,
	typeId: string,
	tier: number,
	change: Change
)
	local width, depth = Kinds.size(typeId, 0)
	local size = math.max(width, depth) * WorldConfig.CELL
	local ground = drawn.origin.Position
	if change == "placed" then
		Pops.placed(drawn)
		Effects.dust(ground + Vector3.yAxis * 0.4, 5 + size)
		Effects.ring(ground + Vector3.yAxis * 0.2, Color3.new(1, 1, 1), size * 1.5)
		self.hooks.cue("Place", ground)
	elseif change == "upgraded" then
		local color = Colors.of(Visuals.tierColors[math.min(tier, #Visuals.tierColors)])
		Pops.upgraded(drawn)
		Effects.burst(ground + Vector3.yAxis * 2, Color3.new(1, 1, 1), 16, true)
		Effects.burst(ground + Vector3.yAxis * 2, color, 22, true)
		Effects.ring(ground + Vector3.yAxis * 0.2, color, size * 1.8)
		self.hooks.cue("Upgrade", ground)
	end
end

-- Draws a building, or draws it again if it should look different.
local function draw(self: PlotView, info: Types.BuildingInfo, change: Change)
	if self.gone[info.id] then
		return
	end
	local key = keyOf(info)
	local look = Layout.look(self.layout, info)
	local isLift = Kinds.of[info.typeId] == "lift"
	-- A sorter's lens and a tube's ring show what they're set to.
	local setting = if isLift then info.config % 2 elseif Settings.isConfigurable(info.typeId) then info.config else 0
	-- A belt with a rail cut away is drawn whole until the cut is ready, and again after.
	local cut = if look.open then BuildingModel.cutsVersion() else 0
	local signature = `{info.typeId} {info.rot} {info.tier} {look.key} {setting} {cut}`
	local before = self.buildings[key]
	if before and before.signature == signature then
		before.id = info.id
		return
	end
	if before then
		erase(self, before, false)
	end

	local drawn = BuildingModel.new({
		typeId = info.typeId,
		tier = info.tier,
		look = look,
		origin = BuildingModel.origin(self.plotIndex, info.typeId, info.floor, info.x, info.z, info.rot),
		drop = if isLift then Layout.liftFloor(info) - info.floor else nil,
		config = info.config,
	})
	local building: Building = {
		key = key,
		id = info.id,
		typeId = info.typeId,
		kind = Kinds.of[info.typeId],
		floor = info.floor,
		x = info.x,
		z = info.z,
		rot = info.rot,
		tier = info.tier,
		config = info.config,
		look = look,
		signature = signature,
		drawn = drawn,
		centre = drawn.origin.Position + Vector3.yAxis * 2,
		-- It may be the same one, looking a little different.
		machine = if before and before.id == info.id then before.machine else nil,
		placedAt = if change == "placed"
			then os.clock()
			elseif before and before.id == info.id then before.placedAt
			else nil,
	}
	if building.machine then
		-- The new model's lights are on.
		building.machine.glow = 1
	end
	drawn.model.Parent = self.floorFolders[info.floor]
	self.buildings[key] = building
	self.version += 1

	local early = self.early[key]
	if early then
		self.early[key] = nil
		BuildingModel.destroy(early.drawn)
		-- It was celebrated when that was drawn.
		if early.typeId == info.typeId then
			return
		end
	end
	celebrate(self, drawn, info.typeId, info.tier, change)
end

-- Lets each floor hide what dresses its nodes where something is built on them.
local function coverNodes(self: PlotView, world: Sim.World)
	for floor, props in self.floors do
		FloorProps.cover(props, function(x, z)
			return world:buildingAt(self.plotIndex, floor, x, z) ~= nil
		end)
	end
end

-- Draws everything in a world's plot. Leaves alone what is already right.
function PlotView.load(self: PlotView, world: Sim.World, live: boolean)
	self.world = world
	self.live = live
	table.clear(self.gone)
	setFloors(self, world:floors(self.plotIndex))
	table.clear(self.keys)
	local present: { [number]: boolean } = {}
	world:forEachBuilding(self.plotIndex, function(info)
		local key = keyOf(info)
		present[key] = true
		self.keys[info.id] = key
		draw(self, info, "none")
	end)
	for key, building in self.buildings do
		if not present[key] then
			erase(self, building, false)
		end
	end
	coverNodes(self, world)
end

-- Draws a tick's changes.
function PlotView.apply(self: PlotView, world: Sim.World, events: { Types.Event })
	self.world = world
	local plotIndex = self.plotIndex
	local floors = world:floors(plotIndex)
	if floors ~= #self.floors then
		setFloors(self, floors)
	end

	local touched: { [number]: Types.BuildingInfo } = {}
	local function touch(typeId: string, floor: number, x: number, z: number, rot: number)
		local width, depth = Kinds.size(typeId, rot)
		Layout.around(x, z, width, depth, function(cellX, cellZ)
			local other = world:buildingAt(plotIndex, floor, cellX, cellZ)
			if other and other.id > 0 then
				touched[other.id] = other
			end
		end)
	end
	local function touchBuilding(building: Building)
		touch(building.typeId, building.floor, building.x, building.z, building.rot)
		if building.kind == "lift" then
			touch(building.typeId, building.floor - 1, building.x, building.z, building.rot)
			touch(building.typeId, building.floor + 1, building.x, building.z, building.rot)
		end
	end

	local changed = false
	for _, event in events do
		if event.kind == "Removed" or event.kind == "Placed" or event.kind == "Changed" then
			changed = true
			local id = event.id
			local oldKey = self.keys[id]
			local gone = self.gone[id]
			local old = gone or (oldKey and self.buildings[oldKey])
			self.gone[id] = nil
			local info = world:building(plotIndex, id)
			local key = info and keyOf(info)
			local tier = old and old.tier
			if old and old.id == id and oldKey ~= key then
				touchBuilding(old)
				if not gone then
					erase(self, old, event.kind == "Removed")
				end
			end
			self.keys[id] = nil
			if info and key then
				self.keys[id] = key
				local isNew = event.kind == "Placed" or oldKey ~= key
				draw(self, info, if isNew then "placed" elseif tier and info.tier > tier then "upgraded" else "none")
				touchBuilding(self.buildings[key])
				touched[id] = info
			end
			self.hooks.disturbed(plotIndex, id)
		end
	end
	if not changed then
		return
	end

	-- What feeds a bridge can decide the way another one goes, a long way off.
	for _, building in self.buildings do
		if building.kind == "bridge" then
			local info = world:building(plotIndex, building.id)
			if info and Layout.look(self.layout, info).key ~= building.look.key then
				touchBuilding(building)
				touched[info.id] = info
			end
		end
	end
	for id, info in touched do
		draw(self, info, "none")
		self.hooks.disturbed(plotIndex, id)
	end
	coverNodes(self, world)
end

-- How thick the floor of a footprint is taken to be, for a ray that comes down through a building's gaps onto it.
local GROUND_STUDS = 0.05

-- What the search under the pointer needs of a building.
type Standing = { id: number, typeId: string, x: number, z: number, rot: number, drawn: BuildingModel.BuildingModel }

-- The box a building stands in, for Footprints. Its height never changes: one that should look different is drawn anew.
local function boxOf(building: Standing): Footprints.Box
	local width, depth = Kinds.size(building.typeId, building.rot)
	local cell = WorldConfig.CELL
	return {
		x0 = building.x * cell,
		z0 = building.z * cell,
		x1 = (building.x + width) * cell,
		z1 = (building.z + depth) * cell,
		height = math.max(building.drawn.height, GROUND_STUDS),
		building = building,
	}
end

-- Ahead of time -------------------------------------------------------------------------------------------------------

-- Draws a building that is about to be there, with all the fuss. It goes when the real one is drawn.
function PlotView.foresee(self: PlotView, info: Types.BuildingInfo, look: Layout.Look, upgraded: boolean)
	local floor: Folder? = self.floorFolders[info.floor]
	local key = keyOf(info)
	if floor == nil or self.buildings[key] then
		return
	end
	PlotView.forget(self, key)
	local drawn = BuildingModel.new({
		typeId = info.typeId,
		tier = info.tier,
		look = look,
		origin = BuildingModel.origin(self.plotIndex, info.typeId, info.floor, info.x, info.z, info.rot),
		drop = if Kinds.of[info.typeId] == "lift" then Layout.liftFloor(info) - info.floor else nil,
		config = info.config,
	})
	drawn.model.Parent = floor
	self.early[key] = {
		drawn = drawn,
		typeId = info.typeId,
		floor = info.floor,
		box = if upgraded and info.id > 0
			then boxOf({ id = info.id, typeId = info.typeId, x = info.x, z = info.z, rot = info.rot, drawn = drawn })
			else nil,
	}
	celebrate(self, drawn, info.typeId, info.tier, if upgraded then "upgraded" else "placed")
end

-- Takes down a building that foresee drew, by its key.
function PlotView.forget(self: PlotView, key: number)
	local early = self.early[key]
	if early then
		self.early[key] = nil
		Pops.removed(early.drawn)
	end
end

-- Takes down a building that is about to go. `quietly` is for when something else takes its place.
function PlotView.vanish(self: PlotView, id: number, quietly: boolean)
	local building = PlotView.find(self, id)
	if building then
		erase(self, building, not quietly)
		self.gone[id] = building
		self.hooks.disturbed(self.plotIndex, id)
	end
end

-- Puts back a building that vanish took down, if it's still there.
function PlotView.unvanish(self: PlotView, id: number)
	if self.gone[id] then
		self.gone[id] = nil
		local info = self.world:building(self.plotIndex, id)
		if info then
			draw(self, info, "none")
			self.hooks.disturbed(self.plotIndex, id)
		end
	end
end

-- How far along a ray it first meets what can be seen of a building, or nil: the hit boxes of each of its models (see
-- HitShapes), which sit close round the art, and the box of each other part, which is its shape.
local function shapeAlong(drawn: BuildingModel.BuildingModel, ray: Ray): number?
	local nearest: number? = nil
	local function take(along: number?)
		if along and (nearest == nil or along < nearest) then
			nearest = along
		end
	end
	for _, shape in drawn.shapes do
		local space = drawn.origin * shape.at
		take(
			GridRay.shape(
				space:PointToObjectSpace(ray.Origin) :: any,
				space:VectorToObjectSpace(ray.Direction) :: any,
				shape.boxes
			)
		)
	end
	for _, part in drawn.parts do
		if not drawn.shaped[part] and part.Parent and part.Transparency < 0.95 then
			local size = part.Size
			local corner = part.CFrame * CFrame.new(-size.X / 2, -size.Y / 2, -size.Z / 2)
			take(
				GridRay.box(
					corner:PointToObjectSpace(ray.Origin) :: any,
					corner:VectorToObjectSpace(ray.Direction) :: any,
					size :: any
				)
			)
		end
	end
	return nearest
end

-- The building on a floor that a ray meets first, and how far along. A ray that meets what can be seen of no building
-- but comes down on the floor inside a footprint, through a gap in what stands there, is on that building. One that is
-- being drawn again with its next Level is still there.
function PlotView.hit(self: PlotView, floor: number, ray: Ray, skip: { [Instance]: boolean }): (Standing?, number)
	local best: Standing? = nil
	local bestAlong = math.huge
	local ground: Standing? = nil
	local groundAlong = math.huge
	-- The ray in the floor's own space, where every footprint lines up with the axes.
	local corner = WorldConfig.floorOrigin(self.plotIndex, floor)
	local origin = corner:PointToObjectSpace(ray.Origin)
	local direction = corner:VectorToObjectSpace(ray.Direction)
	local fromX, fromY, fromZ = origin.X, origin.Y, origin.Z
	local alongX, alongY, alongZ = direction.X, direction.Y, direction.Z
	local function look(box: Footprints.Box)
		local x0, z0, x1, z1 = box.x0, box.z0, box.x1, box.z1
		-- Each building's whole box first, so only the ones near the ray are looked at closely.
		local along = GridRay.span(fromX, fromY, fromZ, alongX, alongY, alongZ, x0, 0, z0, x1, box.height, z1)
		if along and not skip[box.building.drawn.model] then
			if along < bestAlong then
				local onShape = shapeAlong(box.building.drawn, ray)
				if onShape and onShape < bestAlong then
					best, bestAlong = box.building, onShape
				end
			end
			local onGround = GridRay.span(fromX, fromY, fromZ, alongX, alongY, alongZ, x0, 0, z0, x1, GROUND_STUDS, z1)
			if onGround and onGround < groundAlong then
				ground, groundAlong = box.building, onGround
			end
		end
	end
	for _, box in Footprints.on(self.footprints, floor, self.version, self.buildings, boxOf) do
		look(box)
	end
	for _, early in self.early do
		if early.box and early.floor == floor then
			look(early.box)
		end
	end
	if best == nil then
		return ground, groundAlong
	end
	return best, bestAlong
end

-- The model of a building on a simulated plot.
function PlotView.find(self: PlotView, id: number): Building?
	local key = if self.live then self.keys[id] else nil
	return if key then self.buildings[key] else nil
end

-- Where a seller takes things in.
function PlotView.mouth(self: PlotView, sellerId: number): Vector3?
	if sellerId < 0 then
		local floor = self.floors[-sellerId]
		return if floor then floor.mouth else nil
	end
	local building = PlotView.find(self, sellerId)
	return if building then building.centre else nil
end

function PlotView.destroy(self: PlotView)
	for _, building in self.buildings do
		BuildingModel.destroy(building.drawn)
	end
	for _, early in self.early do
		BuildingModel.destroy(early.drawn)
	end
	table.clear(self.early)
	setFloors(self, 0)
	self.folder:Destroy()
	table.clear(self.buildings)
	table.clear(self.keys)
end

return PlotView
