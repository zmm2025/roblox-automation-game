--!strict
--!native
--!optimize 2
-- Draws the items on the belts. Each tick works out where every item near the player is, and each frame moves them
-- between where they were a tick ago and where they are now. Parts are reused from one item to the next.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Budget = require(script.Parent.Budget)
local Colors = require(script.Parent.Colors)
local Eye = require(script.Parent.Eye)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local ItemMover = require(script.Parent.ItemMover)
local Kinds = require(script.Parent.Kinds)
local LanePath = require(script.Parent.LanePath)
local Lanes = require(script.Parent.Lanes)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local Pieces = require(script.Parent.Pieces)
local Ride = require(script.Parent.Ride)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Variants = require(script.Parent.Variants)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

-- What an item looks like, and the records of ones not in use.
type Kind = {
	id: string,
	art: Visuals.Item,
	pieces: { Pieces.Piece },
	-- The colour of each piece.
	colors: { Color3 },
	spare: { Record },
}

-- An item being drawn.
type Record = {
	kind: Kind,
	part1: BasePart,
	offset1: CFrame,
	part2: BasePart?,
	offset2: CFrame,
	-- Where it was a tick ago, and where it is now.
	before: CFrame,
	after: CFrame,
	plot: Plot,
	uid: number,
	-- The tick it was last seen on, and where on which lane.
	seen: number,
	lane: Lane,
	pos: number,
	-- Left over from a jump, and wearing off.
	slide: Vector3?,
	-- Ticks left before it's gone, once it's inside something. 0 if it isn't.
	leaving: number,
	-- Growing or shrinking since when, or 0.
	scalingSince: number,
	-- Moved once in this many frames.
	every: number,
	aura: Variants.Aura?,
	-- Its place in `active`.
	place: number,
}

-- What is known about a lane.
type Lane = {
	ref: Types.LaneRef,
	cell: CFrame,
	band: number?,
	epoch: number,
	-- By the side items came in from.
	paths: { [number]: Lanes.Path },
	outOfMachine: { [number]: boolean },
	intoMachine: boolean,
	splits: boolean,
	-- A Tube Launcher's, whose items vanish into the tube, and its channel.
	tube: boolean,
	channel: number,
	-- A Tube Catcher's, whose items drop out of the tube.
	catches: boolean,
}

type Plot = {
	plotIndex: number,
	layout: Layout.View,
	lanes: { [Types.LaneRef]: Lane },
	byBuilding: { [number]: { Types.LaneRef } },
	records: { [number]: Record },
	-- How many items there are in each band of distance.
	counts: { number },
	ticks: number,
	-- How far it is to the next tick.
	alpha: number,
	-- Where items last went into each building.
	arrivals: { [number]: Vector3 },
}

local Items = {}

-- Called when an item goes into a Tube Launcher on the floor the player is looking at, with the middle of the tube's
-- cell on the floor and its channel config. FactoryView sets it.
Items.whoosh = function(_cell: Vector3, _config: number) end
-- Called when an item drops out of a Tube Catcher on the floor the player is looking at, in the same way.
Items.caught = function(_cell: Vector3, _config: number) end
-- Called when a rare item starts being drawn, with its plot, its uid, what it is, and where.
Items.rare = function(_plotIndex: number, _uid: number, _itemId: string, _variantId: string, _at: CFrame) end

local PLAIN = "none"
local HIDDEN = CFrame.new(0, 10_000, 0)
-- An item that goes further than this in a tick didn't go along a belt.
local JUMP_STUDS = 6
-- How near the start of a lane an item that just came out of a machine is, and how near the end one that goes in is.
local START_UNITS = 130
local END_UNITS = 100
local LEAVING_TICKS = 2
-- How much of a slide is left after each tick.
local SLIDE = 0.5
local CHANGE_SECONDS = 3
-- The most frames apart that anything is moved (see Eye.framesBetween). Items on the floors next to the player's are
-- paced the same way as the rest: they are in plain view across the shaft, and moving them once in 12 frames made
-- them skip along.
local MOST_APART = 6
-- Further away than this, items don't grow and shrink.
local SCALING_BAND = 20
-- How often to work out again how often to move something, in ticks.
local PACE_TICKS = 2
local SPEED = Grid.TICKS_PER_SECOND * Grid.CELL_STUDS / Grid.CELL_UNITS
-- The most new records in a tick, to spread the cost.
local NEW_PER_TICK = 60

