--!strict
-- Guesses which way round a building should go, from what is around it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Feeds = require(script.Parent.Feeds)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Ports = require(script.Parent.Ports)
local Preview = require(script.Parent.Preview)

local Orient = {}

-- How far off a drill looks for a belt, in cells.
local NEAR_CELLS = 8

-- Points for each way round.
local FRONT_JOINS = 4
local FRONT_BLOCKED = -3
-- Joining a line that ends at a machine that can't use what it digs, which would jam it.
local FRONT_JAMS = -6
local FED = 2
local FED_FROM_BEHIND = 1
local FED_INTO_FRONT = -5
local POINTS_THERE = 1
local CURRENT = 0.5

-- Something small that carries on from whatever feeds it.
local function carryOn(
	preview: Preview.Preview,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number
): number
	local view = preview.layout
	local found: number? = nil
	for turn = 0, 3 do
		-- Starting from the back, so that it keeps facing the way it does if it can.
		local side = (rot + 2 + turn) % 4
		if found == nil and Ports.fedFrom(view, floor, x, z, side) then
			found = Grid.opposite(side)
		end
	end
	if found and Kinds.of[typeId] == "belt" then
		return Ports.aim(view, floor, x, z, found)
	end
	return found or rot
end

-- Which way from the middle of a drill to the nearest belt, or else the Core.
local function wayOut(
	preview: Preview.Preview,
	floor: number,
	x: number,
	z: number,
	width: number,
	depth: number
): number
	local core = preview.placement.catalog.content.core
	local fromX, fromZ = x + width / 2, z + depth / 2
	local toX, toZ = core.x + core.width / 2, core.z + core.depth / 2
	local nearest = NEAR_CELLS
	preview:each(function(building)
		if building.floor == floor and Kinds.of[building.typeId] == "belt" then
			local dx, dz = building.x + 0.5 - fromX, building.z + 0.5 - fromZ
			-- The position breaks ties, as buildings come in no particular order.
			local distance = math.abs(dx) + math.abs(dz) + (building.x + building.z * Grid.SIZE) * 1e-5
			if distance < nearest then
				nearest = distance
				toX, toZ = building.x + 0.5, building.z + 0.5
			end
		end
	end)
	local dx, dz = toX - fromX, toZ - fromZ
	if math.abs(dx) > math.abs(dz) then
		return if dx > 0 then 1 else 3
	end
	return if dz > 0 then 2 else 0
end

-- The best way round for a building at a place. `rot` is how it is now, which it keeps unless there's a reason not to.
function Orient.best(preview: Preview.Preview, typeId: string, floor: number, x: number, z: number, rot: number): number
	local kind = Kinds.of[typeId]
	local def = preview.placement.catalog.byId[typeId]
	if not Placement.hasFront(def) then
		return if kind == "seller" then rot else carryOn(preview, typeId, floor, x, z, rot)
	end

	local view = preview.layout
	local best, bestScore = rot, -math.huge
	local target: number? = nil
	-- What a drill digs, so that it doesn't join a line that ends at a machine that can't use it.
	local digs: { string } = if kind == "drill" then Feeds.dugAt(preview, floor, x, z) else {}
	if kind == "drill" then
		local width, depth = Grid.size(def.width, def.depth, rot)
		target = wayOut(preview, floor, x, z, width, depth)
	end
	for turn = 0, 3 do
		local facing = (rot + turn) % 4
		local width, depth = Grid.size(def.width, def.depth, facing)
		local score = if turn == 0 then CURRENT else 0
		if facing == target then
			score += POINTS_THERE
		end

		local joins, blocked, jams = false, 0, false
		local outputs = Placement.outputs(def, x, z, facing)
		for _, cell in outputs do
			local aheadX, aheadZ = Ports.beside(cell.x, cell.z, facing)
			if Ports.accepts(view, floor, aheadX, aheadZ, facing) then
				for _, item in digs do
					jams = jams or not Feeds.fits(preview, floor, aheadX, aheadZ, facing, item)
				end
				joins = true
			elseif not Grid.inBounds(aheadX, aheadZ) or preview:at(floor, aheadX, aheadZ) ~= nil then
				blocked += 1
			end
		end
		if jams then
			score += FRONT_JAMS
		elseif joins then
			score += FRONT_JOINS
		elseif blocked == #outputs then
			score += FRONT_BLOCKED
		end

		if kind ~= "drill" then
			Layout.around(x, z, width, depth, function(cellX, cellZ)
				-- The way from this cell into the building, if it's next to it.
				local dir = if cellZ < z
					then 2
					elseif cellZ >= z + depth then 0
					elseif cellX < x then 1
					elseif cellX >= x + width then 3
					else nil
				if dir and Layout.sends(view, preview:at(floor, cellX, cellZ), floor, dir) then
					if dir == Grid.opposite(facing) then
						score += FED_INTO_FRONT
					else
						score += FED + (if dir == facing then FED_FROM_BEHIND else 0)
					end
				end
			end)
		end
		if score > bestScore then
			best, bestScore = facing, score
		end
	end
	return best
end

return Orient
