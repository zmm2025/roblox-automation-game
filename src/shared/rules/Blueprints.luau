--!strict
-- The floors a player had before a Recore, and how to build them again.

local Catalog = require("../sim/Catalog")
local Grid = require("../sim/Grid")
local Lookup = require("./Lookup")
local Placement = require("../sim/Placement")
local Prices = require("./Prices")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")

-- Each floor's buildings, by its number. A lift is on the floor it takes items from. Plain data, to be saved as it is.
export type Saved = { { Types.LayoutBuilding } }

export type Rebuild = {
	-- What to do, in order. It all fits.
	commands: { Types.Command },
	-- How many buildings that puts down or upgrades. Clearing one out of the way, or setting a filter or a channel, isn't
	-- one more.
	built: number,
	-- What that costs, less what it pays back for what was in the way.
	price: number,
	-- What the rest of the floor would cost after that, and the first thing of it.
	left: number,
	next: number?,
}

-- A building to have, and how far it can be taken. Tier 0 is not there yet.
type Job = {
	entry: Types.LayoutBuilding,
	-- The one there already.
	id: number?,
	tier: number,
	wanted: number,
	affordable: number,
}

-- What is put on a copy of the grid where a building will go.
local RESERVED = { id = 0 }

local Blueprints = {}

-- Saves what is on a plot, as world:layout returns it. A floor with nothing on it keeps what was saved for it before.
function Blueprints.capture(layout: { Types.LayoutBuilding }, before: Saved?): Saved
	local saved: Saved = {}
	local function floorOf(number: number): { Types.LayoutBuilding }
		for floor = #saved + 1, number do
			saved[floor] = {}
		end
		return saved[number]
	end
	for _, entry in layout do
		table.insert(floorOf(entry.floor), table.clone(entry))
	end
	for floor, list in before or {} :: Saved do
		if #list > 0 and #floorOf(floor) == 0 then
			for _, entry in list do
				table.insert(saved[floor], table.clone(entry))
			end
		end
	end
	return saved
end

-- Calls `visit` with the floor and key of each cell that a building covers.
local function eachCell(entry: Types.LayoutBuilding, visit: (floor: number, key: number) -> ())
	local def = Lookup.buildings[entry.typeId]
	local width, depth = Grid.size(def.width, def.depth, entry.rot)
	for x = entry.x, entry.x + width - 1 do
		for z = entry.z, entry.z + depth - 1 do
			local key = Grid.cell(x, z)
			visit(entry.floor, key)
			if def.kind == "lift" then
				visit(Placement.liftFloor(entry.floor, entry.config), key)
			end
		end
	end
end

-- Whether what is on the grid is already the building wanted, whatever its tier and settings.
local function matches(there: any, entry: Types.LayoutBuilding): boolean
	if there.typeId ~= entry.typeId or there.floor ~= entry.floor or there.rot ~= entry.rot then
		return false
	end
	local isLift = Lookup.buildings[entry.typeId].kind == "lift"
	return there.x == entry.x and there.z == entry.z and (not isLift or there.config % 2 == (entry.config or 0) % 2)
end

-- The config a building will have once it is placed.
local function configOf(view: Placement.View, entry: Types.LayoutBuilding): number
	if entry.filter == Catalog.ANY_VARIANT_FILTER then
		return Catalog.ANY_VARIANT
	elseif entry.filter then
		return view.catalog.itemIndex[entry.filter] or 0
	end
	return entry.config or 0
end

-- A lift to a floor that is still locked is a belt until it opens, so that nothing backs up behind it.
local function unlocked(entry: Types.LayoutBuilding, floors: number): Types.LayoutBuilding
	local isLift = Lookup.buildings[entry.typeId].kind == "lift"
	if not isLift or Placement.liftFloor(entry.floor, entry.config) <= floors then
		return entry
	end
	return { typeId = "belt", floor = entry.floor, x = entry.x, z = entry.z, rot = entry.rot }
end

