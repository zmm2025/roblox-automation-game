--!strict
-- Applies commands to a plot. Every copy of a plot must accept and refuse the same ones, so what is wrong with a
-- command is decided here, from the plot's state alone.

local Catalog = require("./Catalog")
local Grid = require("./Grid")
local Links = require("./Links")
local Model = require("./Model")
local Placement = require("./Placement")
local Types = require("./Types")

type Building = Model.Building
type Plot = Model.Plot
type Emptied = { [Model.Lane]: boolean }

local Reason = Placement.Reason
local OK = Reason.Ok
local MAX_U16 = 0xFFFF
local MAX_U32 = 0xFFFFFFFF
local MAX_PERMILLE = 1_000_000
local SORT_FIELDS = { "floor", "z", "x", "typeId", "rot", "tier", "config" }

local Commands = {}

local function isWhole(value: unknown, least: number, most: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= least and value <= most
end

local function placed(plot: Plot, id: unknown): Building?
	if type(id) ~= "number" or id < 1 then
		return nil
	end
	return plot.byId[id]
end

-- The config a command asks for, or nil when it makes no sense.
local function readConfig(catalog: Catalog.Catalog, config: number?, filter: string?): number?
	if filter ~= nil then
		return if filter == Catalog.ANY_VARIANT_FILTER then Catalog.ANY_VARIANT else catalog.itemIndex[filter]
	elseif config == nil then
		return 0
	end
	return if isWhole(config, 0, MAX_U16) then config else nil
end

-- The config for a tube, which is its channel: the first unless it says otherwise.
local function readChannel(config: number?, filter: string?): number?
	if filter ~= nil then
		return nil
	elseif config == nil or config == 0 then
		return 1
	end
	return if isWhole(config, 1, Model.CHANNELS) then config else nil
end

local function configFor(catalog: Catalog.Catalog, def: Catalog.Building, config: number?, filter: string?): number?
	if def.kind == "tube_in" or def.kind == "tube_out" then
		return readChannel(config, filter)
	end
	return readConfig(catalog, config, filter)
end

local function note(plot: Plot, kind: "Placed" | "Changed" | "Removed", id: number)
	table.insert(plot.events, { kind = kind, id = id } :: any)
end

local function place(plot: Plot, from: Types.LayoutBuilding): string
	local catalog = plot.catalog
	local def = catalog.byId[from.typeId]
	local tier = from.tier or 1
	if def == nil then
		return Reason.UnknownType
	end
	local config = configFor(catalog, def, from.config, from.filter)
	if config == nil then
		return Reason.BadConfig
	end
	local ok, reason = Placement.canPlace(plot, from.typeId, from.floor, from.x, from.z, from.rot, config)
	if not ok then
		return reason
	elseif not isWhole(tier, 1, #def.tiers) then
		return Reason.BadTier
	end
	local id = plot.nextId
	plot.nextId += 1
	local building = Model.add(plot, id, def, from.floor, from.x, from.z, from.rot, tier, config)
	building.paused = from.paused == true and building.station ~= nil and building.station.op ~= Model.SELLER
	note(plot, "Placed", id)
	return OK
end

local function remove(plot: Plot, id: number): string
	local building = placed(plot, id)
	if building == nil then
		return Reason.UnknownBuilding
	end
	Model.unsettle(plot, building)
	plot.byId[id] = nil
	note(plot, "Removed", id)
	return OK
end

-- Whether two drills dig the same: one ore, or the same mixed vein.
local function digSame(a: Model.Station, b: Model.Station): boolean
	local first, second = a.cycle, b.cycle
	if first == nil or second == nil then
		return first == second and a.item == b.item
	end
	return table.concat(first, " ") == table.concat(second, " ")
end

-- Empties a building and puts it down again, keeping what isn't an item. A variant due on a drill is for the ore it was
-- on: it stays with its item on the same ore, and is dropped from the drill on another, or a player could choose a dearer
-- one for it. Finding another drill for a variant that its player was told of is up to the server.
local function resettle(plot: Plot, building: Building)
	local before = building.station
	Model.settle(plot, building)
	local after = building.station
	if before and after then
		after.boosts = before.boosts
		if digSame(before, after) then
			after.nextVariant = before.nextVariant
			after.step = before.step
		end
		after.crafts = before.crafts
	end
	note(plot, "Changed", building.id)
end

local function move(plot: Plot, id: number, floor: number, x: number, z: number, rot: number): string
	local building = placed(plot, id)
	if building == nil then
		return Reason.UnknownBuilding
	end
	local ok, reason = Placement.canPlace(plot, building.typeId, floor, x, z, rot, building.config, id)
	if not ok then
		return reason
	elseif building.floor == floor and building.x == x and building.z == z and building.rot == rot then
		return OK
	end
	Model.unsettle(plot, building)
	building.floor = floor
	building.x = x
	building.z = z
	building.rot = rot
	resettle(plot, building)
	return OK
end

local function setTier(plot: Plot, id: number, tier: number): string
	local building = placed(plot, id)
	if building == nil then
		return Reason.UnknownBuilding
	elseif not isWhole(tier, building.tier + 1, #building.def.tiers) then
		return Reason.BadTier
	end
	building.tier = tier
	Model.applyTier(plot, building)
	note(plot, "Changed", id)
	return OK
end

local function configure(plot: Plot, id: number, rawConfig: number?, filter: string?): string
	local building = placed(plot, id)
	if building == nil then
		return Reason.UnknownBuilding
	end
	local kind = building.def.kind
	local config = configFor(plot.catalog, building.def, rawConfig, filter)
	if config == nil then
		return Reason.BadConfig
	end
	if kind == "lift" and config % 2 ~= building.config % 2 then
		local ok, reason =
			Placement.canPlace(plot, building.typeId, building.floor, building.x, building.z, building.rot, config, id)
		if not ok then
			return reason
		end
		Model.unsettle(plot, building)
		building.config = config
		resettle(plot, building)
		return OK
	end
	if (kind == "tube_in" or kind == "tube_out") and building.config ~= config then
		plot.dirty = true
	end
	building.config = config
	note(plot, "Changed", id)
	return OK
end

local function boost(plot: Plot, ids: { number }, permille: number, untilTick: number): string
	if type(ids) ~= "table" or not isWhole(permille, 1000, MAX_PERMILLE) or not isWhole(untilTick, 0, MAX_U32) then
		return Reason.BadCommand
	end
	for _, id in ids do
		local building = placed(plot, id)
		local station = building and building.station
		if station then
			local active: { Model.Boost } = {}
			for _, entry in station.boosts do
				if entry.untilTick > plot.tick then
					table.insert(active, entry)
				end
			end
			table.insert(active, { permille = permille, untilTick = untilTick })
			station.boosts = active
		end
	end
	return OK
end

local function setNextVariant(plot: Plot, id: number, variantId: string): string
	local variant = plot.catalog.variantIndex[variantId]
	local building = placed(plot, id)
	if variant == nil then
		return Reason.UnknownVariant
	elseif building == nil or building.def.kind ~= "drill" then
		return Reason.UnknownBuilding
	end
	local drill = building.station :: Model.Station
	drill.nextVariant = math.max(drill.nextVariant, variant)
	return OK
end

-- Pausing a drill, machine or generator, or letting it go again.
local function pause(plot: Plot, id: number, paused: boolean): string
	local building = placed(plot, id)
	local station = building and building.station
	if type(paused) ~= "boolean" then
		return Reason.BadCommand
	elseif building == nil or id < 1 or station == nil or station.op == Model.SELLER then
		return Reason.UnknownBuilding
	end
	if building.paused ~= paused then
		building.paused = paused
		note(plot, "Changed", id)
	end
	return OK
end

-- Throws away the items on a belt, or on its whole run. They are gone: not sold and not counted. `emptied` has the lanes
-- of the runs emptied so far this tick: no command adds items, so there is no need to follow one of them again.
local function clearBelt(plot: Plot, id: number, whole: boolean, emptied: Emptied): string
	local building = placed(plot, id)
	if type(whole) ~= "boolean" then
		return Reason.BadCommand
	elseif building == nil or #building.lanes == 0 then
		return Reason.UnknownBuilding
	end
	if plot.dirty then
		Links.rebuild(plot)
		table.clear(emptied)
	end
	if whole then
		local isNew = false
		for _, lane in building.lanes do
			isNew = isNew or not emptied[lane]
		end
		if isNew then
			for _, lane in Model.run(building) do
				lane.n = 0
				emptied[lane] = true
			end
		end
	else
		for _, lane in building.lanes do
			lane.n = 0
		end
	end
	return OK
end

local function reject(plot: Plot, command: Types.Command, reason: string)
	table.insert(plot.events, { kind = "Rejected", command = command, reason = reason } :: any)
end

-- The order a layout is placed in, and so the order its ids are given out in.
local function comesBefore(a: Types.LayoutBuilding, b: Types.LayoutBuilding): boolean
	for _, field in SORT_FIELDS do
		local left, right = (a :: any)[field], (b :: any)[field]
		if left ~= right then
			-- Anything left out comes first.
			return if left == nil or right == nil then left == nil else left < right
		end
	end
	return false
end

local function isPlaceable(entry: any): boolean
	return type(entry) == "table"
		and type(entry.typeId) == "string"
		and isWhole(entry.floor, 1, MAX_U16)
		and isWhole(entry.x, 0, Grid.SIZE)
		and isWhole(entry.z, 0, Grid.SIZE)
		and isWhole(entry.rot, 0, 3)
		and (entry.tier == nil or isWhole(entry.tier, 1, MAX_U16))
		and (entry.config == nil or isWhole(entry.config, 0, MAX_U16))
end

-- Places each building that fits, and reports each that doesn't.
local function loadLayout(plot: Plot, buildings: { Types.LayoutBuilding }): string
	if type(buildings) ~= "table" then
		return Reason.BadCommand
	end
	local sorted = {}
	for _, entry in buildings do
		if not isPlaceable(entry) then
			return Reason.BadCommand
		end
		table.insert(sorted, entry)
	end
	table.sort(sorted, comesBefore)
	for _, entry in sorted do
		local reason = place(plot, entry)
		if reason ~= OK then
			local command = table.clone(entry) :: any
			command.kind = "Place"
			reject(plot, command, reason)
		end
	end
	return OK
end

local function unlockFloor(plot: Plot, floor: number): string
	if not isWhole(floor, 1, #plot.catalog.floors) then
		return Reason.UnknownFloor
	elseif floor <= plot.floors then
		return Reason.FloorUnlocked
	end
	Model.openFloors(plot, floor)
	return OK
end

local function unlockRecipe(plot: Plot, id: string): string
	local recipe = plot.catalog.recipeById[id]
	if recipe == nil then
		return Reason.UnknownRecipe
	elseif not recipe.boosted or plot.unlocked[recipe.index] then
		return Reason.RecipeUnlocked
	end
	Model.unlockRecipe(plot, recipe)
	return OK
end

local function run(plot: Plot, command: Types.Command, emptied: Emptied): string
	if command.kind == "Place" then
		return place(plot, command)
	elseif command.kind == "Remove" then
		return remove(plot, command.id)
	elseif command.kind == "Move" then
		return move(plot, command.id, command.floor, command.x, command.z, command.rot)
	elseif command.kind == "SetTier" then
		return setTier(plot, command.id, command.tier)
	elseif command.kind == "Configure" then
		return configure(plot, command.id, command.config, command.filter)
	elseif command.kind == "UnlockFloor" then
		return unlockFloor(plot, command.floor)
	elseif command.kind == "UnlockRecipe" then
		return unlockRecipe(plot, command.recipeId)
	elseif command.kind == "SetSpeed" then
		if not isWhole(command.permille, 0, MAX_PERMILLE) then
			return Reason.BadCommand
		end
		plot.speed = command.permille
		return OK
	elseif command.kind == "Boost" then
		return boost(plot, command.buildingIds, command.permille, command.untilTick)
	elseif command.kind == "SetNextVariant" then
		return setNextVariant(plot, command.drillId, command.variant)
	elseif command.kind == "ClearItems" then
		Model.clearItems(plot)
		return OK
	elseif command.kind == "ClearBelt" then
		return clearBelt(plot, command.id, command.whole, emptied)
	elseif command.kind == "Pause" then
		return pause(plot, command.id, command.paused)
	elseif command.kind == "LoadLayout" then
		return loadLayout(plot, command.buildings)
	end
	return Reason.BadCommand
end

-- Applies the commands waiting for this tick, in the order they came.
function Commands.run(plot: Plot)
	local queue = plot.queue
	plot.queue = {}
	local emptied: Emptied = {}
	for _, command in queue do
		local reason = run(plot, command, emptied)
		if reason ~= OK then
			reject(plot, command, reason)
		end
	end
end

return Commands
