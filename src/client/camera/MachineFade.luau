--!strict
-- Fades machines out of the camera's way (see Lens for when). One that the camera is inside, or that fills the view in
-- front of the player, goes altogether, so its inside is never seen. One further off in front of the player only fades
-- to a ghost: its base stays solid and the arrow out of its front shows, so it never looks missing. That arrow goes with
-- the last of one that goes altogether. Only its look changes, and only here: it goes on working, and its badge stays up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingModel = require(script.Parent.Parent.factory.BuildingModel)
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
-- How far a ghost fades: enough to see past, not so far that it looks gone.
local GHOST = 0.6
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
-- From one point along the line to the next, looking for machines.
local STRIDE = 2
-- What lies flat on the floor never fades.
local FLAT: { [string]: boolean } = { belt = true, bridge = true, splitter = true }

type Entry = {
	plotIndex: number,
	id: number,
	-- Where it is, for the copy that stands in for it while an upgrade is on its way.
	key: number,
	drawn: BuildingModel.BuildingModel,
	fade: Lens.Fade,
	-- How it stands to the line from the camera to the player.
	between: Lens.Between,
	-- How see-through it is drawn now, from 0 to 1.
	shown: number,
}

local entries: { [number]: Entry } = {}
-- The hull of each model's hit shape.
local hulls: { [any]: Lens.Box } = {}
local topDown = false

local function keyOf(plotIndex: number, id: number): number
	return plotIndex * 1e8 + id
end

local function distanceTo(drawn: BuildingModel.BuildingModel, eye: Vector3): number
	local nearest = math.huge
	for _, shape in drawn.shapes do
		local hull: Lens.Box? = hulls[shape.boxes] or Lens.hull(shape.boxes :: any)
		if hull then
			hulls[shape.boxes] = hull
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
	local shown = entry.shown
	-- The base and the arrow only go with the last of a machine that goes altogether.
	local base = math.max(shown - GHOST, 0) / (1 - GHOST)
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
		between = "no",
		shown = 0,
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

-- Nothing is between the camera and the player any more, until `between` says so.
function MachineFade.clear()
	for _, entry in entries do
		entry.between = "no"
	end
end

-- Finds the machines of a floor on the line from the camera to what it looks at.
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
	FactoryView.setGone(entry.drawn.model, fade == "gone")
end

-- Every frame: finds what the camera is inside, and moves each fade on.
function MachineFade.frame(dt: number)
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
		setFade(entry, Lens.step(was, distanceTo(drawn, eye), if topDown then "no" else entry.between))
		local goal = if entry.fade == "gone" then 1 elseif entry.fade == "ghost" then GHOST else 0
		local step = dt / FADE_SECONDS
		local shown = entry.shown + math.clamp(goal - entry.shown, -step, step)
		if shown ~= entry.shown or isNew or entry.fade ~= was then
			entry.shown = shown
			paint(entry)
		end
		if shown == 0 and entry.fade == "none" then
			entries[key] = nil
		end
	end
end

return MachineFade
