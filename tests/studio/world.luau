--!strict
-- Checks that nothing in the world stands where players build, and that it stays within its budgets of parts and of
-- instances with every floor of every plot open, from each floor of a plot and from the Top Level. For the worst case,
-- every plot also has a Star Beacon of the last tier and a Core Drill grown all the way, and the Giant Geode is up. In
-- a playtest:
--
--   node tools/studio/cli.mjs exec --dm Server --code 'for _, plot in workspace.World.Plots:GetChildren() do plot:SetAttribute("DebugUnlock", 6) end'
--   node tools/studio/cli.mjs exec --dm Server --code 'local d = game.ServerStorage.PlayDebug local p = game.Players:GetPlayers()[1] d:Invoke("beacons", p, 7, 5) d:Invoke("event", p, "giantGeode")'
--   node tools/studio/cli.mjs exec --dm Client --file tests/studio/world.luau
--
-- Not part of the built place.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- What there was on 23 December 2026, and a tenth more. The fullest view was from floor 1: 3,448 parts. The server
-- builds 3,036 of them, all six floors of all six plots: 1,860 are the marks and trim on the ground, with none laid
-- wholly within the cells of the Core or the lift pad. Another 358 are the caves' props, and 54 the Beacons, the event and the
-- signs. The build floors' relief, which the client draws on the layer it's in, isn't counted: the unit tests hold it
-- to a limit.
local PART_BUDGET = 3800
-- 3,750 there: the same parts, and the folders, models, lights and effects that go with them.
local INSTANCE_BUDGET = 4130
-- Over the floor's own thickness, and under anything hanging from the ceiling.
local LOW, HIGH = 0.2, 24
-- Parts may touch the grid's edge.
local SLACK = 0.05

local world = (workspace :: any).World :: Instance
-- What the client draws in the world besides the caves' props: the Beacons, the event stage, the events' rocks, the
-- marks over Hyper Veins, the tags over Sorters, and the signs over lift pads and Item Lifts.
local EXTRAS = { "StarBeacons", "EventStage", "EventRocks", "Marks", "SorterTags", "Signs" }
local failures: { string } = {}
local camera = workspace.CurrentCamera :: Camera

local function isOver(rect: WorldConfig.CellRect, x0: number, x1: number, z0: number, z1: number): boolean
	local cell = WorldConfig.CELL
	return x0 >= rect.x0 * cell - SLACK
		and x1 <= (rect.x1 + 1) * cell + SLACK
		and z0 >= rect.z0 * cell - SLACK
		and z1 <= WorldConfig.FLOOR_SIZE + 16
end

-- Checks one part against the floor of a plot it's nearest to.
local function check(part: BasePart, plotIndex: number, floor: number)
	local inFloor = WorldConfig.floorOrigin(plotIndex, floor):ToObjectSpace(part.CFrame)
	local half = part.Size / 2
	local right, up, back = inFloor.RightVector, inFloor.UpVector, -inFloor.LookVector
	-- What turns is round about its own up axis, so however far it has turned, it reaches as far. That axis can lean, as
	-- the Star Core's halos do.
	local isRound = CollectionService:HasTag(part, "WorldSpin")
	local function reach(axis: "X" | "Y" | "Z"): number
		local r, u, b = right :: any, up :: any, back :: any
		local thick = math.abs(u[axis]) * half.Y
		if isRound then
			return math.sqrt(math.max(1 - u[axis] ^ 2, 0)) * math.max(half.X, half.Z) + thick
		end
		return math.abs(r[axis]) * half.X + thick + math.abs(b[axis]) * half.Z
	end
	local at = inFloor.Position
	local x0, x1 = at.X - reach("X"), at.X + reach("X")
	local y0, y1 = at.Y - reach("Y"), at.Y + reach("Y")
	local z0, z1 = at.Z - reach("Z"), at.Z + reach("Z")
	local size = WorldConfig.FLOOR_SIZE - SLACK
	if x0 >= size or x1 <= SLACK or z0 >= size or z1 <= SLACK or y0 >= HIGH or y1 <= LOW then
		return
	end
	if isOver(WorldConfig.CORE, x0, x1, z0, z1) or isOver(WorldConfig.LIFT_PAD, x0, x1, z0, z1) then
		return
	end
	table.insert(
		failures,
		string.format(
			"%s is in plot %d floor %d: x %.1f to %.1f, y %.1f to %.1f, z %.1f to %.1f",
			part:GetFullName(),
			plotIndex,
			floor,
			x0,
			x1,
			y0,
			y1,
			z0,
			z1
		)
	)
