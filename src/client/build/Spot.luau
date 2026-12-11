--!strict
-- Where a building can go.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Preview = require(script.Parent.Preview)

local Spot = {}

-- How near the middle of a node, in cells, a drill jumps to it.
local SNAP_CELLS = 3

-- Whether a building fits, and the reason. Belts are in the way of nothing but drills and other belts: the third result
-- lists the ones to take up first. `config` and `ignoreId` are the same as for Placement.canPlace.
function Spot.check(
	preview: Preview.Preview,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	config: number?,
	ignoreId: number?
): (boolean, string, { Preview.Building })
	local replaced: { Preview.Building } = {}
	local restore: { () -> () } = {}
	local kind = Kinds.of[typeId]
	if kind ~= "belt" and kind ~= "drill" then
		local width, depth = Kinds.size(typeId, rot)
		for cellZ = z, z + depth - 1 do
			for cellX = x, x + width - 1 do
				local there = preview:at(floor, cellX, cellZ)
				-- One that the simulation doesn't have yet can't be taken up.
				if there and there.id > 0 and there.id ~= ignoreId and Kinds.of[there.typeId] == "belt" then
					table.insert(replaced, there)
					table.insert(restore, preview:lift(there))
				end
			end
		end
	end
	local ok, reason = Placement.canPlace(preview.placement, typeId, floor, x, z, rot, config, ignoreId)
	for _, putBack in restore do
		putBack()
	end
	return ok, reason, if ok then replaced else {}
end

-- The nodes on a floor, as the cells of their north-west corners, with whether each is free.
function Spot.nodes(preview: Preview.Preview, floor: number): { { x: number, z: number, free: boolean } }
	local list = {}
	local def = Content.floors[floor]
	if def then
		for _, node in def.nodes do
			table.insert(list, { x = node.x, z = node.z, free = preview:at(floor, node.x, node.z) == nil })
		end
	end
	return list
end

-- The north-west cell of a building with the player pointing at its middle: `x` and `z` are in cells, with fractions.
-- A drill goes to a node nearby, a free one if it can. `ignoreId` is a building that is being moved.
function Spot.under(
	preview: Preview.Preview,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	ignoreId: number?
): (number, number)
	if Kinds.of[typeId] == "drill" then
		local best: { x: number, z: number }? = nil
		local bestDistance = math.huge
		for _, node in Spot.nodes(preview, floor) do
			local middle = Content.nodeSize / 2
			local distance = math.max(math.abs(x - node.x - middle), math.abs(z - node.z - middle))
			local there = preview:at(floor, node.x, node.z)
			local free = node.free or (there ~= nil and there.id == ignoreId)
			if distance <= SNAP_CELLS then
				-- A taken one only if there's nothing else.
				local score = distance + (if free then 0 else SNAP_CELLS)
				if score < bestDistance then
					best, bestDistance = node, score
				end
			end
		end
		if best then
			return best.x, best.z
		end
	end
	local width, depth = Kinds.size(typeId, rot)
	local function corner(middle: number, size: number): number
		return math.clamp(math.floor(middle - size / 2 + 0.5), 0, Grid.SIZE - size)
	end
	return corner(x, width), corner(z, depth)
end

-- Everything on a floor that is at least partly inside a rectangle of cells.
function Spot.inside(
	preview: Preview.Preview,
	floor: number,
	fromX: number,
	fromZ: number,
	toX: number,
	toZ: number
): { Preview.Building }
	local list: { Preview.Building } = {}
	local seen: { [number]: boolean } = {}
	for z = math.max(math.min(fromZ, toZ), 0), math.min(math.max(fromZ, toZ), Grid.SIZE - 1) do
		for x = math.max(math.min(fromX, toX), 0), math.min(math.max(fromX, toX), Grid.SIZE - 1) do
			local building = preview:at(floor, x, z)
			-- Not the Core, or anything that isn't there yet.
			if building and building.id > 0 and not seen[building.id] then
				seen[building.id] = true
				table.insert(list, building)
			end
		end
	end
	return list
end

return Spot
