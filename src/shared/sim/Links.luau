--!strict
--!native
--!optimize 2
-- Works out what feeds what, and the order things take their turns in. Depends only on where buildings are, never on
-- when they were placed.

local Grid = require("./Grid")
local Model = require("./Model")
local Placement = require("./Placement")

type Building = Model.Building
type Lane = Model.Lane
type Station = Model.Station
type Node = Model.Node
type Plot = Model.Plot
type Channel = Model.Channel

local SIZE = Grid.SIZE
local DX, DZ = Grid.DX, Grid.DZ

local Links = {}

local function buildingAt(plot: Plot, floor: number, x: number, z: number): Building?
	if x < 0 or z < 0 or x >= SIZE or z >= SIZE then
		return nil
	end
	return plot.grid[floor][z * SIZE + x + 1] or nil
end

-- What an item leaving the cell (x, z) in the direction `dir` goes into, and through which entry.
local function receiver(plot: Plot, floor: number, x: number, z: number, dir: number): (Node?, number)
	local toX, toZ = x + DX[dir + 1], z + DZ[dir + 1]
	local building = buildingAt(plot, floor, toX, toZ)
	if building == nil then
		return nil, 0
	end
	local kind = building.def.kind
	local rot = building.rot
	local side = (dir + 2) % 4
	if kind == "belt" then
		if side ~= rot then
			return building.lanes[1], side + 1
		end
	elseif kind == "splitter" or kind == "sorter" then
		if dir == rot then
			return building.lanes[1], side + 1
		end
	elseif kind == "lift" then
		if dir == rot and floor == building.floor then
			return building.lanes[1], side + 1
		end
	elseif kind == "tube_in" then
		return building.lanes[1], side + 1
	elseif kind == "tube_out" then
		return nil, 0
	elseif kind == "bridge" then
		for _, lane in building.lanes do
			if lane.dir == dir then
				return lane, side + 1
			end
		end
	elseif kind ~= "drill" and not (side == rot and Placement.hasFront(building.def)) then
		local row = math.max(building.def.width, building.def.depth)
		return building.station, ((toZ - building.z) * row + toX - building.x) * 4 + side + 1
	end
	return nil, 0
end

-- Whether what is at (x, z) sends items out of that cell in the direction `dir`. `known` has the way each bridge's
-- crossing lane goes, once decided.
local function sends(
	plot: Plot,
	floor: number,
	x: number,
	z: number,
	dir: number,
	known: { [Building]: number }
): boolean
	local building = buildingAt(plot, floor, x, z)
	if building == nil then
		return false
	end
	local kind = building.def.kind
	local rot = building.rot
	if kind == "belt" or kind == "tube_out" then
		return dir == rot
	elseif kind == "splitter" or kind == "sorter" then
		return dir ~= (rot + 2) % 4
	elseif kind == "lift" then
		return dir == rot and floor == building.lanes[1].exitFloor
	elseif kind == "bridge" then
		return dir == rot or dir == known[building]
	end
	return dir == rot and Placement.hasFront(building.def)
end

-- A bridge's crossing lane goes away from whatever feeds it. When nothing does, or both ends are fed, it goes to the
-- right of the main lane.
local function pointBridges(plot: Plot, bridges: { Building })
	local known: { [Building]: number } = {}
	-- Decides a bridge if exactly one end of its crossing lane is fed.
	local function decide(bridge: Building): boolean
		local right = (bridge.rot + 1) % 4
		local left = (bridge.rot + 3) % 4
		local x, z = bridge.x, bridge.z
		local fromLeft = sends(plot, bridge.floor, x + DX[left + 1], z + DZ[left + 1], right, known)
		local fromRight = sends(plot, bridge.floor, x + DX[right + 1], z + DZ[right + 1], left, known)
		if fromLeft == fromRight then
			return false
		end
		known[bridge] = if fromLeft then right else left
		return true
	end

	local changed = true
	while changed do
		changed = false
		for _, bridge in bridges do
			if known[bridge] == nil and decide(bridge) then
				changed = true
			end
		end
	end

	-- Deciding one more only changes what the next cell along is fed, so only the bridges in line with it can follow.
	-- Looking at every bridge again for each took longer than a tick on a plot covered in them.
	for _, bridge in bridges do
		if known[bridge] == nil then
			known[bridge] = (bridge.rot + 1) % 4
			local at: Building? = bridge
			while at do
				local dir = known[at]
				local ahead = buildingAt(plot, at.floor, at.x + DX[dir + 1], at.z + DZ[dir + 1])
				local follows = ahead ~= nil and ahead.def.kind == "bridge" and known[ahead] == nil and decide(ahead)
				at = if follows then ahead else nil
			end
		end
	end

	for _, bridge in bridges do
		if bridge.lanes[2].dir ~= known[bridge] then
			bridge.lanes[2] = Model.reversed(bridge.lanes[2])
		end
	end
end

