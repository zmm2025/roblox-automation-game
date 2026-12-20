--!strict
--!optimize 2
-- Makes the belts near the player run, with arrows that slide along them. The arrow modelled into a belt can't move, so
-- a plate in the belt's colour covers it.

local GeometryService = game:GetService("GeometryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local Eye = require(script.Parent.Eye)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Kinds)
local LanePath = require(script.Parent.LanePath)
local Lanes = require(script.Parent.Lanes)
local Layout = require(script.Parent.Layout)
local Pieces = require(script.Parent.Pieces)
local PlotView = require(script.Parent.PlotView)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Building = PlotView.Building

-- The moving parts of one belt.
type Run = {
	building: Building?,
	plate: BasePart,
	arrows: { BasePart },
	path: Lanes.Path,
	tier: number,
	-- How many frames apart to move the arrows.
	every: number,
	-- Whether the arrows stop short of the start and the end, where they don't run on from or into another belt.
	clipStart: boolean,
	clipEnd: boolean,
}

local Belts = {}

local REACH_STUDS = 110
-- As far apart as items on a full belt, so that the arrows on each belt keep step with those on the next.
local GAP = Grid.SPACING
local PER_BELT = Grid.CELL_UNITS // GAP
local UNITS_PER_STUD = Grid.CELL_UNITS / Grid.CELL_STUDS
-- How high the arrows are over the belt.
local LIFT = 0.07
local PLATE_THICKNESS = 0.06
local HIDDEN = CFrame.new(0, 10_000, 0)

-- Turns a wedge so that its square corner points along the belt.
local DIAGONAL = math.sqrt(0.5)
local POINTING = CFrame.fromMatrix(
	Vector3.zero,
	Vector3.yAxis,
	Vector3.new(DIAGONAL, 0, DIAGONAL),
	Vector3.new(DIAGONAL, 0, -DIAGONAL)
)
local ARROW_SIZE = 1.15
local ARROW_THICKNESS = 0.06
-- From the front to the back of one of its arms.
local ARROW_ARM = 0.46
-- An arrow this near the end of a belt, in lane units, would hang over the edge, into whatever is next: the side of
-- another belt, or a machine. Where the belt doesn't run on into a belt, it's hidden there instead.
local CLIP_UNITS = 0.75 * Grid.CELL_UNITS / Grid.CELL_STUDS

local runs: { Run } = {}
-- How many of them are in use.
local active = 0
local host: Instance? = nil
local arrowTemplate: BasePart? = nil
-- From the middle of the arrow facing along the belt, to the part.
local arrowOffset = POINTING
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local moved = 0
local frameCount = 0

-- Lane units moved per second, by Mk, and how far along each one is.
local speeds: { number } = {}
local phases: { number } = {}
for tier, def in Kinds.def.belt.tiers do
	speeds[tier] = (def.speed or 0) * Grid.TICKS_PER_SECOND
	phases[tier] = 0
end

local function newWedge(thickness: number, at: CFrame): WedgePart
	local wedge = Instance.new("WedgePart")
	Pieces.still(wedge, Color3.new(1, 1, 1), Enum.Material.Neon)
	wedge.Name = "Arrow"
	wedge.Size = Vector3.new(thickness, ARROW_SIZE, ARROW_SIZE)
	wedge.CFrame = at
	return wedge
end

-- A plain arrowhead at first, and one with a notch in the back once the engine has cut it out.
local function makeArrow()
	local wedge = newWedge(ARROW_THICKNESS, POINTING)
	arrowTemplate = wedge
	arrowOffset = POINTING
	task.spawn(function()
		local ok, pieces = pcall(function(): any
			local cutter = newWedge(1, CFrame.new(0, 0, ARROW_ARM) * POINTING)
			return GeometryService:SubtractAsync(wedge, { cutter }, {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = Enum.RenderFidelity.Performance,
				SplitApart = false,
			})
		end)
		local chevron: any = ok and pieces[1]
		if not chevron or host == nil then
			return
		end
		Pieces.still(chevron, Color3.new(1, 1, 1), Enum.Material.Neon)
		chevron.UsePartColor = true
		chevron.Name = "Arrow"
		arrowTemplate = chevron
		arrowOffset = chevron.CFrame
		-- Those already running start again with the new one.
		Belts.clear()
		Eye.epoch += 1
	end)
end

local function newRun(): Run
	local plate = Pieces.block(Vector3.one, Colors.of(Visuals.beltDeck))
	plate.Name = "Plate"
	plate.Parent = host
	local arrows = {}
	for i = 1, PER_BELT do
		local arrow = (arrowTemplate :: BasePart):Clone()
		arrow.Parent = host
		arrows[i] = arrow
	end
	return {
		building = nil,
		plate = plate,
		arrows = arrows,
		path = { frames = {}, steps = 0, rate = 0 },
		tier = 1,
		every = 1,
		clipStart = false,
		clipEnd = false,
	}
end

local function park(run: Run)
	run.building = nil
	run.plate.CFrame = HIDDEN
	for _, arrow in run.arrows do
		arrow.CFrame = HIDDEN
	end
end

local function assign(run: Run, building: Building, view: PlotView.PlotView)
	run.building = building
	run.tier = math.min(building.tier, #speeds)
	local side = Layout.mainSide(view.layout, building :: any)
	local route = Layout.route(view.layout, {
		typeId = building.typeId,
		slot = 1,
		floor = building.floor,
		exitFloor = building.floor,
		x = building.x,
		z = building.z,
		dir = building.rot,
		length = Grid.CELL_UNITS,
	}, side)
	local cell = WorldConfig.cellToWorld(view.plotIndex, building.floor, building.x, building.z)
	run.path = Lanes.path(route, cell, Grid.CELL_UNITS)

	local color = Colors.glow(Visuals.beltColors[math.min(building.tier, #Visuals.beltColors)])
	for _, arrow in run.arrows do
		arrow.Color = color
	end
	local plate = run.plate
	local rise = LIFT - PLATE_THICKNESS / 2
	if route.kind == "bend" then
		-- Just big enough to cover the modelled arrow, which curves with the belt.
		plate.Size = Vector3.new(2.3, PLATE_THICKNESS, 2)
		plate.CFrame = Lanes.at(run.path, Grid.CELL_UNITS * 0.56) * CFrame.new(0, rise, 0)
	else
		plate.Size = Vector3.new(3, PLATE_THICKNESS, 4)
		plate.CFrame = cell * CFrame.Angles(0, -building.rot * math.pi / 2, 0) * CFrame.new(0, LanePath.DECK + rise, 0)
	end
end

local candidates: { { building: Building, view: PlotView.PlotView, studs: number } } = {}
local wantedView: { [Building]: PlotView.PlotView } = {}

-- Picks the belts to run again: the nearest ones on the player's floor.
function Belts.refresh(views: { [number]: PlotView.PlotView }, most: number)
	table.clear(candidates)
	for _, view in views do
		if view.live then
			for _, building in view.buildings do
				if building.kind == "belt" and building.floor == Eye.floor then
					local studs = (building.centre - Eye.position).Magnitude
					if studs <= REACH_STUDS then
						table.insert(candidates, { building = building, view = view, studs = studs })
					end
				end
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.studs < b.studs
	end)
	local wanted: { [Building]: PlotView.PlotView } = {}
	table.clear(wantedView)
	for i = 1, math.min(#candidates, most) do
		wanted[candidates[i].building] = candidates[i].view
		wantedView[candidates[i].building] = candidates[i].view
	end

	-- Keep the ones that are already running.
	for i = active, 1, -1 do
		local run = runs[i]
		local building = run.building :: Building
		if wanted[building] then
			wanted[building] = nil
		else
			park(run)
			runs[i], runs[active] = runs[active], run
			active -= 1
		end
	end
	for building, view in wanted do
		active += 1
		local run = runs[active]
		if run == nil then
			run = newRun()
			runs[active] = run
		end
		assign(run, building, view)
	end
	for i = 1, active do
		local run = runs[i]
		local building = run.building :: Building
		run.every = Eye.framesBetween(building.centre, speeds[run.tier] / UNITS_PER_STUD)
		-- What's around it may have changed since it started running.
		local view = wantedView[building]
		if view then
			run.clipStart = not Layout.flowsIn(view.layout, building :: any)
			run.clipEnd = not Layout.flowsOn(view.layout, building :: any)
		end
	end
end

function Belts.frame(dt: number)
	if active == 0 then
		return
	end
	for tier, speed in speeds do
		phases[tier] = (phases[tier] + speed * dt) % GAP
	end
	local offset = CFrame.new(0, LIFT, 0) * arrowOffset
	local eye, look, cone = Eye.position, Eye.look, Eye.cone
	frameCount += 1
	local n = 0
	for i = 1, active do
		local run = runs[i]
		local from = (run.building :: Building).centre - eye
		if (frameCount + i) % run.every ~= 0 or from:Dot(look) < cone * from.Magnitude - Grid.CELL_STUDS then
			continue
		end
		local path = run.path
		local rate, last, pos = path.rate, path.steps - 1, phases[run.tier]
		local first = if run.clipStart then CLIP_UNITS else -1
		local final = if run.clipEnd then Grid.CELL_UNITS - CLIP_UNITS else math.huge
		for _, arrow in run.arrows do
			n += 1
			parts[n] = arrow
			if pos < first or pos > final then
				frames[n] = HIDDEN
			else
				local along = pos * rate
				local step = along // 1
				if step > last then
					step = last
				end
				frames[n] = path.frames[step + 1]:Lerp(path.frames[step + 2], along - step) * offset
			end
			pos += GAP
		end
	end
	for i = n + 1, moved do
		parts[i] = nil :: any
		frames[i] = nil :: any
	end
	moved = n
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- The middle of one of the belts running near the player, picked at random, for sparkles. Nil if none are.
function Belts.anySpot(): Vector3?
	if active == 0 then
		return nil
	end
	return (runs[math.random(1, active)].building :: Building).centre
end

-- How many belts are running.
function Belts.count(): number
	return active
end

-- Throws every part away.
function Belts.clear()
	for _, run in runs do
		run.plate:Destroy()
		for _, arrow in run.arrows do
			arrow:Destroy()
		end
	end
	table.clear(runs)
	table.clear(parts)
	table.clear(frames)
	table.clear(candidates)
	table.clear(wantedView)
	active = 0
	moved = 0
end

function Belts.start(parent: Instance)
	host = parent
	makeArrow()
end

function Belts.stop()
	Belts.clear()
	host = nil
	arrowTemplate = nil
end

return Belts
