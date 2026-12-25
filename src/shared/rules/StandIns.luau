--!strict
-- Belts that run through the place of a machine that can't be paid for yet, from its way in to its way out, so that its
-- line sells what it has until the machine is back.

local Grid = require("../sim/Grid")
local Lookup = require("./Lookup")
local Placement = require("../sim/Placement")
local Types = require("../sim/Types")

type Cell = { x: number, z: number }

local StandIns = {}

local DX, DZ = Grid.DX, Grid.DZ

-- Whether something sends goods out of one of its cells in a direction. Only the ways that a bridge or a splitter could
-- send them, whether or not they do.
local function sends(there: any, dir: number): boolean
	local def = Lookup.buildings[there.typeId]
	local kind = if def then def.kind else "seller"
	if kind == "splitter" or kind == "sorter" or kind == "bridge" then
		return dir ~= (there.rot + 2) % 4
	end
	return dir == there.rot and kind ~= "generator" and kind ~= "seller" and kind ~= "tube_in"
end

-- Whether something could take goods that come in a direction.
local function takes(there: any, dir: number): boolean
	local def = Lookup.buildings[there.typeId]
	if def == nil then
		-- The Core Drill.
		return true
	elseif def.kind == "belt" or Placement.hasFront(def :: any) then
		return def.kind ~= "drill" and dir ~= (there.rot + 2) % 4
	elseif def.kind == "splitter" or def.kind == "sorter" or def.kind == "lift" then
		return dir == there.rot
	end
	return def.kind ~= "tube_out"
end

-- Puts the shortest first, and leaves those of the same length in their order.
local function sortByLength(ways: { { Types.LayoutBuilding } })
	local order: { [any]: number } = {}
	for index, way in ways do
		order[way] = #way * 1000 + index
	end
	table.sort(ways, function(a, b)
		return order[a] < order[b]
	end)
end

-- The ways that belts could run through a machine's place, the best first. `at` gives what is or will be on a cell of
-- the machine's floor. Each one joins every way in to one way out, or, after those, a single way in.
function StandIns.of(entry: Types.LayoutBuilding, at: (x: number, z: number) -> any?): { { Types.LayoutBuilding } }
	local def = Lookup.buildings[entry.typeId]
	local width, depth = Grid.size(def.width, def.depth, entry.rot)
	local rot = entry.rot
	local function isInside(x: number, z: number): boolean
		return x >= entry.x and z >= entry.z and x < entry.x + width and z < entry.z + depth
	end

	local ways: { Cell } = {}
	for z = entry.z, entry.z + depth - 1 do
		for x = entry.x, entry.x + width - 1 do
			for dir = 0, 3 do
				local fromX, fromZ = x - DX[dir + 1], z - DZ[dir + 1]
				-- A lift takes goods only from behind.
				if dir ~= (rot + 2) % 4 and (def.kind ~= "lift" or dir == rot) and not isInside(fromX, fromZ) then
					local there = at(fromX, fromZ)
					if there and sends(there, dir) then
						table.insert(ways, { x = x, z = z })
					end
				end
			end
		end
	end
	local outs: { Cell } = if def.kind == "lift"
		then { { x = entry.x, z = entry.z } }
		else Placement.outputs(def :: any, entry.x, entry.z, rot)

	local all: { { Types.LayoutBuilding } } = {}
	local singles: { { Types.LayoutBuilding } } = {}
	for _, out in outs do
		local ahead = at(out.x + DX[rot + 1], out.z + DZ[rot + 1])
		if #ways == 0 or not ahead or not takes(ahead, rot) then
			continue
		end
		-- The way each cell sends goods on, spreading from the way out.
		local toward: { [number]: number } = { [Grid.cell(out.x, out.z)] = rot }
		local reached = { out }
		local index = 1
		while index <= #reached do
			local cell = reached[index]
			index += 1
			for turn = 0, 3 do
				local dir = (rot + turn) % 4
				local x, z = cell.x - DX[dir + 1], cell.z - DZ[dir + 1]
				local key = Grid.cell(x, z)
				if isInside(x, z) and toward[key] == nil then
					toward[key] = dir
					table.insert(reached, { x = x, z = z })
				end
			end
		end
		local function through(from: { Cell }): { Types.LayoutBuilding }
			local belts: { Types.LayoutBuilding } = {}
			local laid: { [number]: boolean } = {}
			for _, way in from do
				local x, z = way.x, way.z
				while isInside(x, z) and not laid[Grid.cell(x, z)] do
					local key = Grid.cell(x, z)
					local dir = toward[key]
					laid[key] = true
					table.insert(belts, { typeId = "belt", floor = entry.floor, x = x, z = z, rot = dir })
					x += DX[dir + 1]
					z += DZ[dir + 1]
				end
			end
			return belts
		end
		table.insert(all, through(ways))
		if #ways > 1 then
			for _, way in ways do
				table.insert(singles, through({ way }))
			end
		end
	end
	sortByLength(all)
	sortByLength(singles)
	table.move(singles, 1, #singles, #all + 1, all)
	return all
end

return StandIns
