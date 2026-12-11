--!strict
-- Builds one floor of one plot, sealed with rock or open. Offsets are in the plot's own axes, from the floor's
-- north-west corner: x 0 to 96 is west to east, z 0 to 96 is the back wall to the shaft.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Dressing = require(script.Parent.Dressing)
local Shapes = require(script.Parent.Shapes)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Colors = Dressing.Colors

local FloorBuilder = {}

local NEON = Enum.Material.Neon
local SLATE = Enum.Material.Slate
local SIZE = WorldConfig.FLOOR_SIZE
local HEIGHT = WorldConfig.FLOOR_HEIGHT
local SLAB = WorldConfig.SLAB_THICKNESS
-- From a floor's surface to the rock above.
local CEILING = HEIGHT - SLAB
-- From the grid's edge to the flat wall behind the rough rock.
local WALL_GAP = 7
local WALL_THICKNESS = 8

-- The Core and the lift pad look the same in every layer.
local CORE_WHITE = Color3.fromHex("#f4f0ff")
local CORE_GOLD = Color3.fromHex("#ffc53d")
local CORE_CYAN = Color3.fromHex("#18b8ff")
local CORE_PINK = Color3.fromHex("#ff30c8")
local CORE_LIGHT = Color3.fromHex("#ffe6b8")
local LIFT_DARK = Color3.fromHex("#2b2140")

local function rectMiddle(rect: WorldConfig.CellRect): Vector3
	local x, z = WorldConfig.rectCentre(rect)
	return Vector3.new((x + 0.5) * WorldConfig.CELL, 0, (z + 0.5) * WorldConfig.CELL)
end

local CORE_BASE = rectMiddle(WorldConfig.CORE)
-- The column bulges out into the shaft, so it shows from above and below.
local CORE_COLUMN = Vector3.new(CORE_BASE.X, 0, SIZE - 1.5)
local CORE_DIAMETER = 11
local PAD = rectMiddle(WorldConfig.LIFT_PAD)

-- Marks a part for the client's idle animation, see src/client/world/WorldEffects.
local function pulse(part: BasePart)
	CollectionService:AddTag(part, "WorldPulse")
end

