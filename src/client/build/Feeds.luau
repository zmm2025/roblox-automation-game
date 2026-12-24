--!strict
-- Where a line leads and whether what goes onto it can be used there. A machine refuses anything none of its recipes
-- takes, and the belt behind it waits, so build mode and the guide keep from putting an item onto a line that ends at
-- a machine that can't use it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Ports = require(script.Parent.Ports)
local Preview = require(script.Parent.Preview)

local Feeds = {}

-- uses[typeId][item]: what each machine and the Generator take. A boosted recipe doesn't count, as it may be locked.
local uses: { [string]: { [string]: boolean } } = {}
for _, recipe in Content.recipes do
	if not recipe.boosted then
		local list = uses[recipe.machine] or {}
		uses[recipe.machine] = list
		for _, input in recipe.inputs do
			list[input.item] = true
		end
	end
end
uses.generator = {}
for item: string in Content.fuels :: { [string]: number } do
	uses.generator[item] = true
end

-- makes[typeId][item]: what each machine can put out from an item it takes.
local makes: { [string]: { [string]: { string } } } = {}
for _, recipe in Content.recipes do
	if recipe.boosted then
		continue
	end
	local byInput = makes[recipe.machine] or {}
	makes[recipe.machine] = byInput
	for _, input in recipe.inputs do
		local list = byInput[input.item] or {}
		byInput[input.item] = list
		for _, output in recipe.outputs or recipe.weighted or {} :: any do
			if not table.find(list, output.item) then
				table.insert(list, output.item)
			end
		end
	end
end

-- Whether a building of a type takes an item. Sellers take anything, and belts and the like carry anything on.
function Feeds.takes(typeId: string, item: string): boolean
	local list = uses[typeId]
	return list == nil or list[item] == true
end

-- What a machine can put out from an item. Nothing for one it can't use.
function Feeds.makesFrom(typeId: string, item: string): { string }
	return (makes[typeId] or {})[item] or {}
end

-- What a Drill with its north-west corner at a cell digs, from the node under it.
function Feeds.dugAt(preview: Preview.Preview, floor: number, x: number, z: number): { string }
	local catalog = preview.placement.catalog
	local node = catalog.floors[floor].nodes[Grid.cell(x, z)]
	if node == nil then
		return {}
	end
	local items = { catalog.content.items[node.item].id }
	local cycle: { number } = node.cycle or {}
	for _, index in cycle do
		local id = catalog.content.items[index].id
		if not table.find(items, id) then
			table.insert(items, id)
		end
	end
	return items
end

-- What a Drill digs.
function Feeds.digs(preview: Preview.Preview, building: Preview.Building): { string }
	if Kinds.of[building.typeId] ~= "drill" then
		return {}
	end
	return Feeds.dugAt(preview, building.floor, building.x, building.z)
end

-- The machines, Generators and sellers that a line leads to, from items going into the cell at (x, z) heading `dir`.
-- It follows belts, splitters, sorters, bridges and lifts, every way they can send things.
function Feeds.ends(preview: Preview.Preview, floor: number, x: number, z: number, dir: number): { Preview.Building }
	local found: { Preview.Building } = {}
	local seen: { [Preview.Building]: { [number]: boolean } } = {}
	local queue = { { floor = floor, x = x, z = z, dir = dir } }
	while #queue > 0 do
		local at = table.remove(queue) :: any
		if not Grid.inBounds(at.x, at.z) or not Ports.accepts(preview.layout, at.floor, at.x, at.z, at.dir) then
			continue
		end
		local there = preview:at(at.floor, at.x, at.z)
		if there == nil then
			continue
		end
		local from = seen[there] or {}
		seen[there] = from
		if from[at.dir] then
			continue
		end
		from[at.dir] = true
		local kind = Kinds.of[there.typeId]
		if kind == "machine" or kind == "generator" or kind == "seller" then
			if not table.find(found, there) then
				table.insert(found, there)
			end
			continue
		end
		local onto = if kind == "lift" then Layout.liftFloor(there) else at.floor
		for out = 0, 3 do
			if Layout.sends(preview.layout, there, onto, out) then
				local toX, toZ = Ports.beside(there.x, there.z, out)
				table.insert(queue, { floor = onto, x = toX, z = toZ, dir = out })
			end
		end
	end
	return found
end

-- Whether everything at the ends of a line can take an item.
function Feeds.fits(preview: Preview.Preview, floor: number, x: number, z: number, dir: number, item: string): boolean
	for _, building in Feeds.ends(preview, floor, x, z, dir) do
		if not Feeds.takes(building.typeId, item) then
			return false
		end
	end
	return true
end

-- How many times an item on a floor goes to a machine or Generator that can't use it, which jams its line. It follows
-- what each Drill digs, through the machines it reaches, to what they make from it.
function Feeds.clashes(preview: Preview.Preview, floor: number): number
	local count = 0
	local queue: { { building: Preview.Building, item: string } } = {}
	local queued: { [Preview.Building]: { [string]: boolean } } = {}
	local function push(building: Preview.Building, item: string)
		local items = queued[building] or {}
		queued[building] = items
		if not items[item] then
			items[item] = true
			table.insert(queue, { building = building, item = item })
		end
	end
	preview:each(function(building)
		if building.floor == floor then
			for _, item in Feeds.digs(preview, building) do
				push(building, item)
			end
		end
	end)
	while #queue > 0 do
		local flow = table.remove(queue) :: { building: Preview.Building, item: string }
		local building = flow.building
		local def = preview.placement.catalog.byId[building.typeId]
		if def == nil or not Placement.hasFront(def) then
			continue
		end
		for _, cell in Placement.outputs(def, building.x, building.z, building.rot) do
			local toX, toZ = Ports.beside(cell.x, cell.z, building.rot)
			for _, there in Feeds.ends(preview, building.floor, toX, toZ, building.rot) do
				if not Feeds.takes(there.typeId, flow.item) then
					count += 1
				elseif Kinds.of[there.typeId] == "machine" then
					for _, made in (makes[there.typeId] or {})[flow.item] or {} do
						push(there, made)
					end
				end
			end
		end
	end
	return count
end

return Feeds
