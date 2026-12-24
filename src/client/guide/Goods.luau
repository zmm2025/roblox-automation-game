--!strict
-- Follows items along a line one kind at a time, through the machines that work on them: what gets sold, and what is in
-- its way. Trace only goes by how things are joined up; this knows that a Forge turns ore into bars and can't use bars,
-- that a Sorter sends each item its own way, and that a paused machine does nothing. No Roblox APIs, so the tests run it
-- under Lune.
--   local run = Goods.follow(preview, Goods.outOf(preview, drill))
--   run.bars           the way to be sold as something a Forge made
--   run.clash          the machine that is sent something it can't use

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Feeds = require(script.Parent.Parent.build.Feeds)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Trace = require(script.Parent.Trace)

-- An item that comes out of a building, or goes along it.
export type Flow = {
	building: Preview.Building,
	item: string,
	-- The way it went onto a Bridge.
	came: number?,
	-- The type of the machine that made it, or nil as it was dug.
	maker: string?,
	-- What it came from.
	before: Flow?,
}

-- An empty cell that items are sent into.
export type Gap = { floor: number, x: number, z: number, dir: number, maker: string? }

-- A machine sent something it can't use, and where that waits. `wrong` is what doesn't belong on the line: the machine,
-- or, where its own work is led back into it, what does that.
export type Clash = { building: Preview.Building, item: string, at: Preview.Building, wrong: Preview.Building }

export type Run = {
	-- The shortest way to be sold, in all, as something a Forge made, and as it was dug.
	sold: Flow?,
	bars: Flow?,
	raw: Flow?,
	gaps: { Gap },
	clashes: { Clash },
	-- Everything it gets to.
	reached: { [Preview.Building]: boolean },
}

export type Options = {
	-- Whether what is paused stops it. Otherwise it goes on as if nothing were paused.
	live: boolean?,
	-- Where something waits that can't go on, so nothing gets past.
	stuck: { [Preview.Building]: boolean }?,
}

local FORGE = "forge"

local Goods = {}

-- Whether a Sorter lets an item out in a direction. Anything else with several ways out lets everything out of each.
local function lets(preview: Preview.Preview, building: Preview.Building, item: string, dir: number): boolean
	if Kinds.of[building.typeId] ~= "sorter" or building.config == 0 then
		return true
	end
	return (preview.placement.catalog.itemIndex[item] == building.config) == (dir == building.rot)
end

-- What a Drill digs.
function Goods.outOf(preview: Preview.Preview, drill: Preview.Building): { Flow }
	local list: { Flow } = {}
	for _, item in Feeds.digs(preview, drill) do
		table.insert(list, { building = drill, item = item, came = nil, maker = nil, before = nil })
	end
	return list
end

-- What a machine makes from some items.
function Goods.madeBy(building: Preview.Building, items: { string }): { Flow }
	local list: { Flow } = {}
	for _, item in items do
		for _, made in Feeds.makesFrom(building.typeId, item) do
			table.insert(list, { building = building, item = made, came = nil, maker = building.typeId, before = nil })
		end
	end
	return list
end

-- Whether an item was made by a building, or from something that was.
local function cameFrom(flow: Flow, building: Preview.Building): boolean
	local at: Flow? = flow
	while at do
		if at.building == building then
			return true
		end
		at = at.before
	end
	return false
end

-- Follows some items, the nearest first.
function Goods.follow(preview: Preview.Preview, from: { Flow }, options: Options?): Run
	local live = options ~= nil and options.live == true
	local stuck: { [Preview.Building]: boolean } = if options and options.stuck then options.stuck else {}
	local run: Run = { sold = nil, bars = nil, raw = nil, gaps = {}, clashes = {}, reached = {} }
	local seen: { [Preview.Building]: { [string]: boolean } } = {}
	local queue: { Flow } = {}
	local function push(flow: Flow)
		local key = if flow.came then `{flow.item} {flow.came}` else flow.item
		local done = seen[flow.building] or {}
		seen[flow.building] = done
		if not done[key] then
			done[key] = true
			table.insert(queue, flow)
		end
	end
	for _, flow in from do
		push(flow)
	end

	local nextUp = 1
	while nextUp <= #queue do
		local flow = queue[nextUp]
		nextUp += 1
		local building = flow.building
		if stuck[building] or (live and building.paused) then
			continue
		end
		local goes = false
		local refuses: Preview.Building? = nil
		for _, start in Trace.ahead(preview, building, flow.came) do
			if not lets(preview, building, flow.item, start.dir) or not Grid.inBounds(start.x, start.z) then
				continue
			end
			local there = preview:at(start.floor, start.x, start.z)
			if there == nil then
				table.insert(
					run.gaps,
					{ floor = start.floor, x = start.x, z = start.z, dir = start.dir, maker = flow.maker }
				)
				continue
			elseif there == building or not Ports.accepts(preview.layout, start.floor, start.x, start.z, start.dir) then
				continue
			end
			local kind = Kinds.of[there.typeId]
			if (kind == "machine" or kind == "generator") and not Feeds.takes(there.typeId, flow.item) then
				refuses = there
				continue
			end
			goes = true
			run.reached[there] = true
			if kind == "seller" then
				run.sold = run.sold or flow
				if flow.maker == FORGE then
					run.bars = run.bars or flow
				elseif flow.maker == nil then
					run.raw = run.raw or flow
				end
			elseif kind == "machine" then
				for _, made in Feeds.makesFrom(there.typeId, flow.item) do
					push({ building = there, item = made, came = nil, maker = there.typeId, before = flow })
				end
			elseif kind ~= "generator" then
				push({
					building = there,
					item = flow.item,
					came = if kind == "bridge" then start.dir else nil,
					maker = flow.maker,
					before = flow,
				})
			end
		end
		-- With another way to go, it takes that.
		if refuses and not goes then
			local wrong = if cameFrom(flow, refuses) then building else refuses
			table.insert(run.clashes, { building = refuses, item = flow.item, at = building, wrong = wrong })
		end
	end
	return run
end

-- Follows an item from where it goes into something, heading `dir`. `maker` is the type of what made it, if anything did.
function Goods.into(preview: Preview.Preview, there: Preview.Building, item: string, dir: number, maker: string?): Run
	local kind = Kinds.of[there.typeId]
	local flow: Flow = { building = there, item = item, came = nil, maker = maker, before = nil }
	local from: { Flow } = {}
	if (kind == "machine" or kind == "generator") and not Feeds.takes(there.typeId, item) then
		local run = Goods.follow(preview, from)
		table.insert(run.clashes, { building = there, item = item, at = there, wrong = there })
		return run
	elseif kind == "machine" then
		from = Goods.madeBy(there, { item })
	elseif kind ~= "generator" and kind ~= "seller" then
		flow.came = if kind == "bridge" then dir else nil
		from = { flow }
	end
	local run = Goods.follow(preview, from)
	run.reached[there] = true
	if kind == "seller" then
		run.sold = flow
	end
	return run
end

-- What is paused on the way that an item came, the first one last.
function Goods.pausedOn(way: Flow): { Preview.Building }
	local list: { Preview.Building } = {}
	local at: Flow? = way
	while at do
		if at.building.paused then
			table.insert(list, at.building)
		end
		at = at.before
	end
	return list
end

return Goods