-- A small turn and bob for each item, so they don't all look the same. Indexed by the item, then the tick.
local WOBBLES, WOBBLE_TICKS = 16, 8
local wobbles: { CFrame } = {}
for item = 0, WOBBLES - 1 do
	local yaw = math.rad(((item * 7) % WOBBLES / (WOBBLES - 1) - 0.5) * 26)
	for tick = 0, WOBBLE_TICKS - 1 do
		local bob = 0.05 + 0.05 * math.sin(tick / WOBBLE_TICKS * 2 * math.pi)
		wobbles[item * WOBBLE_TICKS + tick + 1] = CFrame.new(0, bob, 0) * CFrame.Angles(0, yaw, 0)
	end
end

local kinds: { [string]: Kind } = {}
local plots: { [number]: Plot } = {}
local active: { Record } = {}
local count = 0
local most = 400
local partsMade = 0
local newThisTick = 0
local scaling: { Record } = {}
-- The active ones, by how many frames apart they're moved.
local paced: { { Record } } = {}
for every = 1, MOST_APART do
	paced[every] = {}
end
-- The ones whose colours keep changing.
local changing: { [Record]: boolean } = {}

local host: Instance? = nil
local mover = ItemMover.bulk()
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local lastMoved = 0
local frameCount = 0
local totals: { number } = table.create(Budget.BANDS, 0)

local function kindOf(itemId: string): Kind
	local kind = kinds[itemId]
	if kind then
		return kind
	end
	local art = Visuals.items[itemId]
	local pieces = Pieces.of(art.model)
	local colors = {}
	for i, piece in pieces do
		local color = piece.part.Color
		if piece.role == "Glow" and art.tint then
			color = Colors.glow(art.tint)
		elseif piece.role == "Glow" and art.glow then
			color = Colors.scale(color, art.glow / Visuals.glowBrightness)
		end
		colors[i] = color
	end
	local made: Kind = { id = itemId, art = art, pieces = pieces, colors = colors, spare = {} }
	kinds[itemId] = made
	return made
end

local function newPart(kind: Kind, index: number): BasePart
	local part = kind.pieces[index].part:Clone()
	part.Name = kind.art.model
	part.Color = kind.colors[index]
	part.CFrame = HIDDEN
	local range = kind.art.light
	if range and kind.pieces[index].role == "Glow" then
		local light = Instance.new("PointLight")
		light.Color = Colors.of(kind.art.color)
		light.Range = range
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = part
	end
	part.Parent = host
	partsMade += 1
	return part
end

local function setColors(record: Record, body: Color3, glow: Color3)
	local pieces = record.kind.pieces
	record.part1.Color = if pieces[1].role == "Glow" then glow else body
	if record.part2 then
		record.part2.Color = if pieces[2].role == "Glow" then glow else body
	end
end

local function resetColors(record: Record)
	local colors = record.kind.colors
	record.part1.Color = colors[1]
	if record.part2 then
		record.part2.Color = colors[2]
	end
end

local function scaled(piece: Pieces.Piece, scale: number): CFrame
	return if scale == 1 then piece.offset else piece.offset.Rotation + piece.offset.Position * scale
end

local function setScale(record: Record, scale: number)
	local pieces = record.kind.pieces
	record.part1.Size = pieces[1].size * scale
	record.offset1 = scaled(pieces[1], scale)
	if record.part2 then
		record.part2.Size = pieces[2].size * scale
		record.offset2 = scaled(pieces[2], scale)
	end
end

local function startScaling(record: Record)
	if record.scalingSince == 0 then
		table.insert(scaling, record)
	end
	record.scalingSince = os.clock()
	record.every = 1
end

local function newRecord(kind: Kind, plot: Plot, lane: Lane, uid: number, at: CFrame): Record
	local second = kind.pieces[2]
	return {
		kind = kind,
		part1 = newPart(kind, 1),
		offset1 = kind.pieces[1].offset,
		part2 = if second then newPart(kind, 2) else nil,
		offset2 = if second then second.offset else CFrame.identity,
		before = at,
		after = at,
		plot = plot,
		uid = uid,
		seen = 0,
		lane = lane,
		pos = 0,
		slide = nil,
		leaving = 0,
		scalingSince = 0,
		every = 1,
		aura = nil,
		place = 0,
	}
end

