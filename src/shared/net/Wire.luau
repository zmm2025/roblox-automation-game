--!strict
-- Turns the simulation's commands and layouts into what is sent between the server and clients, and back. Ids become
-- their place in the content tables, which are the same on both sides.

local Catalog = require("../sim/Catalog")
local Grid = require("../sim/Grid")
local Types = require("../sim/Types")

export type Building = {
	typeIndex: number,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	config: number,
	paused: boolean,
}

-- The same as network.blink's.
export type Command =
	{
		kind: "Place",
		typeIndex: number,
		floor: number,
		x: number,
		z: number,
		rot: number,
		tier: number,
		config: number,
		paused: boolean,
	}
	| { kind: "Remove", id: number }
	| { kind: "Move", id: number, floor: number, x: number, z: number, rot: number }
	| { kind: "SetTier", id: number, tier: number }
	| { kind: "Configure", id: number, config: number }
	| { kind: "UnlockFloor", floor: number }
	| { kind: "UnlockRecipe", recipe: number }
	| { kind: "SetSpeed", permille: number }
	| { kind: "Boost", buildingIds: { number }, permille: number, untilTick: number }
	| { kind: "SetNextVariant", drillId: number, variant: number }
	| { kind: "ClearItems" }
	| { kind: "ClearBelt", id: number, whole: boolean }
	| { kind: "Pause", id: number, paused: boolean }
	| { kind: "LoadLayout", buildings: { Building } }

-- What a player's build request can hold.
local PLAYER_KINDS =
	{ Place = true, Remove = true, Move = true, SetTier = true, Configure = true, ClearBelt = true, Pause = true }

local U8, U16, U32 = 0xFF, 0xFFFF, 0xFFFFFFFF

-- Added to a building's cell in a packed layout when its config follows, and when it is paused.
local CONFIGURED = 0x8000
local PAUSED = 0x4000

local Wire = {}
Wire.__index = Wire

export type Wire = typeof(setmetatable(
	{} :: {
		content: Types.Content,
		typeIndex: { [string]: number },
		itemIndex: { [string]: number },
		variantIndex: { [string]: number },
		recipeIndex: { [string]: number },
	},
	Wire
))

local function indexOf(list: { any }): { [string]: number }
	local index = {}
	for i, entry in list do
		index[entry.id] = i
	end
	return index
end

function Wire.new(content: Types.Content): Wire
	return setmetatable({
		content = content,
		typeIndex = indexOf(content.buildings),
		itemIndex = indexOf(content.items),
		variantIndex = indexOf(content.variants),
		recipeIndex = indexOf(content.recipes),
	}, Wire)
end

