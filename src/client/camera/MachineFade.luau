--!strict
-- Fades machines out of the camera's way (see Lens for when). One that the camera is inside goes altogether, so its
-- inside is never seen, and one that fills the view in front of the player leaves only a faint trace. One further off
-- that hides the player fades to a ghost: its base stays solid and the arrow out of its front shows, so it never looks
-- missing. They go too on one that fades further. One that a tool is pointed at stays easier to see. Only its
-- look changes, and only here: it goes on working, and its badge stays up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingModel = require(script.Parent.Parent.factory.BuildingModel)
local Ghosts = require(script.Parent.Parent.build.Ghosts)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Machines = require(script.Parent.Parent.factory.Machines)
local PlotView = require(script.Parent.Parent.factory.PlotView)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Lens = require(script.Parent.Lens)
local Sight = require(script.Parent.Sight)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local MachineFade = {}

local FADE_SECONDS = 0.15
-- How far a ghost and a trace fade. Machines are in strong colours, so less than this tints all that is behind them.
local GHOST = 0.8
local TRACE = 0.94
-- As far as one goes that a tool is pointed at, and one in front of what a shot is of.
local MARKED = 0.6
-- Parts no taller than this, at the bottom of a machine, are its base and stay on a ghost.
local BASE_STUDS = 1.4
-- A part no bigger than this can't hide the player, and nothing that's built is taller than the other.
local LOW_STUDS = 2.2
local TALL_STUDS = 16
-- How near to the line from the camera to the player counts as beside it, and as right across it, and how much further
-- off still counts for one that is fading.
local BESIDE = 1.2
local ACROSS = 0.2
local KEEP = 0.6
-- Machines within this many studs of the camera can take up a large part of the view, in steps of a cell.
local CLOSE_STUDS = 12
-- From one point along the line to the next, looking for machines.
local STRIDE = 2
-- What lies flat on the floor never fades.
local FLAT: { [string]: boolean } = { belt = true, bridge = true, splitter = true }

-- The player's view: the camera, how far it is to the player, and how far it reaches to each side and up, one stud in
-- front of it.
export type View = { eye: CFrame, depth: number, wide: number, high: number }

type Entry = {
	plotIndex: number,
	id: number,
	-- Where it is, for the copy that stands in for it while an upgrade is on its way.
	key: number,
	drawn: BuildingModel.BuildingModel,
	fade: Lens.Fade,
	-- How it stands to the player's view, and when it was last in the way there, by `clock`.
	way: Lens.Way,
	neededAt: number,
	-- How it stands to the line from the camera to what a shot is of.
	between: Lens.Between,
	-- How see-through it is drawn now, from 0 to 1, and its base and arrow, which a ghost keeps.
	shown: number,
	base: number,
}

local NOT_IN_WAY: Lens.Way = table.freeze({ hides = 0, fills = 0 })

local entries: { [number]: Entry } = {}
-- The hull of each model's hit shape.
local hulls: { [any]: Lens.Box } = {}
local topDown = false
-- Seconds of frames so far.
local clock = 0

local function keyOf(plotIndex: number, id: number): number
	return plotIndex * 1e8 + id
end

-- One box round a shape's boxes, worked out once.
local function hullOf(shape: any): Lens.Box?
	local hull: Lens.Box? = hulls[shape.boxes] or Lens.hull(shape.boxes)
	if hull then
		hulls[shape.boxes] = hull
	end
	return hull
end

local function distanceTo(drawn: BuildingModel.BuildingModel, eye: Vector3): number
	local nearest = math.huge
	for _, shape in drawn.shapes do
		local hull = hullOf(shape)
		if hull then
			local at = (drawn.origin * shape.at):PointToObjectSpace(eye)
			nearest = math.min(nearest, Lens.distance(hull, at.X, at.Y, at.Z))
		end
	end
	return nearest
end

local function isBase(drawn: BuildingModel.BuildingModel, index: number): boolean
	local size = drawn.sizes[index]
	return size.Y <= BASE_STUDS and drawn.offsets[index].Y < BASE_STUDS
end

local function paint(entry: Entry)
	local shown, base = entry.shown, entry.base
	Machines.setFaded(entry.drawn.model, if entry.fade == "none" and base == 0 then nil else base)
	for index, part in entry.drawn.parts do
		part.LocalTransparencyModifier = if isBase(entry.drawn, index) then base else shown
	end
end

local function buildingOf(plotIndex: number, id: number): PlotView.Building?
	local building = FactoryView.building(plotIndex, id)
	return if building and not FLAT[building.kind] then building else nil
end

local function add(plotIndex: number, id: number, building: PlotView.Building): Entry?
	local drawn = building.drawn
	local first: BasePart? = drawn.parts[1]
	-- Something else hides it.
	if first == nil or first.LocalTransparencyModifier > 0 then
		return nil
	end
	local entry: Entry = {
		plotIndex = plotIndex,
		id = id,
		key = building.key,
		drawn = drawn,
		fade = "none",
		way = NOT_IN_WAY,
		neededAt = -math.huge,
		between = "no",
		shown = 0,
		base = 0,
	}
	entries[keyOf(plotIndex, id)] = entry
	return entry