-- Starts drawing an item, or returns nil when there's no room.
local function take(plot: Plot, lane: Lane, itemId: string, variantId: string, uid: number, at: CFrame): Record?
	if count >= most then
		return nil
	end
	local kind = kindOf(itemId)
	local spare = table.remove(kind.spare)
	if spare == nil and newThisTick >= NEW_PER_TICK then
		return nil
	end
	if spare == nil then
		newThisTick += 1
	end
	local record = spare or newRecord(kind, plot, lane, uid, at)
	count += 1
	record.before = at
	record.after = at
	record.plot = plot
	record.uid = uid
	record.lane = lane
	record.slide = nil
	record.leaving = 0
	record.every = 1
	record.place = count
	active[count] = record
	plot.records[uid] = record

	if variantId ~= PLAIN then
		Items.rare(plot.plotIndex, uid, itemId, variantId, at)
		record.aura = Variants.take(variantId, at)
		local art = Visuals.variants[variantId]
		if art and art.rainbow then
			changing[record] = true
		elseif art and art.body and art.glow then
			setColors(record, Colors.of(art.body), Colors.glow(art.glow))
		end
	elseif kind.art.tint2 then
		changing[record] = true
	end
	return record
end

-- Stops drawing an item.
local function drop(record: Record)
	local last = active[count]
	active[record.place] = last
	last.place = record.place
	active[count] = nil
	count -= 1
	local records = record.plot.records
	if records[record.uid] == record then
		records[record.uid] = nil
	end
	if record.scalingSince > 0 then
		record.scalingSince = 0
		local at = table.find(scaling, record)
		if at then
			table.remove(scaling, at)
		end
		setScale(record, 1)
	end
	if record.aura or changing[record] then
		changing[record] = nil
		resetColors(record)
	end
	if record.aura then
		Variants.give(record.aura)
		record.aura = nil
	end
	record.part1.CFrame = HIDDEN
	if record.part2 then
		record.part2.CFrame = HIDDEN
	end
	-- A spare can wait a long time to be used again, and mustn't keep the plot it was on until then: a plot that is sent
	-- again is a new one, with a whole copy of the factory behind its lanes.
	record.plot = nil :: any
	record.lane = nil :: any
	table.insert(record.kind.spare, record)
end

