--!strict
-- Builds the shaft everyone shares (the corner pillars, the public ledges, the Rim and the pool) and every plot's
-- sealed floors.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dressing = require(script.Parent.Dressing)
local FloorBuilder = require(script.Parent.FloorBuilder)
local Shapes = require(script.Parent.Shapes)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local WorldBuilder = {}

local NEON = Enum.Material.Neon
local SLATE = Enum.Material.Slate
local SIDES = 6
local POOL_COLOR = Color3.fromHex("#18c8ff")
local POOL_LIGHT = Color3.fromHex("#a8f6ff")
local RIM_COLOR = Color3.fromHex("#ffd23d")

-- The side of a hexagon from its apothem.
local function sideLength(apothem: number): number
	return apothem * 2 / math.sqrt(3)
end

-- A point some distance from the shaft's axis, at `turns` sixths of the way round, looking at the axis. Whole turns
-- face the plots and half turns face the corners between them.
local function around(turns: number, distance: number, y: number): CFrame
	local angle = turns * 2 * math.pi / SIDES
	local position = Vector3.new(math.sin(angle) * distance, y, math.cos(angle) * distance)
	return CFrame.new(position) * CFrame.Angles(0, angle, 0)
end

local function corner(index: number, distance: number, y: number): CFrame
	return around(index - 0.5, distance, y)
end

-- A flat hexagonal ring with a glowing inner edge. Neighbouring sides overlap at the corners, so alternate ones sit a
-- hair lower to stop the overlap flickering.
local function buildRing(
	parent: Instance,
	y: number,
	outer: number,
	thickness: number,
	color: Color3,
	glow: Color3,
	shadow: boolean
)
	local inner = WorldConfig.LEDGE_APOTHEM
	for side = 1, SIDES do
		local top = y - (side % 2) * 0.05
		Shapes.block(
			parent,
			around(side - 1, (inner + outer) / 2, top - thickness / 2),
			Vector3.new(sideLength(outer), thickness, outer - inner),
			{ name = "Ledge", color = color, material = SLATE, solid = true, shadow = shadow }
		)
		Shapes.block(
			parent,
			around(side - 1, inner, y - 0.6),
			Vector3.new(sideLength(inner) + 0.8, 1.6, 1),
			{ name = "LedgeGlow", color = glow, material = NEON }
		)
	end
end

local function buildLayer(parent: Instance, layer: number)
	local colors = Dressing.colors(layer)
	local y = WorldConfig.floorY(layer)
	local height = WorldConfig.FLOOR_HEIGHT

	buildRing(parent, y - 0.2, WorldConfig.SHAFT_APOTHEM, 2, colors.wall, colors.glow, false)

	for index = 1, SIDES do
		local random = Random.new(1000 + index * 10 + layer)
		local face = corner(index, 126, y + height / 2 - WorldConfig.SLAB_THICKNESS)
		Shapes.block(
			parent,
			face * CFrame.new(0, 0, 16),
			Vector3.new(40, height, 32),
			{ name = "Pillar", color = colors.rock, material = SLATE, solid = true }
		)
		for _, side in { -1, 1 } do
			local turn = CFrame.Angles(
				math.rad(random:NextNumber(-6, 6)),
				side * math.rad(random:NextNumber(6, 16)),
				math.rad(random:NextNumber(-7, 7))
			)
			Shapes.block(
				parent,
				face * CFrame.new(side * 12, random:NextNumber(-6, 6), 0.5) * turn,
				Vector3.new(13, random:NextNumber(26, 38), 9),
				{ name = "Rock", color = colors.rock:Lerp(colors.wall, random:NextNumber(0.5, 1)), material = SLATE }
			)
		end
		-- A vein of light running down the whole shaft, changing colour with the layers.
		Shapes.block(
			parent,
			face * CFrame.new(0, 0, -0.4),
			Vector3.new(3, height, 1.4),
			{ name = "Vein", color = colors.glow, material = NEON }
		)
		Dressing.place(layer, parent, face * CFrame.new(-9, 4, -3), 1.25, random)
		Dressing.place(layer, parent, face * CFrame.new(10, -6, -3), 0.8, random)
	end
end

-- Threads of light strung between the corners of the third layer.
local function buildPrismThreads(parent: Instance)
	local colors = Dressing.colors(3)
	for index = 1, SIDES do
		for skip, color in { colors.glow, colors.accent } do
			local y = WorldConfig.floorY(3) + 30 + skip * 4
			local from = corner(index, 122, y).Position
			local to = corner(index + skip, 122, y).Position
			Shapes.block(
				parent,
				CFrame.lookAt((from + to) / 2, to),
				Vector3.new(0.5, 0.5, (to - from).Magnitude),
				{ name = "Thread", color = color, material = NEON }
			)
		end
	end
end

