--!strict
--!native
--!optimize 2
-- Hashes a plot's state, and saves and restores it.

local Catalog = require("./Catalog")
local Grid = require("./Grid")
local Hash = require("./Hash")
local Links = require("./Links")
local Model = require("./Model")
local Version = require("./Version")

type Lane = Model.Lane
type Station = Model.Station
type Plot = Model.Plot

local SIDE = Catalog.SIDE

-- Added to a building's cell when its config follows, and when it is paused.
local CONFIGURED = 1024
local PAUSED = 2048

local State = {}

-- Passes every number in a plot's state to `put`, with the bytes it needs. With `forHash`, leaves out what depends on
-- how the plot came to be rather than on what it does next.
local function write(plot: Plot, forHash: boolean, put: (value: number, bytes: number) -> ())
	if plot.dirty then
		Links.rebuild(plot)
	end
	put(plot.tick, 4)
	put(plot.seed, 4)
	put(plot.floors, 1)
	put(plot.speed, 4)
	put(plot.nextId, 4)
	put(plot.rolls, 4)
	local unlocked = 0
	for _ in plot.unlocked do
		unlocked += 1
	end
	put(unlocked, 1)
	for index = 1, #plot.catalog.recipes do
		if plot.unlocked[index] then
			put(index, 1)
		end
	end
	for _, channel in plot.channels do
		put(channel.lastLauncher, 2)
		put(channel.lastCatcher, 2)
	end
	put(#plot.list, 2)
	for _, building in plot.list do
		local def = building.def
		put(def.index, 1)
		put(building.floor * 16 + building.rot * 4 + building.tier - 1, 1)
		local configured = building.config ~= 0
		put(building.cell + (if configured then CONFIGURED else 0) + (if building.paused then PAUSED else 0), 2)
		if configured then
			put(building.config, 2)
		end
		-- Ids are handed out in the order things were placed. Nothing the plot does depends on them.
		if not forHash then
			put(building.id, 4)
		end
		for _, lane in building.lanes do
			put(lane.last + lane.exitLast * 8 + lane.dir * 32, 1)
			put(lane.n, 1)
			for k = 1, lane.n do
				local dat = lane.dat[k]
				put(lane.pos[k] + (if forHash then dat % SIDE else dat) * 65536, 4)
			end
		end
		local station = building.station
		if station and station.op ~= Model.SELLER then
			put(station.exitLast, 1)
			put(station.nextVariant, 1)
			local active = 0
			for _, boost in station.boosts do
				active += if boost.untilTick > plot.tick then 1 else 0
			end
			put(active, 2)
			for _, boost in station.boosts do
				if boost.untilTick > plot.tick then
					put(boost.permille, 4)
					put(boost.untilTick, 4)
				end
			end
			put(station.work, 4)
			put(station.outN, 1)
			for i = 1, station.outN do
				put(station.out[i], 2)
			end
			if station.op == Model.DRILL then
				put(station.step, 1)
			else
				put(station.last, 1)
				put(station.inN, 1)
				for i = 1, station.inN do
					put(station.inputs[i], 2)
				end
				put(if station.recipe then station.recipe.index else 0, 1)
				put(if station.lastRecipe then station.lastRecipe.index else 0, 1)
				if station.recipe and station.recipe.rolls then
					put(station.roll, 2)
				end
				put(station.variant, 1)
				put(station.crafts, 4)
				put(station.burnLeft, 4)
				put(station.burnTotal, 4)
			end
		end
	end
end

function State.hash(plot: Plot): number
	local hash = 0
	local count = 0
	write(plot, true, function(value)
		hash = Hash.mix(hash, value)
		count += 1
	end)
	return Hash.finish(hash, count)
end

function State.save(plot: Plot): buffer
	local data = buffer.create(4096)
	local size = 0
	local function put(value: number, bytes: number)
		if size + bytes > buffer.len(data) then
			local larger = buffer.create(buffer.len(data) * 2)
			buffer.copy(larger, 0, data, 0, size)
			data = larger
		end
		if bytes == 1 then
			buffer.writeu8(data, size, value)
		elseif bytes == 2 then
			buffer.writeu16(data, size, value)
		else
			buffer.writeu32(data, size, value)
		end
		size += bytes
	end
	put(Version % 256, 1)
	write(plot, false, put)

	local trimmed = buffer.create(size)
	buffer.copy(trimmed, 0, data, 0, size)
	return trimmed
end

function State.load(catalog: Catalog.Catalog, data: buffer, isLive: boolean?): Plot
	local at = 0
	local function take(bytes: number): number
		local from = at
		at += bytes
		if bytes == 1 then
			return buffer.readu8(data, from)
		elseif bytes == 2 then
			return buffer.readu16(data, from)
		end
		return buffer.readu32(data, from)
	end

	assert(take(1) == Version % 256, "the snapshot is from another version of the simulation")
	local tick = take(4)
	local plot = Model.newPlot(catalog, take(4), isLive)
	plot.tick = tick
	Model.openFloors(plot, take(1))
	plot.speed = take(4)
	plot.nextId = take(4)
	plot.rolls = take(4)
	for _ = 1, take(1) do
		Model.unlockRecipe(plot, catalog.recipes[take(1)])
	end
	for _, channel in plot.channels do
		channel.lastLauncher = take(2)
		channel.lastCatcher = take(2)
	end

	for _ = 1, take(2) do
		local def = catalog.buildings[take(1)]
		local packed = take(1)
		local cell = take(2)
		local paused = cell >= PAUSED
		cell %= PAUSED
		local config = if cell > CONFIGURED then take(2) else 0
		local x, z = Grid.at(cell % CONFIGURED)
		local id = take(4)
		local building = Model.add(plot, id, def, packed // 16, x, z, packed // 4 % 4, packed % 4 + 1, config)
		building.paused = paused
		for slot, lane in building.lanes do
			local pointers = take(1)
			local dir = pointers // 32
			if lane.dir ~= dir then
				lane = Model.newLane(building, slot, dir)
				building.lanes[slot] = lane
			end
			lane.last = pointers % 8
			lane.exitLast = pointers // 8 % 4
			for _ = 1, take(1) do
				local packedItem = take(4)
				Model.pushItem(plot, lane, packedItem % 65536, packedItem // 65536)
			end
		end
		local station = building.station
		if station and station.op ~= Model.SELLER then
			station.exitLast = take(1)
			station.nextVariant = take(1)
			for _ = 1, take(2) do
				table.insert(station.boosts, { permille = take(4), untilTick = take(4) })
			end
			station.work = take(4)
			for _ = 1, take(1) do
				Model.addOutput(station, take(2), 0)
			end
			if station.op == Model.DRILL then
				station.step = take(1)
			else
				station.last = take(1)
				for _ = 1, take(1) do
					Model.addInput(station, take(2))
				end
				station.recipe = catalog.recipes[take(1)]
				station.lastRecipe = catalog.recipes[take(1)]
				if station.recipe and station.recipe.rolls then
					station.roll = take(2)
				end
				station.variant = take(1)
				station.crafts = take(4)
				station.burnLeft = take(4)
				station.burnTotal = take(4)
			end
		end
	end
	Links.rebuild(plot)
	return plot
end

return State