-- Sorts the active records by how often to move them. Needed after any come or go.
local function sortPaces()
	for _, list in paced do
		table.clear(list)
	end
	for i = 1, count do
		local record = active[i]
		local list = paced[record.every]
		list[#list + 1] = record
	end
end

local function newLane(plot: Plot, ref: Types.LaneRef): Lane
	local lane: Lane = {
		ref = ref,
		cell = WorldConfig.cellToWorld(plot.plotIndex, ref.floor, ref.x, ref.z),
		band = nil,
		epoch = 0,
		paths = {},
		outOfMachine = {},
		intoMachine = Layout.endsInside(plot.layout, ref),
		splits = ref.typeId == "splitter" or ref.typeId == "sorter",
		tube = plot.layout.kinds[ref.typeId] == "tube_in",
		channel = 0,
		catches = plot.layout.kinds[ref.typeId] == "tube_out",
	}
	if lane.tube then
		lane.intoMachine = false
	end
	if lane.tube or lane.catches then
		local building = plot.layout.at(ref.floor, ref.x, ref.z)
		lane.channel = if building then building.config else 0
	end
	plot.lanes[ref] = lane
	local list = plot.byBuilding[ref.buildingId]
	if list then
		table.insert(list, ref)
	else
		plot.byBuilding[ref.buildingId] = { ref }
	end
	return lane
end

local function newPath(plot: Plot, lane: Lane, side: number): Lanes.Path
	-- The part of a Launcher's lane past its cell is inside the tube, where nothing is drawn.
	local length = if lane.tube then Grid.CELL_UNITS else lane.ref.length
	local path = Lanes.path(Layout.route(plot.layout, lane.ref, side), lane.cell, length)
	lane.paths[side] = path
	lane.outOfMachine[side] = lane.catches or Layout.startsInside(plot.layout, lane.ref, side)
	return path
end

local function bandOf(lane: Lane): number?
	local ref = lane.ref
	local floorsAway = math.min(math.abs(ref.floor - Eye.floor), math.abs(ref.exitFloor - Eye.floor))
	local from = lane.cell.Position - Eye.position
	return Budget.band(math.sqrt(from.X * from.X + from.Z * from.Z), floorsAway)
end

-- The furthest band drawn at the last tick.
local drawnTo: number? = nil

-- The furthest band to draw, going by the last tick of every plot.
local function furthestBand(): number
	for band = 1, Budget.BANDS do
		totals[band] = 0
	end
	for _, plot in plots do
		for band, items in plot.counts do
			totals[band] += items
		end
	end
	local furthest = Budget.furthest(totals, most, drawnTo)
	drawnTo = furthest
	return furthest
end

-- An item went into a machine or a seller: slides it in as it shrinks.
local function sendIn(record: Record)
	local plot, ref = record.plot, record.lane.ref
	local into = plot.layout.at(
		ref.exitFloor,
		ref.x + (if ref.dir == 1 then 1 elseif ref.dir == 3 then -1 else 0),
		ref.z + (if ref.dir == 2 then 1 elseif ref.dir == 0 then -1 else 0)
	)
	if into then
		plot.arrivals[into.id] = record.after.Position
	end
	if (record.lane.band or math.huge) > SCALING_BAND then
		drop(record)
		return
	end
	plot.records[record.uid] = nil
	record.leaving = LEAVING_TICKS
	record.before = record.after
	-- Meet the middle of the actual rail ends, even on a bend or a lift.
	-- Extending the last item's wobble steered it into the side of the hopper.
	record.after = WorldConfig.cellToWorld(plot.plotIndex, ref.exitFloor, ref.x, ref.z)
		* CFrame.Angles(0, -ref.dir * math.pi / 2, 0)
		* CFrame.new(0, LanePath.DECK, -Grid.CELL_STUDS / 2)
	startScaling(record)
end

-- With Hide Other Items on, the one plot whose items are drawn; nil draws every plot's.
local onlyPlot: number? = nil

-- Draws only one plot's items, or every plot's again with nil. Items already drawn elsewhere go at the next tick.
function Items.drawOnly(plotIndex: number?)
	onlyPlot = plotIndex
end

-- Takes in where the items on a plot are after a tick.
function Items.tick(plotIndex: number, world: Sim.World)
	local plot = plots[plotIndex]
	if plot == nil then
		return
	end
	plot.ticks += 1
	newThisTick = 0
	local tick = plot.ticks
	local settled = tick > 1
	local furthest = furthestBand()
	local epoch = Eye.epoch
	local lanes, records, counts = plot.lanes, plot.records, plot.counts
	for band = 1, Budget.BANDS do
		counts[band] = 0
	end
	table.clear(plot.arrivals)

	-- The lane and path of the last item. The next one is usually on the same.
	local lastRef: Types.LaneRef? = nil
	local lastSide = -1
	local lane: Lane
	local path: Lanes.Path

	local function visit(ref: Types.LaneRef, pos: number, item: number, variant: number, uid: number, side: number)
		if ref ~= lastRef then
			lane = lanes[ref] or newLane(plot, ref)
			if lane.epoch ~= epoch then
				lane.epoch = epoch
				lane.band = bandOf(lane)
			end
			lastRef = ref
			lastSide = -1
		end
		local band = lane.band
		if band == nil then
			return
		end
		counts[band] += 1
		if band > furthest then
			return
		end

		if lane.tube and pos > Grid.CELL_UNITS then
			-- Gone up the tube.
			local known = records[uid]
			if known then
				if known.lane == lane and band <= SCALING_BAND then
					Items.whoosh(lane.cell.Position, lane.channel)
				end
				drop(known)
			end
			return
		end
		if side ~= lastSide then
			path = lane.paths[side] or newPath(plot, lane, side)
			lastSide = side
		end
		local along = pos * path.rate
		local step = along // 1
		if step >= path.steps then
			step = path.steps - 1
		end
		local at = path.frames[step + 1]:Lerp(path.frames[step + 2], along - step)
			* wobbles[uid % WOBBLES * WOBBLE_TICKS + (tick + uid) % WOBBLE_TICKS + 1]

		local known = records[uid]
		if known == nil then
			local record = take(plot, lane, world:itemId(item), world:variantId(variant), uid, at)
			if record then
				if settled and pos <= START_UNITS and band <= SCALING_BAND and lane.outOfMachine[side] then
					-- Start on the rollers, centred on the receiving lane's entrance.
					record.before = if lane.catches then at else path.frames[1] * CFrame.new(0, 0, 1.06)
					setScale(record, Motion.itemOut(0))
					startScaling(record)
					if lane.catches then
						Items.caught(lane.cell.Position, lane.channel)
					end
				end
				record.seen = tick
				record.pos = pos
			end
			return
		end

		known.before = known.after
		if known.lane ~= lane then
			local jump = known.after.Position - at.Position
			if jump.Magnitude > JUMP_STUDS then
				known.before = at
			elseif known.lane.splits then
				-- It's going out of one side of a splitter, from the middle.
				known.slide = jump * 0.7
			end
			known.lane = lane
		elseif (tick + uid) % PACE_TICKS == 0 and known.scalingSince == 0 then
			known.every = math.min(Eye.framesBetween(at.Position, (pos - known.pos) * SPEED), MOST_APART)
		end
		local slide = known.slide
		if slide then
			at = at + slide
			known.slide = if slide.Magnitude > 0.1 then slide * SLIDE else nil
		end
		known.after = at
		known.seen = tick
		known.pos = pos
	end

	local floors = world:floors(plotIndex)
	if onlyPlot == nil or onlyPlot == plotIndex then
		for floor = math.max(Eye.floor - 1, 1), math.min(Eye.floor + 1, floors) do
			world:forEachItem(plotIndex, floor, visit)
		end
	end

	for i = count, 1, -1 do
		local record = active[i]
		if record.plot == plot and record.seen ~= tick then
			if record.leaving > 0 then
				record.leaving -= 1
				record.before = record.after
				if record.leaving == 0 then
					drop(record)
				else
					-- The second tick crosses the three rollers while the item shrinks.
					record.after = record.before * CFrame.new(0, 0, -1.21)
				end
			elseif record.lane.intoMachine and record.pos > record.lane.ref.length - END_UNITS then
				sendIn(record)
			else
				drop(record)
			end
		end
	end
	sortPaces()
end

local function scaleItems(now: number)
	for i = #scaling, 1, -1 do
		local record = scaling[i]
		if (frameCount + i) % 2 == 0 then
			-- Resizing is slow, so each one is only done every other frame.
			continue
		end
		local since = now - record.scalingSince
		if record.leaving > 0 then
			setScale(record, Motion.itemIn(since / Motion.ITEM_IN_SECONDS))
		else
			local t = since / Motion.ITEM_OUT_SECONDS
			setScale(record, Motion.itemOut(t))
			if t >= 1 then
				record.scalingSince = 0
				scaling[i] = scaling[#scaling]
				scaling[#scaling] = nil
			end
		end
	end
end

local function colorItems(now: number)
	for record in changing do
		local aura = record.aura
		if aura then
			local color = Variants.rainbow(aura, now)
			setColors(record, color, Colors.scale(color, Visuals.glowBrightness))
		else
			local art = record.kind.art
			local t = 0.5 + 0.5 * math.sin(now / CHANGE_SECONDS * 2 * math.pi)
			local color = Colors.glow(art.tint :: string):Lerp(Colors.glow(art.tint2 :: string), t)
			setColors(record, color, color)
		end
	end
end

-- Moves everything. `alphaOf` says how far each plot is to its next tick.
function Items.frame(now: number, alphaOf: (plotIndex: number) -> number)
	for plotIndex, plot in plots do
		plot.alpha = alphaOf(plotIndex)
	end
	if #scaling > 0 then
		scaleItems(now)
	end
	colorItems(now)
	frameCount += 1

	local n = 0
	for every, list in paced do
		for i = frameCount % every + 1, #list, every do
			local record = list[i]
			local at = record.before:Lerp(record.after, record.plot.alpha)
			n += 1
			parts[n] = record.part1
			frames[n] = at * record.offset1
			local part2 = record.part2
			if part2 then
				n += 1
				parts[n] = part2
				frames[n] = at * record.offset2
			end
			local aura = record.aura
			if aura then
				for k, part in aura.parts do
					n += 1
					parts[n] = part
					frames[n] = at * aura.offsets[k]
				end
			end
		end
	end
	for i = n + 1, lastMoved do
		parts[i] = nil :: any
		frames[i] = nil :: any
	end
	lastMoved = n
	if n > 0 then
		mover.move(parts, frames)
	end
end

-- Where a drawn item is right now, or nil when it isn't drawn.
function Items.where(plotIndex: number, uid: number): Vector3?
	local plot = plots[plotIndex]
	local record = plot and plot.records[uid]
	if plot == nil or record == nil then
		return nil
	end
	return record.before.Position:Lerp(record.after.Position, plot.alpha)
end

-- The drawn item nearest a ray, within `reach` studs of it, on any plot: its item id, its variant id and where it is.
-- For saying what something on a belt is.
-- Where an item is drawn is found here from the two places alone, without the turn between them: a Vector3 costs
-- nothing to make and a CFrame does, and these look at every item on every frame the pointer is over the world.
function Items.nearestTo(ray: Ray, reach: number): (string?, string?, Vector3?)
	local direction = ray.Direction.Unit
	local bestId, bestVariant, bestAt, bestAlong = nil, nil, nil, math.huge
	for _, plot in plots do
		for _, record in plot.records do
			if record.leaving == 0 then
				local at = record.before.Position:Lerp(record.after.Position, plot.alpha)
				local from = at - ray.Origin
				local along = from:Dot(direction)
				if along > 0 and along < bestAlong and (from - direction * along).Magnitude <= reach then
					bestId = record.kind.id
					bestVariant = if record.aura then record.aura.variant else PLAIN
					bestAt, bestAlong = at, along
				end
			end
		end
	end
	return bestId, bestVariant, bestAt
end

-- The drawn item on a plot nearest a point, across the floor, within `reach` studs of it: its uid, item id, variant id
-- and where it is. For picking an item on a belt by pointing anywhere near it.
function Items.nearestAt(plotIndex: number, at: Vector3, reach: number): (number?, string?, string?, Vector3?)
	local plot = plots[plotIndex]
	if plot == nil then
		return nil, nil, nil, nil
	end
	local bestUid, bestId, bestVariant, bestAt, bestDistance = nil, nil, nil, nil, reach
	for uid, record in plot.records do
		if record.leaving == 0 then
			local where = record.before.Position:Lerp(record.after.Position, plot.alpha)
			local flat = Vector3.new(where.X - at.X, 0, where.Z - at.Z).Magnitude
			if flat <= bestDistance and math.abs(where.Y - at.Y) < 3 then
				bestUid, bestId, bestAt, bestDistance = uid, record.kind.id, where, flat
				bestVariant = if record.aura then record.aura.variant else PLAIN
			end
		end
	end
	return bestUid, bestId, bestVariant, bestAt
end

-- What a drawn item is and where it is now: its item id, variant id and place, or nil once it isn't drawn.
function Items.info(plotIndex: number, uid: number): (string?, string?, Vector3?)
	local plot = plots[plotIndex]
	local record = plot and plot.records[uid]
	if plot == nil or record == nil or record.leaving > 0 then
		return nil, nil, nil
	end
	local variant = if record.aura then record.aura.variant else PLAIN
	return record.kind.id, variant, record.before.Position:Lerp(record.after.Position, plot.alpha)
end

-- A drawn rare item of a variant on a plot: the nearest to `near`, or any. Its uid and where it is.
function Items.findRare(plotIndex: number, variantId: string, near: Vector3?): (number?, Vector3?)
	local plot = plots[plotIndex]
	if plot == nil then
		return nil, nil
	end
	local bestUid, bestAt, bestDistance = nil, nil, math.huge
	for uid, record in plot.records do
		local aura = record.aura
		if aura and aura.variant == variantId then
			local at = record.before.Position:Lerp(record.after.Position, plot.alpha)
			local distance = if near then (at - near).Magnitude else 0
			if distance < bestDistance then
				bestUid, bestAt, bestDistance = uid, at, distance
			end
		end
	end
	return bestUid, bestAt
end

local function speedOf(building: Layout.Building): number
	local def = Kinds.def[building.typeId]
	local tier = def and def.tiers[building.tier]
	return (if tier then tier.speed or 0 else 0) * SPEED
end

-- Where a drawn item goes from here in the next `seconds`, in its plot's own space. Nil when it isn't drawn.
function Items.ahead(plotIndex: number, uid: number, seconds: number): Ride.Ride?
	local plot = plots[plotIndex]
	local record = plot and plot.records[uid]
	if plot == nil or record == nil then
		return nil
	end
	local ref = record.lane.ref
	local x, y, z = WorldConfig.worldToPlotXYZ(plotIndex, record.after.Position)
	local at = { x = x, y = y + (ref.floor - 1) * WorldConfig.FLOOR_HEIGHT, z = z }
	return Ride.ahead(plot.layout, ref, at, seconds, speedOf)
end

-- A copy of an item, bigger, that rises from `from` to `at` and turns slowly in the air there, glowing in a colour, for
-- `seconds`: so that a rare find that has just sold stays in sight for its reveal. Not part of the belts: nothing else
-- sees it.
function Items.ghost(itemId: string, from: Vector3, at: Vector3, glow: Color3, seconds: number)
	if Visuals.items[itemId] == nil or host == nil then
		return
	end
	local kind = kindOf(itemId)
	local scale = 1.6
	local made: { { part: BasePart, offset: CFrame } } = {}
	for index, piece in kind.pieces do
		local part = piece.part:Clone()
		part.Name = "Ghost"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Color = kind.colors[index]
		part.Size = piece.size * scale
		part.Parent = host
		table.insert(made, { part = part, offset = scaled(piece, scale) })
	end
	if #made == 0 then
		return
	end
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 10
	light.Brightness = 3
	light.Shadows = false
	light.Parent = made[1].part
	local started = os.clock()
	local turning: RBXScriptConnection
	turning = RunService.Heartbeat:Connect(FrameProbe.wrap("factory.Items", function()
		local age = os.clock() - started
		if age >= seconds then
			turning:Disconnect()
			for _, one in made do
				one.part:Destroy()
			end
			return
		end
		-- In and out with a little pop, bobbing gently as it turns.
		local grow = math.min(age / 0.2, 1) * math.min((seconds - age) / 0.25, 1)
		local now = from:Lerp(at, Motion.rise(age / Motion.RISE_SECONDS))
		local frame = CFrame.new(now + Vector3.yAxis * math.sin(age * 3) * 0.3) * CFrame.Angles(0, age * 2.4, 0)
		for _, one in made do
			local offset = one.offset
			one.part.CFrame = frame * (offset.Rotation + offset.Position * grow)
		end
	end))
end

-- Plots ---------------------------------------------------------------------------------------------------------------

local function dropAll(plot: Plot)
	for i = count, 1, -1 do
		if active[i].plot == plot then
			drop(active[i])
		end
	end
	sortPaces()
end

-- Starts drawing a plot's items, or starts again when they have all changed.
function Items.add(plotIndex: number, layout: Layout.View)
	local before = plots[plotIndex]
	if before then
		dropAll(before)
	end
	plots[plotIndex] = {
		plotIndex = plotIndex,
		layout = layout,
		lanes = {},
		byBuilding = {},
		records = {},
		counts = table.create(Budget.BANDS, 0),
		ticks = 0,
		alpha = 0,
		arrivals = {},
	}
end

function Items.remove(plotIndex: number)
	local plot = plots[plotIndex]
	if plot then
		dropAll(plot)
		plots[plotIndex] = nil
	end
end

-- Forgets the way across a building's lanes, after something beside it changed.
function Items.disturb(plotIndex: number, buildingId: number)
	local plot = plots[plotIndex]
	local refs = plot and plot.byBuilding[buildingId]
	if refs then
		for _, ref in refs do
			plot.lanes[ref] = nil
		end
		plot.byBuilding[buildingId] = nil
	end
end

-- Where an item just went into a building, if one was seen to.
function Items.arrival(plotIndex: number, buildingId: number): Vector3?
	local plot = plots[plotIndex]
	return if plot then plot.arrivals[buildingId] else nil
end

-- Settings ------------------------------------------------------------------------------------------------------------

-- The most items to draw.
function Items.setMost(items: number)
	most = items
end

-- Items drawn, parts made so far, and parts moved each frame.
function Items.stats(): (number, number, number)
	return count, partsMade, lastMoved
end

function Items.start(parent: Instance)
	host = parent
end

function Items.stop()
	for _, plot in plots do
		dropAll(plot)
	end
	for _, kind in kinds do
		for _, record in kind.spare do
			record.part1:Destroy()
			if record.part2 then
				record.part2:Destroy()
			end
		end
	end
	table.clear(kinds)
	table.clear(plots)
	table.clear(parts)
	table.clear(frames)
	table.clear(scaling)
	table.clear(changing)
	lastMoved = 0
	partsMade = 0
	host = nil
end

return Items
