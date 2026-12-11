--!strict
-- Where a building may go. The simulation, the server and the client's build preview all ask here.

local Catalog = require("./Catalog")
local Grid = require("./Grid")

-- What canPlace needs to know about a plot. world:placement(plotId) returns one.
export type View = {
	catalog: Catalog.Catalog,
	-- How many floors are unlocked.
	floors: number,
	-- grid[floor][cell key] is the building there, or false.
	grid: { { any } },
}

local Placement = {}

-- Why something was refused. The values never change, so they can be sent and stored.
Placement.Reason = table.freeze({
	Ok = "Ok",
	-- canPlace
	UnknownType = "UnknownType",
	BadRotation = "BadRotation",
	FloorLocked = "FloorLocked",
	OutOfBounds = "OutOfBounds",
	Blocked = "Blocked",
	Occupied = "Occupied",
	OnNode = "OnNode",
	NotOnNode = "NotOnNode",
	-- Other commands
	BadCommand = "BadCommand",
	UnknownBuilding = "UnknownBuilding",
	BadTier = "BadTier",
	BadConfig = "BadConfig",
	UnknownFloor = "UnknownFloor",
	FloorUnlocked = "FloorUnlocked",
	UnknownVariant = "UnknownVariant",
	UnknownRecipe = "UnknownRecipe",
	RecipeUnlocked = "RecipeUnlocked",
})

local Reason = Placement.Reason

local function isWhole(value: unknown): boolean
	return type(value) == "number" and value % 1 == 0
end

-- The building on a cell, if there is one.
function Placement.at(view: View, floor: number, x: number, z: number): any?
	local cells = view.grid[floor]
	if cells == nil or not Grid.inBounds(x, z) then
		return nil
	end
	return cells[Grid.cell(x, z)] or nil
end

-- The other floor of a lift placed on `floor`.
function Placement.liftFloor(floor: number, config: number?): number
	return if (config or 0) % 2 == 1 then floor - 1 else floor + 1
end

-- Whether items come out of a building's front edge. Nothing goes in there.
function Placement.hasFront(def: Catalog.Building): boolean
	return def.kind == "drill" or def.kind == "machine" or def.passThrough
end

-- The cells items come out of, from left to right as seen from behind. They leave in the direction `rot`. Only drills,
-- machines and generators have any.
function Placement.outputs(def: Catalog.Building, x: number, z: number, rot: number): { { x: number, z: number } }
	local cells = {}
	if Placement.hasFront(def) then
		for i = 0, def.width - 1 do
			local outX, outZ = Grid.rotate(def.width, def.depth, i, 0, rot)
			table.insert(cells, { x = x + outX, z = z + outZ })
		end
	end
	return cells
end

local function checkCells(
	view: View,
	floor: number,
	x: number,
	z: number,
	width: number,
	depth: number,
	ignoreId: number?
): string
	if floor < 1 or floor > view.floors then
		return Reason.FloorLocked
	end
	if not (Grid.inBounds(x, z) and Grid.inBounds(x + width - 1, z + depth - 1)) then
		return Reason.OutOfBounds
	end
	local cells = view.grid[floor]
	local floorInfo = view.catalog.floors[floor]
	local reason = Reason.Ok
	for cellZ = z, z + depth - 1 do
		for cellX = x, x + width - 1 do
			local key = Grid.cell(cellX, cellZ)
			local occupant = cells[key]
			if floorInfo.blocked[key] then
				return Reason.Blocked
			elseif occupant and occupant.id ~= ignoreId then
				return Reason.Occupied
			elseif floorInfo.nodes[key] then
				reason = Reason.OnNode
			end
		end
	end
	return reason
end

-- Whether a building fits with its north-west corner at (x, z) once rotated. `config` only matters for a lift, and
-- `ignoreId` is a building to look through, for moving it. The second result is a Reason.
function Placement.canPlace(
	view: View,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	config: number?,
	ignoreId: number?
): (boolean, string)
	local def = view.catalog.byId[typeId]
	if def == nil then
		return false, Reason.UnknownType
	elseif not isWhole(rot) or rot < 0 or rot > 3 then
		return false, Reason.BadRotation
	elseif not isWhole(floor) then
		return false, Reason.FloorLocked
	elseif not isWhole(x) or not isWhole(z) then
		return false, Reason.OutOfBounds
	end

	local width, depth = Grid.size(def.width, def.depth, rot)
	local reason = checkCells(view, floor, x, z, width, depth, ignoreId)
	if def.kind == "drill" then
		if reason == Reason.OnNode or reason == Reason.Ok then
			local node = view.catalog.floors[floor].nodes[Grid.cell(x, z)]
			local onNode = node ~= nil and node.x == x and node.z == z
			reason = if onNode then Reason.Ok else Reason.NotOnNode
		end
	elseif def.kind == "lift" and reason == Reason.Ok then
		reason = checkCells(view, Placement.liftFloor(floor, config), x, z, width, depth, ignoreId)
	end
	return reason == Reason.Ok, reason
end

return Placement
