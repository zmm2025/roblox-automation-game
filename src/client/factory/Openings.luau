--!strict
-- Where a building takes items in and where it sends them out, cell by cell, as the simulation has it. The marks on
-- the models, on the ghosts and round the Core are all drawn from this, so that what a side shows is what it does.
--   Openings.of("forge", 0) --> two ways out along the north edge, and six ways in round the other three

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.sim.Catalog)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)

export type Way = "in" | "out"

-- One side of one cell. `x` and `z` count from the footprint's north-west corner, once it's turned.
export type Opening = { x: number, z: number, dir: number, way: Way }

local Openings = {}

local catalog = Catalog.of(Content)

-- Kinds that are one solid thing with openings round them. Everything else is part of a line, and its own shape and
-- arrows say which way it goes.
local SOLID: { [string]: boolean } = { drill = true, machine = true, generator = true, seller = true }

local cache: { [string]: { Opening } } = {}

-- The openings round a footprint. `front` is the side that items come out of, or nil when nothing comes out, and
-- `takes` is whether items go in at all the other sides.
function Openings.around(width: number, depth: number, front: number?, takes: boolean): { Opening }
	local list: { Opening } = {}
	local function side(x: number, z: number, dir: number)
		if dir == front then
			table.insert(list, { x = x, z = z, dir = dir, way = "out" })
		elseif takes then
			table.insert(list, { x = x, z = z, dir = dir, way = "in" })
		end
	end
	for x = 0, width - 1 do
		side(x, 0, 0)
		side(x, depth - 1, 2)
	end
	for z = 0, depth - 1 do
		side(width - 1, z, 1)
		side(0, z, 3)
	end
	return list
end

-- The openings of a building facing `rot`. None for a belt or anything else that is part of a line.
function Openings.of(typeId: string, rot: number): { Opening }
	local key = `{typeId} {rot}`
	local found = cache[key]
	if found then
		return found
	end
	local def = catalog.byId[typeId]
	local list: { Opening } = {}
	if def and SOLID[def.kind] then
		local width, depth = Grid.size(def.width, def.depth, rot)
		-- The same as Links.receiver: a drill takes nothing, and nothing goes in at a front that items come out of.
		local front = if Placement.hasFront(def) then rot else nil
		list = Openings.around(width, depth, front, def.kind ~= "drill")
	end
	cache[key] = list
	return list
end

-- The Core's openings: every side of it that a belt can reach. It only takes things in.
function Openings.core(): { Opening }
	local found = cache.core
	if found then
		return found
	end
	local core = Content.core
	local list: { Opening } = {}
	for _, opening in Openings.around(core.width, core.depth, nil, true) do
		local x = core.x + opening.x + Grid.DX[opening.dir + 1]
		local z = core.z + opening.z + Grid.DZ[opening.dir + 1]
		if Grid.inBounds(x, z) then
			table.insert(list, opening)
		end
	end
	cache.core = list
	return list
end

-- Whether a building has a side that takes items in, and one that sends them out.
function Openings.has(typeId: string): (boolean, boolean)
	local takes, sends = false, false
	for _, opening in Openings.of(typeId, 0) do
		takes = takes or opening.way == "in"
		sends = sends or opening.way == "out"
	end
	return takes, sends
end

return Openings