local function buildRim(parent: Instance)
	local colors = Dressing.colors(1)
	local y = WorldConfig.RIM_Y
	-- The deck reaches far enough back to roof floor 1 over.
	buildRing(parent, y, 232, WorldConfig.SLAB_THICKNESS, colors.wall, RIM_COLOR, true)

	local random = Random.new(7)
	for half = 1, SIDES * 2 do
		local height = random:NextNumber(34, 78)
		local turn = CFrame.Angles(
			math.rad(random:NextNumber(4, 12)),
			math.rad(random:NextNumber(-8, 8)),
			math.rad(random:NextNumber(-5, 5))
		)
		Shapes.block(parent, around(half / 2, 220, y + height / 2 - 4) * turn, Vector3.new(132, height + 8, 26), {
			name = "Crater",
			color = colors.rock:Lerp(colors.wall, random:NextNumber()),
			material = SLATE,
			solid = true,
		})
	end
	for index = 1, SIDES do
		local ground = corner(index, 176, y) * CFrame.Angles(math.rad(50), 0, 0)
		Dressing.place(1, parent, ground, 3.4, random)

		local post = corner(index, 124, y)
		Shapes.block(
			parent,
			post * CFrame.new(0, 5, 0),
			Vector3.new(5, 10, 5),
			{ name = "Post", color = colors.rock, material = SLATE, solid = true }
		)
		local cap = Shapes.block(
			parent,
			post * CFrame.new(0, 11.5, 0) * CFrame.Angles(0.6, 0, 0.6),
			Vector3.one * 4.5,
			{ name = "Cap", color = if index % 2 == 0 then colors.accent else colors.glow, material = NEON }
		)
		Shapes.light(cap, cap.Color, 30, 1)
	end

	-- Only used by someone with no plot.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "RimSpawn"
	spawn.Anchored = true
	spawn.CanTouch = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.Material = NEON
	spawn.Color = RIM_COLOR
	spawn.CFrame = around(0, 130, y)
	spawn.Parent = parent
end

local function buildPool(parent: Instance)
	local colors = Dressing.colors(WorldConfig.LAYER_COUNT)
	local y = WorldConfig.POOL_Y
	local apothem = WorldConfig.SHAFT_APOTHEM
	local wallTop = WorldConfig.floorY(WorldConfig.LAYER_COUNT) - 1
	for side = 1, SIDES do
		Shapes.block(
			parent,
			around(side - 1, apothem + 4, (wallTop + y) / 2),
			Vector3.new(sideLength(apothem) + 10, wallTop - y + 12, 8),
			{ name = "Base", color = colors.wall, material = SLATE, solid = true }
		)
	end
	-- Three crossed blocks make a hexagon.
	for side = 1, SIDES / 2 do
		Shapes.block(
			parent,
			around(side - 1, 0, y - 6),
			Vector3.new(sideLength(apothem), 12, apothem * 2),
			{ name = "Pool", color = POOL_COLOR, material = NEON, solid = true }
		)
	end
	local eye = Shapes.cylinder(
		parent,
		CFrame.new(0, y + 0.2, 0),
		110,
		1,
		{ name = "PoolEye", color = POOL_LIGHT, material = NEON }
	)
	CollectionService:AddTag(eye, "WorldPulse")

	local source = Shapes.block(
		parent,
		CFrame.new(0, y + 1, 0),
		Vector3.new(110, 1, 110),
		{ name = "Geyser", color = POOL_COLOR, transparency = 1 }
	)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(Color3.new(1, 1, 1), POOL_COLOR)
	bubbles.LightEmission = 1
	bubbles.Size = NumberSequence.new(3, 0)
	bubbles.Lifetime = NumberRange.new(3, 6)
	bubbles.Speed = NumberRange.new(14, 34)
	bubbles.SpreadAngle = Vector2.new(6, 6)
	bubbles.Rate = 30
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Parent = source

	-- A shaft of light rising up the middle.
	local bottom = Instance.new("Attachment")
	bottom.Parent = source
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, WorldConfig.RIM_Y + 60 - y, 0)
	top.Parent = source
	local beam = Instance.new("Beam")
	beam.Attachment0 = bottom
	beam.Attachment1 = top
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = 90
	beam.Width1 = 20
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(POOL_LIGHT, colors.accent2)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.4, 0.88),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = source
end

-- Returns the folder of plot models, Plot1 to Plot6, with every floor sealed.
function WorldBuilder.build(): Folder
	local world = Instance.new("Folder")
	world.Name = "World"

	local shaft = Instance.new("Model")
	shaft.Name = "Shaft"
	shaft.Parent = world
	for layer = 1, WorldConfig.LAYER_COUNT do
		buildLayer(shaft, layer)
	end
	buildPrismThreads(shaft)
	buildRim(shaft)
	buildPool(shaft)

	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = world
	for plotIndex = 1, WorldConfig.PLOT_COUNT do
		local plot = Instance.new("Model")
		plot.Name = `Plot{plotIndex}`
		plot:SetAttribute("PlotIndex", plotIndex)
		plot.Parent = plots
		for floor = 1, WorldConfig.LAYER_COUNT do
			FloorBuilder.buildSealed(plot, plotIndex, floor)
		end
	end

	world.Parent = workspace
	return plots
end

return WorldBuilder
