--!strict
-- What joins up with what: which cells take items in, and which send them out.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Layout = require(script.Parent.Parent.factory.Layout)

type View = Layout.View

local Ports = {}

-- Kinds of building that are one solid thing, rather than part of a line.
Ports.solid = table.freeze({ drill = true, machine = true, generator = true, seller = true }) :: {
	[string]: boolean,
}

function Ports.kindOf(view: View, building: any?): string?
	return if building then view.kinds[building.typeId] else nil
end

-- The cell next to one, in a direction.
function Ports.beside(x: number, z: number, dir: number): (number, number)
	return x + Grid.DX[dir + 1], z + Grid.DZ[dir + 1]
end

-- Whether an item going in a direction can get into what is on a cell.
function Ports.accepts(view: View, floor: number, x: number, z: number, dir: number): boolean
	local building = view.at(floor, x, z)
	local kind = Ports.kindOf(view, building)
	if building == nil then
		return false
	elseif kind == "belt" or kind == "machine" or kind == "generator" then
		return dir ~= Grid.opposite(building.rot)
	elseif kind == "splitter" or kind == "sorter" then
		return dir == building.rot
	elseif kind == "lift" then
		return dir == building.rot and building.floor == floor
	elseif kind == "bridge" then
		return dir == building.rot or dir == Layout.crossing(view, building)
	end
	return kind == "seller"
end

-- Whether what is on one side of a cell sends items into it.
function Ports.fedFrom(view: View, floor: number, x: number, z: number, side: number): boolean
	local fromX, fromZ = Ports.beside(x, z, side)
	return Layout.sends(view, view.at(floor, fromX, fromZ), floor, Grid.opposite(side))
end

-- The way a belt should go to end up in something. `rot`, unless that leads nowhere and there's a machine or a seller
-- beside the belt. `ignore` is a building not to go into.
function Ports.aim(view: View, floor: number, x: number, z: number, rot: number, ignore: any?): number
	local aheadX, aheadZ = Ports.beside(x, z, rot)
	if Ports.accepts(view, floor, aheadX, aheadZ, rot) then
		return rot
	end
	local best = rot
	for _, turn in { 1, 3 } do
		local dir = (rot + turn) % 4
		local toX, toZ = Ports.beside(x, z, dir)
		local building = view.at(floor, toX, toZ)
		local kind = Ports.kindOf(view, building)
		if building and building ~= ignore and Ports.solid[kind :: string] then
			if Ports.accepts(view, floor, toX, toZ, dir) and (kind == "seller" or best == rot) then
				best = dir
			end
		end
	end
	return best
end

return Ports
