--!strict
-- A plot as it will be once the commands waiting for the next tick have run, for checking new commands against. It
-- reads through to the simulation and only keeps what is different, so making one is cheap.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Types = require(ReplicatedStorage.Shared.sim.Types)

local Reason = Placement.Reason

-- Why a command is refused, on top of Placement's reasons.
local FLOOR_FULL = "FloorFull"
local RATE_LIMITED = "RateLimited"

-- The most times belts may be cleared in one tick. A clear just after a layout change makes the simulation work out the
-- whole plot's links again, so hundreds of them, one after each of hundreds of moves, would stop the server for over a
-- second. The game asks for one at a time.
local MAX_CLEARS = 3

type Info = {
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	config: number,
}

type Change = { table: { [any]: any }, key: any, old: any }

local Draft = {}
Draft.__index = Draft

Draft.FLOOR_FULL = FLOOR_FULL
Draft.RATE_LIMITED = RATE_LIMITED

export type Draft = typeof(setmetatable(
	{} :: {
		world: Sim.World,
		plotIndex: number,
		view: Placement.View,
		floorCap: number,
		-- What has changed, by id. False once removed.
		changed: { [number]: Info | false },
		-- How many buildings are on each floor, and how many of each type.
		total: { [number]: number },
		owned: { [string]: { [number]: number } },
		nextId: number,
		clears: number,
		journal: { Change },
	},
	Draft
))

-- A grid that reads through to another one.
local function over(base: { [any]: any }): { [any]: any }
	return setmetatable({}, { __index = base }) :: any
end

-- Changes one value, in a way that rollback can undo.
local function set(self: Draft, target: { [any]: any }, key: any, value: any)
	table.insert(self.journal, { table = target, key = key, old = rawget(target, key) })
	target[key] = value
end

local function count(self: Draft, typeId: string, floor: number, by: number)
	set(self, self.total, floor, (self.total[floor] or 0) + by)
	local floors = self.owned[typeId]
	if floors == nil then
		floors = {}
		self.owned[typeId] = floors
	end
	set(self, floors, floor, (floors[floor] or 0) + by)
end

function Draft.new(world: Sim.World, plotIndex: number, floorCap: number): Draft
	local base = world:placement(plotIndex)
	local grid = {}
	for floor, cells in base.grid do
		grid[floor] = over(cells)
	end
	local self = setmetatable({
		world = world,
		plotIndex = plotIndex,
		view = { catalog = base.catalog, floors = base.floors, grid = grid },
		floorCap = floorCap,
		changed = {},
		total = {},
		owned = {},
		-- Below the ids of the Cores.
		nextId = -1000,
		clears = 0,
		journal = {},
	}, Draft)
	world:forEachBuilding(plotIndex, function(building)
		count(self, building.typeId, building.floor, 1)
	end)
	table.clear(self.journal)
	return self
end

-- Where the draft is now, for rollback to come back to.
function Draft.mark(self: Draft): number
	return #self.journal
end

function Draft.rollback(self: Draft, mark: number)
	for i = #self.journal, mark + 1, -1 do
		local change = self.journal[i]
		change.table[change.key] = change.old
		self.journal[i] = nil
	end
end

-- A building, or nil. Don't change it.
function Draft.building(self: Draft, id: number): Info?
	local changed = self.changed[id]
	if changed == false then
		return nil
	elseif changed then
		return changed :: Info
	end
	return if id > 0 then self.world:building(self.plotIndex, id) else nil
end

-- How many buildings of a type are on a floor.
function Draft.count(self: Draft, typeId: string, floor: number): number
	local floors = self.owned[typeId]
	return floors and floors[floor] or 0
end

-- Puts something on every cell a building covers.
local function cover(self: Draft, info: Info, value: any)
	local view = self.view
	local def = view.catalog.byId[info.typeId]
	local width, depth = Grid.size(def.width, def.depth, info.rot)
	for z = info.z, info.z + depth - 1 do
		for x = info.x, info.x + width - 1 do
			local key = Grid.cell(x, z)
			set(self, view.grid[info.floor], key, value)
			if def.kind == "lift" then
				set(self, view.grid[Placement.liftFloor(info.floor, info.config)], key, value)
			end
		end
	end
end

