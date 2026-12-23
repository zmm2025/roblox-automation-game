--!strict
-- Builds the shaft everyone shares (the corner pillars, the public ledges, the Top Level and the pool) and every plot's
-- sealed floors.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Boards = require(ReplicatedStorage.Shared.content.LeaderboardBoards)
local FloorBuilder = require(script.Parent.FloorBuilder)
local Kit = require(ReplicatedStorage.Shared.Kit)
local Shapes = require(script.Parent.Shapes)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local WorldBuilder = {}

local NEON = Enum.Material.Neon
local SLATE = Enum.Material.Slate
local SIDES = 6
local POOL_COLOR = Color3.fromHex("#0058d8")
-- The pool's rim, under the rock, and its rings from the outside in: darker towards the rim, so that it looks deep and
-- never like one flat sheet.
local POOL_RIM_COLOR = Color3.fromHex("#001c58")
local POOL_RING_STUDS = 34
local POOL_RINGS = {
	Color3.fromHex("#002a80"),
	Color3.fromHex("#003cae"),
	POOL_COLOR,
	Color3.fromHex("#0080e8"),
	Color3.fromHex("#00a0f0"),
	Color3.fromHex("#20c0ff"),
	Color3.fromHex("#80e8ff"),
}
local RIM_COLOR = Color3.fromHex("#ffb020")
local SLAB_DROP = 0.05

-- How much bigger the ledges' trim is than modelled, before it's stretched along them.
local TRIM_SCALE = Vector3.new(1, 2, 1.6)
-- The size of rock_wall_a and rock_wall_b.
local TILE = Vector2.new(24, 42)
local CORNER_WIDTH = 34
local LEDGE_TAG = WorldConfig.LEDGE_TAG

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

-- A flat hexagonal ring with a rocky, glowing inner edge. Neighbouring sides overlap at the corners, so alternate ones sit a
-- hair lower to stop the overlap flickering. A layer's public ledge is tagged with its layer, so each client can let its
-- player fall through the ones they haven't opened.
local function buildRing(
	parent: Instance,
	y: number,
	outer: number,
	thickness: number,
	color: Color3,
	rock: Color3,
	glow: Color3,
	shadow: boolean,
	layer: number?
)
	local inner = WorldConfig.LEDGE_APOTHEM
	for side = 1, SIDES do
		local top = y - (side % 2) * SLAB_DROP
		local block = Shapes.block(
			parent,
			around(side - 1, (inner + outer) / 2, top - thickness / 2),
			Vector3.new(sideLength(outer), thickness, outer - inner),
			{ name = "Ledge", color = color, material = SLATE, solid = true, shadow = shadow }
		)
		if layer then
			block:SetAttribute("Layer", layer)
			CollectionService:AddTag(block, LEDGE_TAG)
		end
		Kit.place(parent, "ledge_trim", around(side - 1, inner, y - 2.3), {
			name = "Ledge",
			scale = Vector3.new(sideLength(inner) / 4, 1, 1) * TRIM_SCALE,
			tint = rock,
			glow = glow,
		})
	end
end

-- A piece of rock wall, filling a face. The frame is at the bottom of it, and the size's depth is how many times deeper
-- than modelled it is.
local function rockWall(parent: Instance, frame: CFrame, size: Vector3, model: string, tint: Color3, solid: boolean?)
	Kit.place(parent, model, frame, {
		name = "Rock",
		scale = Vector3.new(size.X / TILE.X, size.Y / TILE.Y, size.Z),
		tint = tint,
		solid = solid,
	})
end

