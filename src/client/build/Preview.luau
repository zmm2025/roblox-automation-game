--!strict
-- The player's plot as it will be once some commands have run: the ones still on their way to the server, and whatever
-- is being lined up. It reads through to the simulation and only keeps what is different, so making one is cheap.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Openings = require(script.Parent.Parent.factory.Openings)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Types = require(ReplicatedStorage.Shared.sim.Types)

export type Building = {
	-- Below 0 for one that the simulation doesn't have yet, and for the Core.
	id: number,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	config: number,
	paused: boolean?,
	-- The way a bridge's second lane goes, for one that isn't placed yet.
	cross: number?,
}

local Preview = {}
Preview.__index = Preview

export type Preview = typeof(setmetatable(
	{} :: {
		world: Sim.World,
		plotIndex: number,
		-- For Placement and Layout.
		placement: Placement.View,
		layout: Layout.View,
		-- What has changed, by id. False once removed.
		changed: { [number]: Building | false },
		nextId: number,
	},
	Preview
))

function Preview.new(world: Sim.World, plotIndex: number): Preview
	local base = world:placement(plotIndex)
	local grid: { any } = {}
	for floor, cells in base.grid do
		grid[floor] = setmetatable({}, { __index = cells })
	end
	local placement: Placement.View = { catalog = base.catalog, floors = base.floors, grid = grid }
	return setmetatable({
		world = world,
		plotIndex = plotIndex,
		placement = placement,
		layout = {
			at = function(floor, x, z)
				return Placement.at(placement, floor, x, z)
			end,
			kinds = Kinds.of,
			openings = Openings.of :: any,
			crossing = function(bridge)
				return bridge.cross or world:crossing(plotIndex, bridge.id)
			end,
		},
		changed = {},
		-- Below the ids of the Cores.
		nextId = -1000,
	}, Preview) :: any
end

-- The building on a cell, if there is one.
function Preview.at(self: Preview, floor: number, x: number, z: number): Building?
	return Placement.at(self.placement, floor, x, z)
end

function Preview.building(self: Preview, id: number): Building?
	local changed = self.changed[id]
	if changed == false then
		return nil
	elseif changed then
		return changed :: Building
	end
	return (if id > 0 then self.world:building(self.plotIndex, id) else nil) :: any
end

-- Calls `visit` with each building, in no particular order.
function Preview.each(self: Preview, visit: (building: Building) -> ())
	self.world:forEachBuilding(self.plotIndex, function(building)
		if self.changed[building.id] == nil then
			visit(building :: any)
		end
	end)
	for _, building in self.changed do
		if building then
			visit(building :: Building)
		end
	end
end

-- How many of each building are on each floor, for Prices.
function Preview.owned(self: Preview): Prices.Owned
	local owned: Prices.Owned = {}
	self:each(function(building)
		Prices.adjust(owned, building, 1)
	end)
	return owned
end

-- Calls `visit` with each cell a building covers.
local function eachCell(building: Building, visit: (floor: number, cell: number) -> ())
	local width, depth = Kinds.size(building.typeId, building.rot)
	for z = building.z, building.z + depth - 1 do
		for x = building.x, building.x + width - 1 do
			visit(building.floor, Grid.cell(x, z))
			if Kinds.of[building.typeId] == "lift" then
				visit(Placement.liftFloor(building.floor, building.config), Grid.cell(x, z))
			end
		end
	end
end

local function cover(self: Preview, building: Building, value: any)
	eachCell(building, function(floor, cell)
		local cells = self.placement.grid[floor]
		if cells then
			cells[cell] = value
		end
	end)
end

-- Takes a building up without counting it as removed, and returns a function that puts it back.
function Preview.lift(self: Preview, building: Building): () -> ()
	cover(self, building, false)
	return function()
		cover(self, building, building)
	end
end

local function change(self: Preview, id: number, after: any): Building?
	local before = self:building(id)
	if before == nil then
		return nil
	end
	local updated: any = {
		id = id,
		typeId = before.typeId,
		floor = before.floor,
		x = before.x,
		z = before.z,
		rot = before.rot,
		tier = before.tier,
		config = before.config,
		paused = before.paused,
	}
	for key, value in after do
		updated[key] = value
	end
	cover(self, before, false)
	cover(self, updated, updated)
	self.changed[id] = updated
	return updated
end

-- Runs a command, whether or not it's allowed. Returns the building it placed or changed.
function Preview.run(self: Preview, command: Types.Command): Building?
	if command.kind == "Place" then
		local building: Building = {
			id = self.nextId,
			typeId = command.typeId,
			floor = command.floor,
			x = command.x,
			z = command.z,
			rot = command.rot,
			tier = command.tier or 1,
			config = command.config or 0,
			paused = command.paused,
		}
		self.nextId -= 1
		self.changed[building.id] = building
		cover(self, building, building)
		return building
	elseif command.kind == "Remove" then
		local building = self:building(command.id)
		if building then
			cover(self, building, false)
			self.changed[command.id] = false
		end
	elseif command.kind == "Move" then
		return change(self, command.id, { floor = command.floor, x = command.x, z = command.z, rot = command.rot })
	elseif command.kind == "SetTier" then
		return change(self, command.id, { tier = command.tier })
	elseif command.kind == "Configure" and command.config then
		return change(self, command.id, { config = command.config })
	elseif command.kind == "Pause" then
		return change(self, command.id, { paused = command.paused })
	end
	return nil
end

return Preview