local function place(self: Draft, command: Types.LayoutBuilding): string
	local config = command.config or 0
	local tier = command.tier or 1
	local ok, reason =
		Placement.canPlace(self.view, command.typeId, command.floor, command.x, command.z, command.rot, config)
	if not ok then
		return reason
	elseif tier < 1 or tier > #self.view.catalog.byId[command.typeId].tiers then
		return Reason.BadTier
	elseif command.filter == nil and not Settings.isValid(command.typeId, config) then
		return Reason.BadConfig
	elseif (self.total[command.floor] or 0) >= self.floorCap then
		return FLOOR_FULL
	end
	local info: Info = {
		typeId = command.typeId,
		floor = command.floor,
		x = command.x,
		z = command.z,
		rot = command.rot,
		tier = tier,
		config = config,
	}
	cover(self, info, { id = self.nextId })
	self.nextId -= 1
	count(self, info.typeId, info.floor, 1)
	return Reason.Ok
end

-- Takes a building up and puts it down again as `after`.
local function resettle(self: Draft, id: number, before: Info, after: Info): string
	local ok, reason =
		Placement.canPlace(self.view, after.typeId, after.floor, after.x, after.z, after.rot, after.config, id)
	if not ok then
		return reason
	elseif after.floor ~= before.floor and (self.total[after.floor] or 0) >= self.floorCap then
		return FLOOR_FULL
	end
	cover(self, before, false)
	cover(self, after, { id = id })
	if after.floor ~= before.floor then
		count(self, before.typeId, before.floor, -1)
		count(self, after.typeId, after.floor, 1)
	end
	set(self, self.changed, id, after)
	return Reason.Ok
end

local function copy(info: Info): Info
	return {
		typeId = info.typeId,
		floor = info.floor,
		x = info.x,
		z = info.z,
		rot = info.rot,
		tier = info.tier,
		config = info.config,
	}
end

local function unlockFloor(self: Draft, floor: number): string
	local view = self.view
	if floor > #view.catalog.floors then
		return Reason.UnknownFloor
	end
	local core = view.catalog.content.core
	for index = view.floors + 1, floor do
		local cells = {}
		for z = core.z, core.z + core.depth - 1 do
			for x = core.x, core.x + core.width - 1 do
				cells[Grid.cell(x, z)] = { id = -index }
			end
		end
		set(self, view.grid, index, cells)
		set(self, view, "floors", index)
	end
	return Reason.Ok
end

local function change(self: Draft, command: Types.Command): string
	if command.kind == "Place" then
		return place(self, command)
	elseif command.kind == "UnlockFloor" then
		return unlockFloor(self, command.floor)
	elseif command.kind == "LoadLayout" then
		for _, entry in command.buildings do
			place(self, entry)
		end
		return Reason.Ok
	elseif
		command.kind ~= "Remove"
		and command.kind ~= "Move"
		and command.kind ~= "SetTier"
		and command.kind ~= "Configure"
		and command.kind ~= "ClearBelt"
		and command.kind ~= "Pause"
	then
		return Reason.Ok
	end

	local before = self:building(command.id)
	if before == nil then
		return Reason.UnknownBuilding
	end
	local def = self.view.catalog.byId[before.typeId]
	if command.kind == "ClearBelt" then
		if self.clears >= MAX_CLEARS then
			return RATE_LIMITED
		end
		set(self, self :: any, "clears", self.clears + 1)
	end
	if command.kind == "ClearBelt" or command.kind == "Pause" then
		-- The simulation refuses one on the wrong kind of building, at no cost.
		return Reason.Ok
	end
	if command.kind == "Remove" then
		cover(self, before, false)
		count(self, before.typeId, before.floor, -1)
		set(self, self.changed, command.id, false)
		return Reason.Ok
	end
	local after = copy(before)
	if command.kind == "Move" then
		after.floor = command.floor
		after.x = command.x
		after.z = command.z
		after.rot = command.rot
		return resettle(self, command.id, before, after)
	elseif command.kind == "Configure" then
		after.config = command.config or 0
		if command.filter ~= nil or not Settings.isValid(before.typeId, after.config) then
			return Reason.BadConfig
		elseif def.kind == "lift" then
			return resettle(self, command.id, before, after)
		end
	elseif command.kind == "SetTier" then
		if command.tier <= before.tier or command.tier > #def.tiers then
			return Reason.BadTier
		end
		after.tier = command.tier
	end
	set(self, self.changed, command.id, after)
	return Reason.Ok
end

-- Runs a command on the draft. When it's refused, nothing changes and the second result says why.
function Draft.try(self: Draft, command: Types.Command): (boolean, string)
	local reason = change(self, command)
	return reason == Reason.Ok, reason
end

return Draft
