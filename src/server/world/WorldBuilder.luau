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
local CORNER_WIDTH = WorldConfig.CORNER_WIDTH
local LEDGE_TAG = WorldConfig.LEDGE_TAG

type PadStep = { name: string, radius: number, top: number, color: Color3, material: Enum.Material?, solid: boolean? }
-- The pad on the Top Level, after the Lift pads' model (assets/source/kit2/scripts/player_pad.py), with its radii and in
-- gold where that is teal. Its discs from the outside in, each a little higher than the last: `radius` out of the whole
-- pad's, and `top` in studs over the deck. The face is what's stood on, and what's on it is too thin to feel.
local PAD_WIDTH = 14
-- Neon looks much brighter than its colour, so the glow is a deep purple here.
local PAD_FRAME = Color3.fromHex("#2b2140")
local PAD_EDGE = Color3.fromHex("#a8640c")
local PAD_GOLD = Color3.fromHex("#d99a12")
local PAD_GLOW = Color3.fromHex("#5c2ee0")
local PAD_ARROW = Color3.fromHex("#3a1a78")
local PAD_STEPS: { PadStep } = {
	{ name = "Rim", radius = 1, top = 0.26, color = PAD_FRAME, solid = true },
	{ name = "Edge", radius = 0.96, top = 0.4, color = PAD_EDGE },
	{ name = "Face", radius = 0.92, top = 0.5, color = PAD_GOLD, solid = true },
	{ name = "Ring", radius = 0.69, top = 0.54, color = PAD_GLOW, material = NEON },
	{ name = "Face", radius = 0.64, top = 0.58, color = PAD_GOLD },
	{ name = "Ring", radius = 0.33, top = 0.62, color = PAD_GLOW, material = NEON },
	{ name = "Boss", radius = 0.28, top = 0.66, color = PAD_FRAME },
}
-- Its two arrows point in at the middle. How far out their middles are, out of the pad's radius, and their sizes.
local PAD_ARROW_AT = 0.805
local PAD_ARROW_TOP = 0.6
local PAD_STEM = Vector2.new(0.85, 1)
local PAD_HEAD = Vector2.new(1.8, 0.95)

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
			face * CFrame.new(0, height / 2, WorldConfig.CORNER_DEPTH / 2),
			Vector3.new(CORNER_WIDTH, height, WorldConfig.CORNER_DEPTH),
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

-- An arrow lying on the Top Level's pad, pointing along the CFrame's look.
local function padArrow(parent: Instance, at: CFrame)
	local look = { name = "Arrow", color = PAD_ARROW }
	local thick = 0.2
	Shapes.block(
		parent,
		at * CFrame.new(0, PAD_ARROW_TOP - thick / 2, PAD_STEM.Y / 2),
		Vector3.new(PAD_STEM.X, thick, PAD_STEM.Y),
		look
	)
	-- The head is two flat wedges, back to back.
	for _, side in { -1, 1 } do
		local middle = at * CFrame.new(side * PAD_HEAD.X / 4, PAD_ARROW_TOP - thick / 2, -PAD_HEAD.Y / 2)
		local up, back = at.LookVector, at.RightVector * -side
		Shapes.wedge(
			parent,
			CFrame.fromMatrix(middle.Position, up:Cross(back), up, back),
			Vector3.new(thick, PAD_HEAD.Y, PAD_HEAD.X / 2),
			look
		)
	end
end

-- The pad on the Top Level. It rides whoever stands on it home, so it looks like the Lift pads, and someone with no plot
-- appears on it. The SpawnLocation holds all of it and isn't seen itself.
local function buildRimPad(parent: Instance)
	local at = CFrame.new(Boards.spawnX, WorldConfig.RIM_Y, Boards.spawnZ)
		* CFrame.Angles(0, math.rad(Boards.spawnYaw), 0)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "RimSpawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.CanTouch = false
	spawn.CanQuery = false
	spawn.CastShadow = false
	spawn.Transparency = 1
	-- Of the light that each client has rising from it (see PadGlow).
	spawn.Color = RIM_COLOR
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(PAD_WIDTH, 1, PAD_WIDTH)
	spawn.CFrame = at

	local foot = -spawn.Size.Y / 2
	for _, step in PAD_STEPS do
		local height = step.top - foot
		Shapes.cylinder(
			spawn,
			at * CFrame.new(0, foot + height / 2, 0),
			step.radius * PAD_WIDTH,
			height,
			{ name = step.name, color = step.color, material = step.material, solid = step.solid }
		)
	end
	for _, side in { 0, 1 } do
		-- One on each side of whoever has just appeared.
		local turn = at * CFrame.Angles(0, (side + 0.5) * math.pi, 0)
		padArrow(spawn, turn * CFrame.new(0, 0, PAD_ARROW_AT * PAD_WIDTH / 2))
	end
	Shapes.light(spawn, RIM_COLOR, 14, 0.25)
	spawn.Parent = parent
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

	buildRimPad(parent)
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