-- Works out how to build a floor again. `view` is world:placement's, `owned` counts what is on the plot now, and
-- `levels` are the plot's upgrades. What is in the way is removed, and what doesn't fit is left out. With `cash`, it
-- stops at the first thing that can't be paid for: everything goes down at Mk 1 first, then Mk 2, and so on, so doing it
-- again later carries on.
function Blueprints.rebuild(
	view: Placement.View,
	saved: Saved,
	floor: number,
	owned: Prices.Owned,
	levels: Upgrades.Levels,
	cash: number?
): Rebuild
	local commands: { Types.Command } = {}
	local result: Rebuild = { commands = commands, built = 0, price = 0, left = 0 }
	local list = saved[floor]
	if list == nil or floor > view.floors then
		return result
	end

	local counts: Prices.Owned = {}
	for typeId, floors in owned do
		counts[typeId] = table.clone(floors)
	end
	local grid = table.clone(view.grid)
	for number, cells in grid do
		grid[number] = table.clone(cells)
	end
	local copy: Placement.View = { catalog = view.catalog, floors = view.floors, grid = grid }

	-- Keep what is there already.
	local jobs: { Job } = {}
	local missing: { Types.LayoutBuilding } = {}
	local kept: { [number]: boolean } = {}
	local places: { [Types.LayoutBuilding]: number } = {}
	for index, original in list do
		local entry = unlocked(original, view.floors)
		places[entry] = index
		local there = Placement.at(copy, floor, entry.x, entry.z)
		local isLane = Upgrades.isLane(entry.typeId)
		if there and there.id > 0 and matches(there, entry) then
			kept[there.id] = true
			local wanted = if isLane then there.tier else math.max(there.tier, entry.tier or 1)
			table.insert(
				jobs,
				{ entry = entry, id = there.id, tier = there.tier, wanted = wanted, affordable = there.tier }
			)
			if configOf(copy, entry) ~= there.config then
				table.insert(
					commands,
					{ kind = "Configure", id = there.id, config = entry.config, filter = entry.filter }
				)
			end
		else
			table.insert(missing, entry)
		end
	end

	-- Clear the way for the rest.
	for _, entry in missing do
		local def = Lookup.buildings[entry.typeId]
		local otherFloor = if def.kind == "lift" then Placement.liftFloor(floor, entry.config) else floor
		if grid[otherFloor] == nil then
			continue
		end
		local inTheWay: { any } = {}
		eachCell(entry, function(number, key)
			local there = grid[number][key]
			if there and there.id > 0 and not kept[there.id] and not table.find(inTheWay, there) then
				table.insert(inTheWay, there)
			end
		end)
		for _, there in inTheWay do
			local count = Prices.owned(counts, there.typeId, there.floor)
			result.price -= Prices.refund(there.typeId, there.floor, count, there.tier)
			Prices.adjust(counts, there, -1)
			eachCell(there, function(number, key)
				grid[number][key] = false
			end)
			table.insert(commands, { kind = "Remove", id = there.id })
		end
		if Placement.canPlace(copy, entry.typeId, floor, entry.x, entry.z, entry.rot, entry.config) then
			eachCell(entry, function(number, key)
				grid[number][key] = RESERVED
			end)
			local wanted = if Upgrades.isLane(entry.typeId) then 1 else entry.tier or 1
			table.insert(jobs, { entry = entry, id = nil, tier = 0, wanted = wanted, affordable = 0 })
		end
	end

	-- Spend the cash, a tier at a time. What is free comes first, and the rest goes in the order it was first placed.
	local order: { [Job]: number } = {}
	for _, job in jobs do
		local place = places[job.entry]
		order[job] = if Prices.place(job.entry.typeId, floor, 0) == 0 then place - #list else place
	end
	table.sort(jobs, function(a, b)
		return order[a] < order[b]
	end)
	local budget = if cash then cash - result.price else math.huge
	for tier = 1, 4 do
		for _, job in jobs do
			if job.tier >= tier or job.wanted < tier then
				continue
			end
			local typeId = job.entry.typeId
			local price: number
			if tier == 1 then
				price = Prices.place(typeId, floor, Prices.owned(counts, typeId, floor))
			else
				price = Prices.upgrade(typeId, floor, tier)
			end
			if result.next == nil and price <= budget then
				job.affordable = tier
				budget -= price
				result.price += price
				if tier == 1 then
					Prices.adjust(counts, { typeId = typeId, floor = floor }, 1)
				end
			else
				result.left += price
				result.next = result.next or price
			end
		end
	end

	for _, job in jobs do
		local entry = job.entry
		if job.affordable <= job.tier then
			continue
		end
		result.built += 1
		if job.id then
			table.insert(commands, { kind = "SetTier", id = job.id, tier = job.affordable })
		else
			table.insert(commands, {
				kind = "Place",
				typeId = entry.typeId,
				floor = floor,
				x = entry.x,
				z = entry.z,
				rot = entry.rot,
				tier = if Upgrades.isLane(entry.typeId)
					then Upgrades.placeTier(levels, entry.typeId)
					else job.affordable,
				config = entry.config,
				filter = entry.filter,
			})
		end
	end
	return result
end

return Blueprints