local function newModel(name: string, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

local function buildSlab(parent: Instance, origin: CFrame, colors: Colors)
	local over = WALL_GAP + WALL_THICKNESS
	Shapes.block(
		parent,
		origin * CFrame.new(SIZE / 2, -(SLAB + 1) / 2, (SIZE - over) / 2),
		Vector3.new(SIZE + 2 * over, SLAB - 1, SIZE + over),
		{ name = "Slab", color = colors.rock, material = SLATE, solid = true, shadow = true }
	)
	Shapes.block(
		parent,
		origin * CFrame.new(SIZE / 2, -0.7, SIZE + 0.4),
		Vector3.new(SIZE, 1.6, 0.8),
		{ name = "Edge", color = colors.glow, material = NEON }
	)
end

-- One wall. `frame` is at the middle of the grid's edge, at floor level, looking into the cave.
local function buildWall(
	parent: Instance,
	frame: CFrame,
	length: number,
	columns: number,
	colors: Colors,
	random: Random
)
	Shapes.block(
		parent,
		frame * CFrame.new(0, CEILING / 2, WALL_GAP + WALL_THICKNESS / 2),
		Vector3.new(length, CEILING + 1, WALL_THICKNESS),
		{ name = "Wall", color = colors.rock, material = SLATE, solid = true }
	)
	-- A kerb with a glowing lip.
	Shapes.block(
		parent,
		frame * CFrame.new(0, 0.5, WALL_GAP / 2 + 0.2),
		Vector3.new(length, 4, WALL_GAP),
		{ name = "Kerb", color = colors.rock, material = SLATE, solid = true }
	)
	Shapes.block(
		parent,
		frame * CFrame.new(0, 0.25, 0.3),
		Vector3.new(SIZE, 0.5, 0.8),
		{ name = "Lip", color = colors.glow, material = NEON }
	)
	-- Rough rock over the flat wall.
	local width = SIZE / columns
	for column = 1, columns do
		local tall = random:NextNumber(16, 34)
		local at = Vector3.new(
			(column - 0.5) * width - SIZE / 2 + random:NextNumber(-2, 2),
			tall / 2 + random:NextNumber(-2, 3),
			WALL_GAP - random:NextNumber(0, 2)
		)
		local turn = CFrame.Angles(
			math.rad(random:NextNumber(-7, 5)),
			math.rad(random:NextNumber(-9, 9)),
			math.rad(random:NextNumber(-5, 5))
		)
		Shapes.block(
			parent,
			frame * CFrame.new(at) * turn,
			Vector3.new(width * 0.95, tall, random:NextNumber(7, 9)),
			{ name = "Rock", color = colors.rock:Lerp(colors.wall, random:NextNumber(0.35, 1)), material = SLATE }
		)
	end
	-- The wall arches over into the ceiling.
	Shapes.block(
		parent,
		frame * CFrame.new(0, CEILING - 4, 4) * CFrame.Angles(math.rad(38), 0, 0),
		Vector3.new(length, 8, 22),
		{ name = "Arch", color = colors.wall, material = SLATE }
	)
end

local function buildCave(parent: Instance, origin: CFrame, layer: number, colors: Colors, random: Random)
	Shapes.block(
		parent,
		origin * CFrame.new(SIZE / 2, -0.5, SIZE / 2),
		Vector3.new(SIZE, 1, SIZE),
		{ name = "Floor", color = colors.floor, solid = true }
	)

	local back = origin * CFrame.new(SIZE / 2, 0, 0) * CFrame.Angles(0, math.pi, 0)
	local west = origin * CFrame.new(0, 0, SIZE / 2) * CFrame.Angles(0, -math.pi / 2, 0)
	local east = origin * CFrame.new(SIZE, 0, SIZE / 2) * CFrame.Angles(0, math.pi / 2, 0)
	buildWall(parent, back, SIZE + 2 * (WALL_GAP + WALL_THICKNESS), 4, colors, random)
	buildWall(parent, west, SIZE, 3, colors, random)
	buildWall(parent, east, SIZE, 3, colors, random)

	for _, wall in
		{
			{ frame = back, along = -30, scale = 1.15 },
			{ frame = back, along = 27, scale = 1.15 },
			{ frame = west, along = random:NextNumber(12, 24), scale = 1.25 },
			{ frame = east, along = random:NextNumber(-24, -12), scale = 1.25 },
		}
	do
		local spot = wall.frame * CFrame.new(wall.along, random:NextNumber(11, 17), 2.5)
		Dressing.place(layer, parent, spot, wall.scale, random)
	end

	-- Glowing spikes hanging from the ceiling.
	for i = 1, 3 do
		local at = Vector3.new(random:NextNumber(10, SIZE - 10), CEILING + 1, random:NextNumber(8, SIZE - 30))
		Shapes.spike(
			parent,
			origin * at,
			-Vector3.yAxis,
			random:NextNumber(3, 5),
			random:NextNumber(5, 10),
			random:NextNumber(0, 6),
			{ name = "Spike", color = if i % 2 == 0 then colors.glow else colors.accent, material = NEON }
		)
	end

	local lamp = Shapes.block(
		parent,
		origin * CFrame.new(SIZE / 2, 26, SIZE / 2 - 12),
		Vector3.one,
		{ name = "Lamp", color = colors.glow, transparency = 1 }
	)
	Shapes.light(lamp, colors.glow:Lerp(Color3.new(1, 1, 1), 0.3), 60, 0.8)
end

local function buildCore(parent: Instance, origin: CFrame)
	local core = newModel("Core", parent)
	local column = origin * CFrame.new(CORE_COLUMN)
	local base = origin * CFrame.new(CORE_BASE)

	Shapes.cylinder(
		core,
		column * CFrame.new(0, (HEIGHT - SLAB) / 2, 0),
		CORE_DIAMETER,
		HEIGHT,
		{ name = "Column", color = CORE_WHITE, solid = true, shadow = true }
	)
	-- Slanted bands, like the thread of a drill.
	local slant = CFrame.Angles(math.rad(16), 0, math.rad(8))
	for i = 1, 5 do
		Shapes.cylinder(
			core,
			column * CFrame.new(0, i * 8 - 1, 0) * slant,
			CORE_DIAMETER + 1.4,
			2.2,
			{ name = "Thread", color = CORE_GOLD }
		)
	end
	for i = 1, 4 do
		pulse(
			Shapes.cylinder(
				core,
				column * CFrame.new(0, i * 8 + 3, 0) * slant,
				CORE_DIAMETER + 0.8,
				1.2,
				{ name = "Ring", color = CORE_CYAN, material = NEON }
			)
		)
	end

	-- The intake's base fills the Core's cells.
	Shapes.block(
		core,
		base * CFrame.new(0, 1.6, 0),
		Vector3.new(16, 3.2, 8),
		{ name = "Base", color = CORE_WHITE, solid = true }
	)
	Shapes.block(core, base * CFrame.new(0, 3.4, 0), Vector3.new(16.6, 0.6, 8.6), { name = "Trim", color = CORE_GOLD })
	local intake = Shapes.block(
		core,
		base * CFrame.new(0, 1.8, 0),
		Vector3.new(14.5, 1.4, 8.3),
		{ name = "Intake", color = CORE_PINK, material = NEON }
	)
	pulse(intake)
	Shapes.light(intake, CORE_LIGHT, 34, 1)
end

local function buildDrillTip(parent: Instance, origin: CFrame)
	local tip = newModel("DrillTip", parent)
	local column = origin * CFrame.new(CORE_COLUMN)
	local y = -SLAB
	for _, step in
		{
			{ diameter = 14, height = 3, color = CORE_GOLD },
			{ diameter = 11.5, height = 5, color = CORE_WHITE },
			{ diameter = 9, height = 5, color = CORE_GOLD },
			{ diameter = 6, height = 5, color = CORE_WHITE },
		}
	do
		Shapes.cylinder(
			tip,
			column * CFrame.new(0, y - step.height / 2, 0),
			step.diameter,
			step.height,
			{ color = step.color }
		)
		y -= step.height
		pulse(
			Shapes.cylinder(
				tip,
				column * CFrame.new(0, y, 0),
				step.diameter - 0.6,
				1.2,
				{ color = CORE_PINK, material = NEON }
			)
		)
	end
	pulse(Shapes.cylinder(tip, column * CFrame.new(0, y - 3, 0), 3, 6, { color = CORE_PINK, material = NEON }))
end

local function buildLiftPad(parent: Instance, origin: CFrame, color: Color3)
	local pad = newModel("LiftPad", parent)
	local centre = origin * CFrame.new(PAD)
	Shapes.cylinder(pad, centre * CFrame.new(0, 0.1, 0), 8, 0.5, { name = "Base", color = LIFT_DARK })
	Shapes.cylinder(pad, centre * CFrame.new(0, 0.3, 0), 6.6, 0.5, { name = "Glow", color = color, material = NEON })
	Shapes.cylinder(
		pad,
		centre * CFrame.new(0, 6, 0),
		5.6,
		12,
		{ name = "Shine", color = color, material = NEON, transparency = 0.85 }
	)
	-- A chevron pointing down.
	for _, side in { -1, 1 } do
		Shapes.block(
			pad,
			centre * CFrame.new(side * 0.7, 9, 0) * CFrame.Angles(0, 0, side * math.rad(45)),
			Vector3.new(2.4, 0.6, 0.6),
			{ name = "Chevron", color = Color3.new(1, 1, 1), material = NEON }
		)
	end
end

local function buildSeal(parent: Instance, origin: CFrame, colors: Colors, random: Random)
	local seal = newModel("Seal", parent)
	Shapes.block(
		seal,
		origin * CFrame.new(SIZE / 2, CEILING / 2 - 0.5, SIZE - 10),
		Vector3.new(SIZE + 6, CEILING + 1, 8),
		{ name = "Face", color = colors.rock, material = SLATE, solid = true }
	)
	-- Boulders, leaving the middle clear for the drill.
	for _, x in { 6, 20, 33, 63, 76, 90 } do
		local tall = random:NextNumber(20, 40)
		local turn = CFrame.Angles(
			math.rad(random:NextNumber(-8, 8)),
			math.rad(random:NextNumber(-14, 14)),
			math.rad(random:NextNumber(-8, 8))
		)
		Shapes.block(
			seal,
			origin * CFrame.new(x, tall / 2 + random:NextNumber(-2, CEILING - tall), SIZE - 6) * turn,
			Vector3.new(random:NextNumber(13, 18), tall, 7),
			{
				name = "Boulder",
				color = colors.rock:Lerp(colors.wall, random:NextNumber(0.2, 0.8)),
				material = SLATE,
				solid = true,
			}
		)
	end
	-- Cracks bursting from where the drill is biting, glowing with what's behind.
	local cracks = 9
	for i = 1, cracks do
		local angle = (i + random:NextNumber(-0.25, 0.25)) / cracks * 2 * math.pi
		local direction = origin:VectorToWorldSpace(Vector3.new(math.cos(angle), math.sin(angle), 0))
		local length = random:NextNumber(10, 13) * (if i % 2 == 0 then 1.5 else 0.8)
		pulse(
			Shapes.spike(
				seal,
				origin * Vector3.new(SIZE / 2, 18, SIZE - 6) + direction * 3,
				direction,
				2.2,
				length,
				0,
				{ name = "Crack", color = colors.glow, material = NEON }
			)
		)
	end
end

-- Breaks the rock away.
local function blast(seal: Instance, origin: CFrame, glow: Color3)
	local random = Random.new()
	local out = -origin.LookVector
	for _, part in seal:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			local fling = out * random:NextNumber(25, 60)
				+ origin.RightVector * random:NextNumber(-12, 12)
				- Vector3.yAxis * random:NextNumber(20, 70)
			local spin = CFrame.Angles(random:NextNumber(-2, 2), random:NextNumber(-2, 2), random:NextNumber(-2, 2))
			local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(part, info, {
				CFrame = CFrame.new(part.Position + fling) * part.CFrame.Rotation * spin,
				Size = part.Size * 0.15,
			}):Play()
		end
	end
	Debris:AddItem(seal, 0.95)

	local cloud = Shapes.block(
		workspace,
		origin * CFrame.new(SIZE / 2, CEILING / 2, SIZE - 8),
		Vector3.new(SIZE, CEILING, 1),
		{ name = "Blast", color = glow, transparency = 1 }
	)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(Color3.new(1, 1, 1), glow)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(5, 0)
	sparks.Lifetime = NumberRange.new(0.6, 1.4)
	sparks.Speed = NumberRange.new(20, 60)
	sparks.SpreadAngle = Vector2.new(50, 50)
	sparks.EmissionDirection = Enum.NormalId.Back
	sparks.Rate = 400
	sparks.Parent = cloud
	task.delay(0.35, function()
		sparks.Enabled = false
	end)
	Debris:AddItem(cloud, 2.5)
end

function FloorBuilder.buildSealed(parent: Instance, plotIndex: number, floor: number): Model
	local origin = WorldConfig.floorOrigin(plotIndex, floor)
	local colors = Dressing.colors(floor)
	local model = newModel(`Floor{floor}`, parent)
	buildSlab(model, origin, colors)
	buildSeal(model, origin, colors, Random.new(plotIndex * 100 + floor))
	return model
end

-- Opens a sealed floor. `quiet` skips the explosion.
function FloorBuilder.open(model: Model, plotIndex: number, floor: number, quiet: boolean)
	local origin = WorldConfig.floorOrigin(plotIndex, floor)
	local colors = Dressing.colors(floor)

	local cave = newModel("Cave", model)
	buildCave(cave, origin, floor, colors, Random.new(plotIndex * 100 + floor))
	buildCore(cave, origin)
	buildLiftPad(cave, origin, colors.accent)

	local seal = model:FindFirstChild("Seal")
	if seal and quiet then
		seal:Destroy()
	elseif seal then
		blast(seal, origin, colors.glow)
	end
end

-- Lights an open floor's lift pad up, or leaves it dark when there is nowhere to go.
function FloorBuilder.setLiftActive(model: Model, active: boolean)
	local pad = model:FindFirstChild("LiftPad", true)
	if not pad then
		return
	end
	for _, part in pad:GetChildren() do
		if part:IsA("BasePart") and part.Name ~= "Base" then
			part.Transparency = if not active then 1 elseif part.Name == "Shine" then 0.85 else 0
		end
	end
end

-- Adds the drill under a plot's deepest open floor, or takes it away.
function FloorBuilder.setDrillTip(model: Model, plotIndex: number, floor: number, present: boolean)
	local tip = model:FindFirstChild("DrillTip")
	if present and not tip then
		buildDrillTip(model, WorldConfig.floorOrigin(plotIndex, floor))
	elseif tip and not present then
		tip:Destroy()
	end
end

return FloorBuilder