local function buildLayer(parent: Instance, layer: number)
	local colors = Kit.colors(layer)
	local y = WorldConfig.floorY(layer)
	local height = WorldConfig.FLOOR_HEIGHT

	buildRing(parent, y - 0.2, WorldConfig.SHAFT_APOTHEM, 2, colors.wall, Kit.rock(layer, 1), colors.glow, false, layer)

	for index = 1, SIDES do
		local face = corner(index, WorldConfig.CORNER_APOTHEM, y - WorldConfig.SLAB_THICKNESS)
		Shapes.block(
			parent,
			face * CFrame.new(0, height / 2, 4),
			Vector3.new(CORNER_WIDTH, height, 8),
			{ name = "Pillar", color = colors.rock, material = SLATE, solid = true }
		)
		-- Some of them upside down, so that the corners' cracks don't repeat all the way down the shaft.
		local upended = (index * 5 + layer * 3) % 4 < 2
		rockWall(
			parent,
			if upended then face * CFrame.new(0, height, 0) * CFrame.Angles(0, 0, math.pi) else face,
			Vector3.new(CORNER_WIDTH, height, 1.4),
			if (index + layer) % 2 == 0 then "rock_wall_a" else "rock_wall_b",
			Kit.rock(layer, 0.6)
		)
		-- A vein of light running down the whole shaft, changing colour with the layers. It ends at the lowest floor.
		local ends = if layer == WorldConfig.LAYER_COUNT then WorldConfig.SLAB_THICKNESS else 0
		Shapes.block(
			parent,
			face * CFrame.new(0, (height + ends) / 2, -4.5),
			Vector3.new(2.4, height - ends, 4),
			{ name = "Vein", color = colors.glow, material = NEON }
		)
	end
end

-- Beams of light strung from corner to corner of the third layer.
local function buildPrismBeams(parent: Instance)
	local colors = Kit.colors(3)
	for index = 1, SIDES do
		for i, color in { colors.accent, colors.glow } do
			local y = WorldConfig.floorY(3) + 31 + i * 3
			local from = corner(index, 120, y).Position
			local to = corner(index + 1, 120, y).Position
			Shapes.block(
				parent,
				CFrame.lookAt((from + to) / 2, to),
				Vector3.new(0.6, 0.6, (to - from).Magnitude),
				{ name = "PrismBeam", color = color, material = NEON }
			)
		end
	end
end

-- Both dark panels end 0.78 studs forward of the pivot. Leave the Front faces clear of the paint.
local function panel(board: Model, at: CFrame, name: string, y: number, width: number, height: number)
	local face = Instance.new("Part")
	face.Name = name
	face.Anchored = true
	face.CanCollide = false
	face.CanQuery = false
	face.CanTouch = false
	face.CastShadow = false
	face.Transparency = 1
	face.Size = Vector3.new(width, height, 0.02)
	face.CFrame = at * CFrame.new(0, y, -0.8)
	face.Parent = board
end

local function buildBoards(parent: Instance)
	for _, stand in Boards.stands do
		local x, z = Boards.position(stand.angle)
		local at = CFrame.new(x, WorldConfig.RIM_Y - SLAB_DROP, z) * CFrame.Angles(0, math.rad(stand.angle), 0)
		local board = Instance.new("Model")
		board.Name = stand.name
		board.WorldPivot = at
		local color = Color3.fromHex(stand.color)
		Kit.place(board, "board", at, { solid = true, shadow = true, tint = color, glow = color })
		Kit.place(board, stand.badge, at * CFrame.new(0, Boards.badgeY, 0), { name = "Badge", shadow = true })
		panel(board, at, "Screen", 4.96, 7, 8)
		panel(board, at, "Header", 9.96, 6.6, 1.44)
		board.Parent = parent
	end
end