end

-- Calls back with each machine on the cells around a point.
local function around(plotIndex: number, floor: number, x: number, z: number, found: (id: number) -> ())
	local world = SimClient.world()
	for cellX = x - 1, x + 1 do
		for cellZ = z - 1, z + 1 do
			local building = world:buildingAt(plotIndex, floor, cellX, cellZ)
			if building and building.id >= 0 then
				found(building.id)
			end
		end
	end
end

local function blocks(drawn: BuildingModel.BuildingModel, from: Vector3, to: Vector3, margin: number): boolean
	for _, part in drawn.parts do
		local size = part.Size
		if math.max(size.X, size.Y, size.Z) > LOW_STUDS and Sight.meets(part.CFrame, size, from, to, margin) then
			return true
		end
	end
	return false
end

-- Nothing is in the way any more, until `look` or `between` says so.
function MachineFade.clear()
	for _, entry in entries do
		entry.way, entry.between = NOT_IN_WAY, "no"
	end
end

local function pointOf(at: Vector3): Lens.Point
	return { at.X, at.Y, at.Z }
end

-- How a machine stands to the player's view. `body` is points all over the player.
local function wayOf(drawn: BuildingModel.BuildingModel, view: View, body: { Vector3 }): Lens.Way
	local hidden: { [number]: boolean } = {}
	local count, fills = 0, 0
	for _, shape in drawn.shapes do
		local hull = hullOf(shape)
		if hull == nil then
			continue
		end
		local frame = drawn.origin * shape.at
		local from = pointOf(frame:PointToObjectSpace(view.eye.Position))
		for index, point in body do
			local to = pointOf(frame:PointToObjectSpace(point))
			if hidden[index] or not Lens.crosses(hull, from, to) then
				continue
			end
			for _, box in shape.boxes do
				if Lens.crosses(box :: any, from, to) then
					hidden[index] = true
					count += 1
					break
				end
			end
		end
		if Lens.distance(hull, from[1], from[2], from[3]) <= CLOSE_STUDS then
			local corners: { Lens.Point } = table.create(8)
			for corner = 0, 7 do
				local at = view.eye:PointToObjectSpace(
					frame
						* Vector3.new(
							if corner % 2 == 0 then hull.min[1] else hull.max[1],
							if corner // 2 % 2 == 0 then hull.min[2] else hull.max[2],
							if corner // 4 == 0 then hull.min[3] else hull.max[3]
						)
				)
				corners[corner + 1] = { at.X, at.Y, -at.Z }
			end
			fills = math.max(fills, Lens.fills(corners, view.depth, view.wide, view.high))
		end
	end
	return { hides = count / #body, fills = fills }
end

-- Finds the machines of a floor that are in the way of the player's view: that hide some of the player, whose body has
-- these points, or that are close to the camera.
function MachineFade.look(plotIndex: number, floor: number, view: View, body: { Vector3 })
	local eye = view.eye.Position
	local ground = WorldConfig.floorY(floor)
	local seen: { [number]: boolean } = {}
	local function found(id: number)
		if seen[id] then
			return
		end
		seen[id] = true
		local building = buildingOf(plotIndex, id)
		if building == nil then
			return
		end
		local entry: Entry? = entries[keyOf(plotIndex, id)]
		local way = wayOf(building.drawn, view, body)
		if entry == nil and (way.hides >= Lens.HIDES_ENTER or way.fills >= Lens.FILLS_ENTER) then
			entry = add(plotIndex, id, building)
		end
		if entry then
			entry.way = way
		end
	end
	local away = body[1] - eye
	for along = 0, away.Magnitude, STRIDE do
		local point = eye + away.Unit * along
		local onFloor, x, z = WorldConfig.worldToCell(plotIndex, point)
		if onFloor == floor and x and z and point.Y - ground <= TALL_STUDS then
			around(plotIndex, floor, x, z, found)
		end
	end
	if math.abs(eye.Y - ground) > TALL_STUDS + CLOSE_STUDS then
		return
	end
	local world = SimClient.world()
	for across = -CLOSE_STUDS, CLOSE_STUDS, WorldConfig.CELL do
		for along = -CLOSE_STUDS, CLOSE_STUDS, WorldConfig.CELL do
			-- The camera can be off the plot, beside a machine at its edge.
			local onFloor, x, z =
				WorldConfig.worldToCell(plotIndex, Vector3.new(eye.X + across, ground + 1, eye.Z + along))
			local building = if onFloor == floor and x and z then world:buildingAt(plotIndex, floor, x, z) else nil
			if building and building.id >= 0 then
				found(building.id)
			end
		end
	end
end

-- Finds the machines of a floor on the line from the camera to what a shot is of.
function MachineFade.between(plotIndex: number, floor: number, from: Vector3, to: Vector3)
	local away = to - from
	local ground = WorldConfig.floorY(floor)
	local seen: { [number]: boolean } = {}
	for along = 0, away.Magnitude, STRIDE do
		local point = from + away.Unit * along
		local onFloor, x, z = WorldConfig.worldToCell(plotIndex, point)
		if onFloor ~= floor or x == nil or z == nil or point.Y - ground > TALL_STUDS then
			continue
		end
		around(plotIndex, floor, x, z, function(id)
			if seen[id] then
				return
			end
			seen[id] = true
			local building = buildingOf(plotIndex, id)
			if building == nil then
				return
			end
			local drawn = building.drawn
			local entry: Entry? = entries[keyOf(plotIndex, id)]
			local keep = if entry then KEEP else 0
			if blocks(drawn, from, to, BESIDE + keep) then
				entry = entry or add(plotIndex, id, building)
				if entry and entry.between ~= "across" then
					entry.between = if blocks(drawn, from, to, ACROSS + keep) then "across" else "beside"
				end
			end
		end)
	end
end

local function setFade(entry: Entry, fade: Lens.Fade)
	if entry.fade == fade then
		return
	end
	entry.fade = fade
	-- What is as good as gone isn't pointed at either.
	FactoryView.setGone(entry.drawn.model, fade == "gone" or fade == "trace")
end

-- What a machine does now.
local function nextFade(entry: Entry, building: PlotView.Building?, distance: number, now: number): Lens.Fade
	local was: Lens.Fade = entry.fade
	if entry.between ~= "no" and not topDown then
		return Lens.step(was, distance, entry.between)
	end
	local placedAt = if building then building.placedAt else nil
	local isLanding = placedAt ~= nil and now - placedAt < Lens.LANDING
	local fade: Lens.Fade = Lens.view(was, distance, if topDown then NOT_IN_WAY else entry.way, isLanding)
	if fade ~= was and was ~= "gone" and not topDown and Lens.isMore(was, fade) then
		if clock - entry.neededAt < Lens.HOLD then
			return was
		end
	end
	entry.neededAt = clock
	return fade
end

-- Every frame: finds what the camera is inside, and moves each fade on.
function MachineFade.frame(dt: number)
	clock += dt
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local eye = camera.CFrame.Position
	local plotIndex, floor, x, z = WorldConfig.locate(eye)
	if plotIndex and floor and x and z and SimClient.isSubscribed(plotIndex) then
		around(plotIndex, floor, x, z, function(id)
			if entries[keyOf(plotIndex, id)] == nil then
				local building = buildingOf(plotIndex, id)
				if building and distanceTo(building.drawn, eye) <= Lens.ENTER then
					add(plotIndex, id, building)
				end
			end
		end)
	end
	if next(entries) == nil then
		return
	end
	topDown = Store.buildActive() and Lens.isTopDown(topDown, -camera.CFrame.LookVector.Y)
	local now, ownPlot = os.clock(), SimClient.localPlot()
	for key, entry in entries do
		local building = buildingOf(entry.plotIndex, entry.id)
		local drawn = if building then building.drawn else FactoryView.early(entry.plotIndex, entry.key)
		if drawn == nil and FactoryView.isAway(entry.plotIndex, entry.id) then
			-- One of a whole line being upgraded, whose copy comes in a moment.
			continue
		elseif drawn == nil then
			setFade(entry, "none")
			Machines.setFaded(entry.drawn.model, nil)
			entries[key] = nil
			continue
		end
		local isNew = drawn ~= entry.drawn
		if isNew then
			-- It looks different now, such as after an upgrade: the new model takes over as faded as the old one was.
			-- With the player's own upgrades that is first the copy that is drawn ahead of time, and then the real one.
			local fade: Lens.Fade = entry.fade
			setFade(entry, "none")
			Machines.setFaded(entry.drawn.model, nil)
			entry.drawn = drawn
			setFade(entry, fade)
		end
		local was: Lens.Fade = entry.fade
		-- What the player is about to do something to stays plain to see, and under the pointer.
		local isMarked = entry.plotIndex == ownPlot and Ghosts.isMarked(entry.id)
		local fade: Lens.Fade = nextFade(entry, building, distanceTo(drawn, eye), now)
		setFade(entry, if isMarked and fade == "trace" then "ghost" else fade)
		local goal = if entry.fade == "gone"
			then 1
			elseif entry.fade == "none" then 0
			elseif isMarked or entry.between ~= "no" then MARKED
			elseif entry.fade == "trace" then TRACE
			else GHOST
		local step = dt / FADE_SECONDS
		local shown = entry.shown + math.clamp(goal - entry.shown, -step, step)
		local baseGoal = if goal > GHOST then goal else 0
		local base = entry.base + math.clamp(baseGoal - entry.base, -step, step)
		if shown ~= entry.shown or base ~= entry.base or isNew or entry.fade ~= was then
			entry.shown, entry.base = shown, base
			paint(entry)
		end
		if shown == 0 and base == 0 and entry.fade == "none" then
			entries[key] = nil
		end
	end
end

return MachineFade
