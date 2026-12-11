--!strict
-- Draws what is built on one plot, and keeps it up to date.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingModel = require(script.Parent.BuildingModel)
local Colors = require(script.Parent.Colors)
local Effects = require(script.Parent.Effects)
local FloorProps = require(script.Parent.FloorProps)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Kinds)
local Layout = require(script.Parent.Layout)
local Pops = require(script.Parent.Pops)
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
	look: Layout.Look,
	-- The same for two that are drawn alike.
	signature: string,
	drawn: BuildingModel.BuildingModel,
	centre: Vector3,
	-- What Machines remembers about it.
	machine: any,
}

export type PlotView = {
	plotIndex: number,
	folder: Folder,
	floorFolders: { Folder },
	floors: { FloorProps.FloorProps },
	buildings: { [number]: Building },
	-- The key of each building id.
	keys: { [number]: number },
	layout: Layout.View,
	world: Sim.World,
	-- Whether the plot is simulated, so its buildings' ids can be looked up.
	live: boolean,
	-- Goes up with every change.
	version: number,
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

local function keyOf(building: Types.BuildingInfo): number
	return building.floor * Grid.CELLS + Grid.cell(building.x, building.z)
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
		layout = {
			at = function(floor, x, z)
				return self.world:buildingAt(plotIndex, floor, x, z)
			end,
			kinds = Kinds.of,
			crossing = function(bridge)
				return self.world:crossing(plotIndex, bridge.id)
			end,
		},
		world = world,
		live = false,
		version = 0,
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

local function celebrate(self: PlotView, building: Building, change: Change)
	local width, depth = Kinds.size(building.typeId, building.rot)
	local size = math.max(width, depth) * WorldConfig.CELL
	local ground = building.drawn.origin.Position
	if change == "placed" then
		Pops.placed(building.drawn)
		Effects.dust(ground + Vector3.yAxis * 0.4, 5 + size)
		Effects.ring(ground + Vector3.yAxis * 0.2, Color3.new(1, 1, 1), size * 1.5)
		self.hooks.cue("Place", ground)
	elseif change == "upgraded" then
		local color = Colors.of(Visuals.tierColors[math.min(building.tier, #Visuals.tierColors)])
		Pops.placed(building.drawn)
		Effects.burst(building.centre, color, 18)
		Effects.ring(ground + Vector3.yAxis * 0.2, color, size * 1.8)
		self.hooks.cue("Upgrade", ground)
	end
end

-- Draws a building, or draws it again if it should look different.
local function draw(self: PlotView, info: Types.BuildingInfo, change: Change)
	local key = keyOf(info)
	local look = Layout.look(self.layout, info)
	local isLift = Kinds.of[info.typeId] == "lift"
	local signature = `{info.typeId} {info.rot} {info.tier} {look.key} {if isLift then info.config % 2 else 0}`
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
		look = look,
		signature = signature,
		drawn = drawn,
		centre = drawn.origin.Position + Vector3.yAxis * 2,
		-- It may be the same one, looking a little different.
		machine = if before and before.id == info.id then before.machine else nil,
	}
	if building.machine then
		-- The new model's lights are on.
		building.machine.glow = 1
	end
	drawn.model.Parent = self.floorFolders[info.floor]
	self.buildings[key] = building
	self.version += 1
	celebrate(self, building, change)
end

-- Draws everything in a world's plot. Leaves alone what is already right.
function PlotView.load(self: PlotView, world: Sim.World, live: boolean)
	self.world = world
	self.live = live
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
			local old = oldKey and self.buildings[oldKey]
			local info = world:building(plotIndex, id)
			local key = info and keyOf(info)
			local tier = old and old.tier
			if old and old.id == id and oldKey ~= key then
				touchBuilding(old)
				erase(self, old, event.kind == "Removed")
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
	setFloors(self, 0)
	self.folder:Destroy()
	table.clear(self.buildings)
	table.clear(self.keys)
end

return PlotView