end

local function parts(root: Instance?): { BasePart }
	local list: { BasePart } = {}
	for _, instance in (if root then root:GetDescendants() else {}) :: { Instance } do
		if instance:IsA("BasePart") then
			table.insert(list, instance)
		end
	end
	return list
end

local function count(root: Instance?): number
	return if root then #root:GetDescendants() else 0
end

local function extras(): ({ BasePart }, number)
	local list: { BasePart } = {}
	local instances = 0
	for _, name in EXTRAS do
		local root = workspace:FindFirstChild(name)
		for _, part in parts(root) do
			table.insert(list, part)
		end
		instances += count(root)
	end
	return list, instances
end

local checked = 0
local most, typical = 0, ""
local mostInstances, typicalInstances = 0, ""
local original = camera.CameraType
camera.CameraType = Enum.CameraType.Scriptable
-- From each floor of plot 1, and then from the Top Level, beside the event stage and looking across the shaft.
local stageX, stageY, stageZ = WorldConfig.stageXYZ()
local views: { { name: string, at: CFrame, floor: number? } } = {}
for floor = 1, WorldConfig.LAYER_COUNT do
	table.insert(
		views,
		{ name = `floor {floor}`, at = WorldConfig.floorOrigin(1, floor) * CFrame.new(48, 20, 90), floor = floor }
	)
end
table.insert(views, {
	name = "the Top Level",
	at = CFrame.lookAt(Vector3.new(stageX * 1.15, stageY + 30, stageZ * 1.15), Vector3.new(0, stageY + 20, 0)),
})
local byView: { string } = {}
for _, shot in views do
	-- Each floor is dressed only while the camera is near it.
	local from = os.clock()
	while os.clock() - from < 1.5 do
		camera.CFrame = shot.at
		RunService.RenderStepped:Wait()
	end
	local props = parts(workspace:FindFirstChild("CaveProps"))
	local built = parts(world)
	local more, moreInstances = extras()
	local total = #props + #built + #more
	if total > most then
		most = total
		typical = `{#built} built by the server, {#props} props and {#more} more, from {shot.name}`
	end
	local instances = count(workspace:FindFirstChild("CaveProps")) + count(world) + moreInstances
	if instances > mostInstances then
		mostInstances = instances
		typicalInstances = `from {shot.name}`
	end
	table.insert(byView, `{shot.name}: {total} parts, {instances} instances`)
	local floor = shot.floor
	if floor == nil then
		continue
	end
	for plotIndex = 1, WorldConfig.PLOT_COUNT do
		for _, list in { props, built } do
			for _, part in list do
				checked += 1
				check(part, plotIndex, floor)
			end
		end
	end
end
camera.CameraType = original

if most > PART_BUDGET then
	table.insert(failures, `{most} parts is over the budget of {PART_BUDGET}`)
end
if mostInstances >= INSTANCE_BUDGET then
	table.insert(failures, `{mostInstances} instances is over the budget of {INSTANCE_BUDGET}`)
end
local shown = { table.unpack(failures, 1, 12) }
return `{#failures} failures, {checked} checks. At most {most} parts: {typical}. At most {mostInstances} instances, `
	.. `{typicalInstances}.\n`
	.. table.concat(byView, "\n")
	.. "\n"
	.. table.concat(shown, "\n")