local function buildRim(parent: Instance)
	local colors = Kit.colors(1)
	local y = WorldConfig.RIM_Y
	-- The deck reaches far enough back to roof floor 1 over.
	buildRing(parent, y, 232, WorldConfig.SLAB_THICKNESS, colors.wall, colors.rock, RIM_COLOR, true)

	local random = Random.new(7)
	for half = 1, SIDES * 2 do
		local frame = around(half / 2, 216, y - 4) * CFrame.Angles(math.rad(random:NextNumber(4, 10)), 0, 0)
		rockWall(
			parent,
			frame,
			Vector3.new(132, random:NextNumber(48, 84), 5),
			if half % 2 == 0 then "rock_wall_a" else "rock_wall_b",
			Kit.rock(1, random:NextNumber(0.3, 0.8)),
			true
		)
	end
	for index = 1, SIDES do
		-- Glowing lines set into the deck.
		Shapes.block(
			parent,
			around(index, 150, y),
			Vector3.new(sideLength(150), 0.4, 1.6),
			{ name = "DeckGlow", color = colors.accent, material = NEON }
		)
		Shapes.block(
			parent,
			corner(index, 165, y),
			Vector3.new(1.6, 0.5, 80),
			{ name = "DeckGlow", color = colors.accent, material = NEON }
		)

		Kit.place(
			parent,
			"sunstone_cluster_l",
			corner(index, 182, y) * CFrame.Angles(0, random:NextNumber(-0.5, 0.5), 0),
			{ name = "Sunstone", scale = Vector3.one * random:NextNumber(2, 2.6) }
		)
		local cluster = Kit.place(
			parent,
			"sunstone_cluster_m",
			corner(index, 126, y) * CFrame.Angles(0, random:NextNumber(-0.5, 0.5), 0),
			{ name = "Sunstone", scale = Vector3.one * 1.3 }
		)
		Shapes.light(cluster.SunstoneGlow, colors.glow, 30, 1)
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
	spawn.CFrame = CFrame.new(Boards.spawnX, y, Boards.spawnZ) * CFrame.Angles(0, math.rad(Boards.spawnYaw), 0)
	spawn.Parent = parent
	buildBoards(parent)
end

local function buildPool(parent: Instance)
	local colors = Kit.colors(WorldConfig.LAYER_COUNT)
	local y = WorldConfig.POOL_Y
	-- Wider than the shaft, so the drills hanging over it are clear of the rock.
	local apothem = WorldConfig.SHAFT_APOTHEM + 20
	local wallTop = WorldConfig.floorY(WorldConfig.LAYER_COUNT) - 1
	for side = 1, SIDES do
		rockWall(
			parent,
			around(side - 1, apothem, y - 6),
			Vector3.new(sideLength(apothem), wallTop - y + 6, 3),
			if side % 2 == 0 then "rock_wall_a" else "rock_wall_b",
			colors.wall,
			true
		)
	end
	-- Three crossed blocks make a hexagon.
	for side = 1, SIDES / 2 do
		Shapes.block(
			parent,
			around(side - 1, 0, y - 6),
			Vector3.new(sideLength(apothem), 12, apothem * 2),
			{ name = "Pool", color = POOL_RIM_COLOR, material = NEON, solid = true }
		)
	end
	for i, color in POOL_RINGS do
		local diameter = 20 + (#POOL_RINGS + 1 - i) * POOL_RING_STUDS
		local ripple = Shapes.cylinder(
			parent,
			CFrame.new(0, y + i * 0.1, 0),
			diameter,
			1,
			{ name = "PoolRing", color = color, material = NEON }
		)
		if i == #POOL_RINGS then
			CollectionService:AddTag(ripple, "WorldPulse")
		end
	end

	local source = Shapes.block(
		parent,
		CFrame.new(0, y + 1, 0),
		Vector3.new(110, 1, 110),
		{ name = "Geyser", color = POOL_COLOR, transparency = 1 }
	)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(Color3.new(1, 1, 1), POOL_COLOR)
	bubbles.LightEmission = 1
	bubbles.Size = NumberSequence.new(5, 0)
	bubbles.Lifetime = NumberRange.new(4, 9)
	bubbles.Speed = NumberRange.new(16, 40)
	bubbles.SpreadAngle = Vector2.new(6, 6)
	bubbles.Rate = 40
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Parent = source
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
	buildPrismBeams(shaft)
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
