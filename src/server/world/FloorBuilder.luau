--!strict
-- Builds one floor of one plot, sealed with rock or open. Offsets are in the plot's own axes, from the floor's
-- north-west corner: x 0 to 96 is west to east, z 0 to 96 is the back wall to the shaft.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Kit = require(ReplicatedStorage.Shared.Kit)
local Scenery = require(ReplicatedStorage.Shared.Scenery)
local Shapes = require(script.Parent.Shapes)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local FloorBuilder = {}

local NEON = Enum.Material.Neon
local SLATE = Enum.Material.Slate
local SIZE = WorldConfig.FLOOR_SIZE
local HEIGHT = WorldConfig.FLOOR_HEIGHT
local SLAB = WorldConfig.SLAB_THICKNESS
local CEILING = Scenery.CEILING
-- How far a floor's slab reaches past the build grid, to under its rock walls.
local OVERHANG = Scenery.GALLERY + 2

local CORE_LIGHT = Color3.fromHex("#ffe6b8")

-- How fast the Core's moving parts turn, in radians per second.
local COLLAR_SPIN = 0.9
local BIT_SPIN = 3.2
local CROWN_SPIN = 0.45

local function rectMiddle(rect: WorldConfig.CellRect): Vector3
	local x, z = WorldConfig.rectCentre(rect)
	return Vector3.new((x + 0.5) * WorldConfig.CELL, 0, (z + 0.5) * WorldConfig.CELL)
end

-- All of the Core's models have their origins here. Its column bulges out over the shaft, so it shows from above and
-- below.
local CORE = rectMiddle(WorldConfig.CORE)
local PAD = rectMiddle(WorldConfig.LIFT_PAD)

-- Marks a part for the client's idle animation, see src/client/world/WorldEffects.
local function pulse(part: BasePart)
	CollectionService:AddTag(part, "WorldPulse")
end

-- Marks a part to be turned by clients, see src/client/world/Spinners.
local function turn(part: BasePart, speed: number)
	part:SetAttribute("SpinSpeed", speed)
	CollectionService:AddTag(part, "WorldSpin")
end

local function newModel(name: string, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

-- The slab under a floor, in the colours of the layer it's the ceiling of.
local function buildSlab(parent: Instance, origin: CFrame, floor: number)
	Shapes.block(
		parent,
		origin * CFrame.new(SIZE / 2, -(SLAB + 0.1) / 2, (SIZE - OVERHANG) / 2),
		Vector3.new(SIZE + 2 * OVERHANG, SLAB - 0.1, SIZE + OVERHANG),
		{
			name = "Slab",
			color = Kit.rock(math.min(floor + 1, WorldConfig.LAYER_COUNT), 0.35),
			material = SLATE,
			solid = true,
			shadow = true,
		}
	)
end

-- Stands up rock that can't be walked through.
local function buildRock(parent: Instance, origin: CFrame, layer: number, pieces: { Scenery.Piece })
	for _, piece in pieces do
		Kit.place(
			parent,
			piece.model,
			origin * CFrame.new(piece.x, piece.y, piece.z) * CFrame.Angles(0, piece.yaw, 0),
			{
				name = "Rock",
				scale = Vector3.new(piece.scaleX, piece.scaleY, piece.scaleZ),
				tint = Kit.rock(layer, piece.shade),
				solid = true,
				-- Or the sun would shine in through it.
				shadow = true,
			}
		)
	end
end

local function buildCave(parent: Instance, origin: CFrame, plotIndex: number, layer: number)
	Shapes.block(
		parent,
		origin * CFrame.new(SIZE / 2, -0.5, (SIZE - OVERHANG) / 2),
		Vector3.new(SIZE + 2 * OVERHANG, 1, SIZE + OVERHANG),
		{ name = "Floor", color = Kit.colors(layer).floor, solid = true }
	)
	-- A glowing strip along the front of the floor, so the open floors read as lines of light across the shaft.
	Shapes.block(
		parent,
		origin * CFrame.new(SIZE / 2, -0.35, SIZE + 0.25),
		Vector3.new(SIZE + 2 * Scenery.GALLERY, 0.5, 0.5),
		{ name = "Lip", color = Kit.colors(layer).glow, material = NEON }
	)
	buildRock(parent, origin, layer, Scenery.walls(plotIndex, layer))
end

local function buildCore(parent: Instance, origin: CFrame, floor: number)
	local core = newModel("Core", parent)
	local base = origin * CFrame.new(CORE)

	local intake = Kit.place(core, Visuals.core, base, { name = "Intake", solid = true, shadow = true })
	Shapes.light(intake.IntakeGlow, CORE_LIGHT, 34, 0.7)

	local intakeTop = intake.IntakeBody.Size.Y
	local column = Kit.place(
		core,
		"core_column",
		base * CFrame.new(0, intakeTop, 0),
		{ name = "Column", solid = true, shadow = true }
	)
	pulse(column.ColumnGlow)
	turn(column.ColumnSpin, COLLAR_SPIN)

	-- The floor above's intake stands on this column. The top one has the crown on it instead.
	if floor == 1 then
		local crown = Kit.place(core, "core_crown", base * CFrame.new(0, HEIGHT, 0), { name = "Crown", shadow = true })
		pulse(crown.CrownGlow)
		turn(crown.CrownSpin, CROWN_SPIN)
	end
end

local function buildDrillTip(parent: Instance, origin: CFrame)
	local model = newModel("DrillTip", parent)
	local tip = Kit.place(model, "core_drill_tip", origin * CFrame.new(CORE), { name = "Tip", shadow = true })
	pulse(tip.TipGlow)
	turn(tip.TipSpin, BIT_SPIN)
end

local function buildLiftPad(parent: Instance, origin: CFrame, color: Color3)
	local pad = newModel("LiftPad", parent)
	local centre = origin * CFrame.new(PAD)
	Kit.place(pad, Visuals.liftPad, centre, { name = "Pad", glow = color })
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

local function buildSeal(parent: Instance, origin: CFrame, plotIndex: number, layer: number)
	local seal = newModel("Seal", parent)
	buildRock(seal, origin, layer, Scenery.seal(plotIndex, layer))
	-- Cracks bursting from where the drill is biting, glowing with what's behind.
	local random = Random.new(plotIndex * 100 + layer)
	local cracks = 7
	for i = 1, cracks do
		local angle = (i + random:NextNumber(-0.25, 0.25)) / cracks * 2 * math.pi
		local direction = origin:VectorToWorldSpace(Vector3.new(math.cos(angle), math.sin(angle), 0))
		local length = random:NextNumber(10, 13) * (if i % 2 == 0 then 1.5 else 0.8)
		pulse(
			Shapes.spike(
				seal,
				origin * Vector3.new(SIZE / 2, 18, SIZE - 2) + direction * 3,
				direction,
				2.2,
				length,
				0,
				{ name = "Crack", color = Kit.colors(layer).glow, material = NEON }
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
	local model = newModel(`Floor{floor}`, parent)
	buildSlab(model, origin, floor)
	buildSeal(model, origin, plotIndex, floor)
	return model
end

-- Opens a sealed floor. `quiet` skips the explosion.
function FloorBuilder.open(model: Model, plotIndex: number, floor: number, quiet: boolean)
	local origin = WorldConfig.floorOrigin(plotIndex, floor)
	local colors = Kit.colors(floor)

	local cave = newModel("Cave", model)
	buildCave(cave, origin, plotIndex, floor)
	buildCore(cave, origin, floor)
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
		if part:IsA("BasePart") and part.Name ~= "PadBody" then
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
