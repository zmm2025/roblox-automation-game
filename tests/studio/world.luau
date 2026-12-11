--!strict
-- Checks that nothing in the world stands where players build, and that it stays within its budgets of parts and of
-- instances with every floor of every plot open. In a playtest:
--
--   node tools/studio/cli.mjs exec --dm Server --code 'for _, plot in workspace.World.Plots:GetChildren() do plot:SetAttribute("DebugUnlock", 6) end'
--   node tools/studio/cli.mjs exec --dm Client --file tests/studio/world.luau
--
-- Not part of the built place.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local PART_BUDGET = 1400
local INSTANCE_BUDGET = 1500
-- Over the floor's own thickness, and under anything hanging from the ceiling.
local LOW, HIGH = 0.2, 24
-- Parts may touch the grid's edge.
local SLACK = 0.05

local world = (workspace :: any).World :: Instance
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
	if CollectionService:HasTag(part, "WorldSpin") then
		-- Round, so however far it has turned, it reaches as far.
		right, back = Vector3.xAxis, Vector3.zAxis
	end
	local function reach(axis: "X" | "Y" | "Z"): number
		local r, u, b = right :: any, up :: any, back :: any
		return math.abs(r[axis]) * half.X + math.abs(u[axis]) * half.Y + math.abs(b[axis]) * half.Z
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

local checked = 0
local most, typical = 0, ""
local mostInstances, typicalInstances = 0, ""
local original = camera.CameraType
camera.CameraType = Enum.CameraType.Scriptable
for floor = 1, WorldConfig.LAYER_COUNT do
	-- Each floor is dressed only while the camera is near it.
	local view = WorldConfig.floorOrigin(1, floor) * CFrame.new(48, 20, 90)
	local from = os.clock()
	while os.clock() - from < 1 do
		camera.CFrame = view
		RunService.RenderStepped:Wait()
	end
	local props = parts(workspace:FindFirstChild("CaveProps"))
	local built = parts(world)
	if #props + #built > most then
		most = #props + #built
		typical = `{#built} built by the server and {#props} props, from floor {floor}`
	end
	local instances = count(workspace:FindFirstChild("CaveProps")) + count(world)
	if instances > mostInstances then
		mostInstances = instances
		typicalInstances = `from floor {floor}`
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
	.. table.concat(shown, "\n")