local function fits(value: unknown, most: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 0 and value <= most
end

-- A config and filter as one number, or nil when they make no sense.
local function packConfig(self: Wire, config: number?, filter: string?): number?
	if filter == Catalog.ANY_VARIANT_FILTER then
		return Catalog.ANY_VARIANT
	elseif filter ~= nil then
		return self.itemIndex[filter]
	end
	local value = config or 0
	return if fits(value, U16) then value else nil
end

local function packBuilding(self: Wire, from: Types.LayoutBuilding): Building?
	local typeIndex = self.typeIndex[from.typeId]
	local tier = from.tier or 1
	local config = packConfig(self, from.config, from.filter)
	if
		typeIndex
		and config
		and fits(from.floor, U8)
		and fits(from.x, U8)
		and fits(from.z, U8)
		and fits(from.rot, 3)
		and fits(tier, U8)
	then
		return {
			typeIndex = typeIndex,
			floor = from.floor,
			x = from.x,
			z = from.z,
			rot = from.rot,
			tier = tier,
			config = config,
			paused = from.paused == true,
		}
	end
	return nil
end

local function unpackBuilding(self: Wire, from: Building): Types.LayoutBuilding?
	local def = self.content.buildings[from.typeIndex]
	if def == nil then
		return nil
	end
	local building: Types.LayoutBuilding = {
		typeId = def.id,
		floor = from.floor,
		x = from.x,
		z = from.z,
		rot = from.rot,
		tier = from.tier,
		config = from.config,
	}
	if from.paused then
		building.paused = true
	end
	return building
end

-- A command ready to send, or nil when there is something wrong with it.
function Wire.pack(self: Wire, command: Types.Command): Command?
	if command.kind == "Place" then
		local building = packBuilding(self, command)
		if building then
			return {
				kind = "Place",
				typeIndex = building.typeIndex,
				floor = building.floor,
				x = building.x,
				z = building.z,
				rot = building.rot,
				tier = building.tier,
				config = building.config,
				paused = building.paused,
			}
		end
	elseif command.kind == "Remove" then
		if fits(command.id, U32) then
			return { kind = "Remove", id = command.id }
		end
	elseif command.kind == "Move" then
		if
			fits(command.id, U32)
			and fits(command.floor, U8)
			and fits(command.x, U8)
			and fits(command.z, U8)
			and fits(command.rot, 3)
		then
			return {
				kind = "Move",
				id = command.id,
				floor = command.floor,
				x = command.x,
				z = command.z,
				rot = command.rot,
			}
		end
	elseif command.kind == "SetTier" then
		if fits(command.id, U32) and fits(command.tier, U8) then
			return { kind = "SetTier", id = command.id, tier = command.tier }
		end
	elseif command.kind == "Configure" then
		local config = packConfig(self, command.config, command.filter)
		if fits(command.id, U32) and config then
			return { kind = "Configure", id = command.id, config = config }
		end
	elseif command.kind == "UnlockFloor" then
		if fits(command.floor, U8) then
			return { kind = "UnlockFloor", floor = command.floor }
		end
	elseif command.kind == "UnlockRecipe" then
		local recipe = self.recipeIndex[command.recipeId]
		if recipe then
			return { kind = "UnlockRecipe", recipe = recipe }
		end
	elseif command.kind == "SetSpeed" then
		if fits(command.permille, U32) then
			return { kind = "SetSpeed", permille = command.permille }
		end
	elseif command.kind == "Boost" then
		if #command.buildingIds <= U16 and fits(command.permille, U32) and fits(command.untilTick, U32) then
			local ids = {}
			for _, id in command.buildingIds do
				if not fits(id, U32) then
					return nil
				end
				table.insert(ids, id)
			end
			return { kind = "Boost", buildingIds = ids, permille = command.permille, untilTick = command.untilTick }
		end
	elseif command.kind == "SetNextVariant" then
		local variant = self.variantIndex[command.variant]
		if fits(command.drillId, U32) and variant then
			return { kind = "SetNextVariant", drillId = command.drillId, variant = variant }
		end
	elseif command.kind == "ClearItems" then
		return { kind = "ClearItems" }
	elseif command.kind == "ClearBelt" then
		if fits(command.id, U32) and type(command.whole) == "boolean" then
			return { kind = "ClearBelt", id = command.id, whole = command.whole }
		end
	elseif command.kind == "Pause" then
		if fits(command.id, U32) and type(command.paused) == "boolean" then
			return { kind = "Pause", id = command.id, paused = command.paused }
		end
	elseif command.kind == "LoadLayout" then
		if #command.buildings <= U16 then
			local buildings = {}
			for _, entry in command.buildings do
				-- A building that isn't in the game any more is left out.
				local building = packBuilding(self, entry)
				if building then
					table.insert(buildings, building)
				end
			end
			return { kind = "LoadLayout", buildings = buildings }
		end
	end
	return nil
end

-- Whether a player may ask for a command, rather than only the server's own code.
function Wire.isForPlayers(kind: string): boolean
	return PLAYER_KINDS[kind] == true
end

-- What pack was given, or nil when it names something that isn't in the content tables.
function Wire.unpack(self: Wire, command: Command): Types.Command?
	if command.kind == "Place" then
		local building = unpackBuilding(self, command)
		if building == nil then
			return nil
		end
		local place: Types.Command = {
			kind = "Place",
			typeId = building.typeId,
			floor = building.floor,
			x = building.x,
			z = building.z,
			rot = building.rot,
			tier = building.tier,
			config = building.config,
		}
		if building.paused then
			place.paused = true
		end
		return place
	elseif command.kind == "SetNextVariant" then
		local variant = self.content.variants[command.variant]
		return if variant then { kind = "SetNextVariant", drillId = command.drillId, variant = variant.id } else nil
	elseif command.kind == "UnlockRecipe" then
		local recipe = self.content.recipes[command.recipe]
		return if recipe then { kind = "UnlockRecipe", recipeId = recipe.id } else nil
	elseif command.kind == "LoadLayout" then
		local buildings = {}
		for _, entry in command.buildings do
			local building = unpackBuilding(self, entry)
			if building then
				table.insert(buildings, building)
			end
		end
		return { kind = "LoadLayout", buildings = buildings }
	end
	return command :: any
end

-- What is built on a plot, small enough to send to everyone.
function Wire.packLayout(self: Wire, layout: { Types.LayoutBuilding }): buffer
	local data = buffer.create(#layout * 6)
	local size = 0
	for _, entry in layout do
		local building = packBuilding(self, entry)
		if building then
			local configured = building.config ~= 0
			local cell = Grid.cell(building.x, building.z)
				+ (if configured then CONFIGURED else 0)
				+ (if building.paused then PAUSED else 0)
			buffer.writeu8(data, size, building.typeIndex)
			buffer.writeu8(data, size + 1, building.floor * 16 + building.rot * 4 + building.tier - 1)
			buffer.writeu16(data, size + 2, cell)
			size += 4
			if configured then
				buffer.writeu16(data, size, building.config)
				size += 2
			end
		end
	end
	local trimmed = buffer.create(size)
	buffer.copy(trimmed, 0, data, 0, size)
	return trimmed
end

function Wire.unpackLayout(self: Wire, data: buffer): { Types.LayoutBuilding }
	local layout: { Types.LayoutBuilding } = {}
	local at = 0
	while at < buffer.len(data) do
		local typeIndex = buffer.readu8(data, at)
		local packed = buffer.readu8(data, at + 1)
		local cell = buffer.readu16(data, at + 2)
		local config = 0
		at += 4
		if cell >= CONFIGURED then
			cell -= CONFIGURED
			config = buffer.readu16(data, at)
			at += 2
		end
		local paused = cell >= PAUSED
		if paused then
			cell -= PAUSED
		end
		local x, z = Grid.at(cell)
		local building = unpackBuilding(self, {
			typeIndex = typeIndex,
			floor = packed // 16,
			x = x,
			z = z,
			rot = packed // 4 % 4,
			tier = packed % 4 + 1,
			config = config,
			paused = paused,
		})
		if building then
			table.insert(layout, building)
		end
	end
	return layout
end

return Wire