-- Adds a feeder, keeping the list sorted by entry.
local function link(target: Node, port: number, node: Node)
	local feeders = target.feeders
	local at = #feeders + 1
	while at > 1 and feeders[at - 1].port > port do
		at -= 1
	end
	table.insert(feeders, at, { port = port, node = node })
	target.contested = #feeders > 1
	if target.op ~= Model.SELLER then
		node.waiting += 1
	end
end

-- Connects one of several ways out of a node.
local function connectExit(plot: Plot, node: Node, index: number, x: number, z: number, dir: number)
	local target, port = receiver(plot, node.building.floor, x, z, dir)
	if target then
		node.exits[index] = { target = target, port = port }
		link(target, port, node)
	end
end

local function connectLane(plot: Plot, lane: Lane)
	local kind = lane.building.def.kind
	if kind == "tube_in" then
		-- Its channel moves its items on.
		local channel = plot.channels[lane.building.config]
		table.insert(channel.launchers, lane)
		link(channel :: any, #channel.launchers, lane)
		return
	elseif kind == "tube_out" then
		local channel = plot.channels[lane.building.config]
		table.insert(channel.catchers, lane)
		link(lane, 0, channel :: any)
	end
	if lane.op == Model.SPLITTER then
		for index, turn in { 0, 3, 1 } do
			connectExit(plot, lane, index, lane.x, lane.z, (lane.dir + turn) % 4)
		end
		return
	end
	local target, port = receiver(plot, lane.exitFloor, lane.x, lane.z, lane.dir)
	lane.target = target
	lane.port = port
	lane.ahead = if target and target.op <= Model.SPLITTER then target :: any else nil
	if target then
		link(target, port, lane)
	end
end

local function reset(node: Node)
	node.feeders = {}
	node.contested = false
	node.target = nil
	node.exits = {}
	node.waiting = 0
	node.turn = 0
end

-- Orders nodes so each comes after everything it feeds. A loop is cut at its first node.
local function sequence(nodes: { Node }): { Node }
	local order: { Node } = table.create(#nodes)
	local count = 0
	local function take(node: Node)
		count += 1
		order[count] = node
		node.turn = count
	end
	for _, node in nodes do
		if node.waiting == 0 then
			take(node)
		end
	end
	local done = 0
	local firstLeft = 1
	while done < #nodes do
		if done == count then
			while nodes[firstLeft].turn > 0 do
				firstLeft += 1
			end
			take(nodes[firstLeft])
		end
		done += 1
		for _, feeder in order[done].feeders do
			local node = feeder.node
			node.waiting -= 1
			if node.waiting == 0 and node.turn == 0 then
				take(node)
			end
		end
	end
	return order
end

local function canRoll(building: Building): boolean
	for _, recipe in building.def.recipes do
		if recipe.rolls then
			return true
		end
	end
	return false
end

function Links.rebuild(plot: Plot)
	local list: { Building } = {}
	local bridges: { Building } = {}
	for floor = 1, plot.floors do
		local cells = plot.grid[floor]
		for key = 1, Grid.CELLS do
			local building: Building? = cells[key] or nil
			if building and building.cell == key and building.floor == floor and building.id > 0 then
				table.insert(list, building)
				if building.def.kind == "bridge" then
					table.insert(bridges, building)
				end
			end
		end
	end
	pointBridges(plot, bridges)

	local nodes: { Node } = {}
	local generators: { Station } = {}
	local rollers: { Station } = {}
	for _, channel in plot.channels do
		reset(channel :: any)
		channel.launchers = {}
		channel.catchers = {}
	end
	for floor = 1, plot.floors do
		plot.lanesByFloor[floor] = {}
		reset((plot.byId[-floor].station :: Station) :: any)
	end
	for _, building in list do
		for _, lane in building.lanes do
			reset(lane :: any)
			table.insert(nodes, lane :: any)
			table.insert(plot.lanesByFloor[building.floor], lane)
		end
		local station = building.station
		if station then
			reset(station :: any)
			if station.op == Model.GENERATOR then
				table.insert(generators, station)
			elseif station.op == Model.MACHINE and canRoll(building) then
				table.insert(rollers, station)
			end
			if station.op ~= Model.SELLER then
				table.insert(nodes, station :: any)
			end
		end
	end
	-- In the order of Model.laneKey, so each channel's tubes are too.
	for _, building in list do
		for _, lane in building.lanes do
			connectLane(plot, lane)
		end
		local station = building.station
		if station then
			for index, cell in Placement.outputs(building.def, building.x, building.z, building.rot) do
				connectExit(plot, station, index, cell.x, cell.z, building.rot)
			end
		end
	end

	for _, channel in plot.channels do
		if #channel.launchers > 0 or #channel.catchers > 0 then
			table.insert(nodes, channel :: any)
		end
	end

	plot.list = list
	plot.order = sequence(nodes)
	plot.generators = generators
	plot.rollers = rollers
	plot.dirty = false
end

return Links
