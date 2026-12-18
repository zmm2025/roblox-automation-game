--!strict
-- What the caves are dressed with, and where. Plain numbers, so it also runs outside Roblox, and the same for everyone.
--
-- Offsets are in a plot's own axes, from a floor's north-west corner: x 0 to 96 is west to east and z 0 to 96 is the
-- back wall to the shaft. Players can build on all of that, so everything here stands outside it, in the gallery
-- between the build grid and the rock.
--
-- Each layer is dressed its own way, so that it can be told apart from the others at a glance, even without its
-- colours: the old mine of layer 1 with its timber frames and lanterns, the hollow of layer 2 with its vines and
-- climbing fungus, the crystal rift of layer 3 with crystals hanging from the roof, the basalt furnace of layer 4, the
-- ribbed vault of layer 5 with storm clouds under its roof, and the floating rocks and turning rings of layer 6.

local WorldConfig = require("./WorldConfig")

export type Piece = {
	model: string,
	x: number,
	y: number,
	z: number,
	-- Turns it anticlockwise from above. At 0 its front is north.
	yaw: number,
	scaleX: number,
	scaleY: number,
	scaleZ: number,
	-- How light its rock is, from 0 to 1.
	shade: number,
	-- Too small to be worth drawing from another plot.
	near: boolean?,
	-- What its light shines in, and how far.
	light: "glow" | "lantern" | nil,
	range: number?,
	-- Leans it back about its own left-to-right axis after turning it, in radians.
	tilt: number?,
	-- Hangs it upside down, from y.
	flip: boolean?,
	-- Turns it about its own up axis, in radians per second.
	spin: number?,
	-- Floats it up and down this many studs.
	bob: number?,
}

-- A plain shape laid on a floor's gallery, outside the build grid: the walkway's boards, moss, a crack of light and so
-- on. `color` is one of the layer's colours or "#rrggbb", and `material` an Enum.Material name.
export type Trim = {
	shape: "block" | "ball" | "cylinder",
	x: number,
	y: number,
	z: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	yaw: number,
	color: string,
	material: string,
	transparency: number?,
	-- Pulses with the world's glow.
	pulse: boolean?,
}

type Heroes = {
	large: string,
	medium: string,
	small: string,
	largeScale: number,
	-- How far each reaches from its middle: the large one's front, and any side of the others.
	largeFront: number,
	mediumReach: number,
	smallReach: number,
}

type Side = "back" | "west" | "east"

local Scenery = {}

local SIZE = WorldConfig.FLOOR_SIZE
local NORTH, SOUTH, EAST, WEST = 0, math.pi, -math.pi / 2, math.pi / 2

-- From the build grid to the rock walls.
Scenery.GALLERY = 16
-- How far out from the build grid the rock walls' faces are, about: the rock sticks out to here in places.
Scenery.WALL_FACE = Scenery.GALLERY - 5
-- From a floor's surface to the rock above.
Scenery.CEILING = WorldConfig.FLOOR_HEIGHT - WorldConfig.SLAB_THICKNESS

local GALLERY = Scenery.GALLERY
local CEILING = Scenery.CEILING
-- How far south the side walls go, to behind the shaft's corner pillars.
local WALL_END = 90
-- How far out from the walls the rock sticks, about.
local RELIEF = 3.5
-- Where the rock is, for things that stand against it or hang over it.
local ROCK = GALLERY - RELIEF
-- The size of rock_wall_a and rock_wall_b.
local TILE_WIDTH, TILE_HEIGHT = 24, 42
local WALL_DEPTH = 1.7
-- Where the rock over a sealed floor is.
local SEAL_Z = 89

-- The props of each layer.
local HEROES: { Heroes } = {
	{
		large = "sunstone_cluster_l",
		medium = "sunstone_cluster_m",
		small = "sunstone_cluster_s",
		largeScale = 1.35,
		largeFront = 6.5,
		mediumReach = 5.4,
		smallReach = 2.8,
	},
	{
		large = "glowcap_l",
		medium = "glowcap_m",
		small = "glowcap_s",
		largeScale = 1.2,
		largeFront = 7.9,
		mediumReach = 5.6,
		smallReach = 2.8,
	},
	{
		large = "prism_spire_l",
		medium = "prism_spire_m",
		small = "prism_spire_s",
		largeScale = 1.35,
		largeFront = 4.1,
		mediumReach = 4.1,
		smallReach = 2,
	},
	{
		large = "magma_falls_l",
		medium = "magma_falls_m",
		small = "magma_falls_s",
		largeScale = 1.25,
		largeFront = 7.2,
		mediumReach = 5.1,
		smallReach = 2.8,
	},
	{
		large = "storm_rod_l",
		medium = "storm_rod_m",
		small = "storm_rod_s",
		largeScale = 1.25,
		largeFront = 4,
		mediumReach = 3.8,
		smallReach = 2,
	},
	{
		large = "star_shards_l",
		medium = "star_shards_m",
		small = "star_shards_s",
		largeScale = 1.2,
		largeFront = 4.6,
		mediumReach = 4.9,
		smallReach = 2.7,
	},
}
Scenery.HEROES = HEROES

-- Random numbers that come out the same everywhere.
local function randomOf(seed: number): (low: number, high: number) -> number
	local state = seed * 7919 + 104729
	return function(low, high)
		state = state * 16807 % 2147483647
		return low + (high - low) * (state / 2147483647)
	end
end

local function piece(model: string, x: number, y: number, z: number, yaw: number, scale: number): Piece
	return {
		model = model,
		x = x,
		y = y,
		z = z,
		yaw = yaw,
		scaleX = scale,
		scaleY = scale,
		scaleZ = scale,
		shade = 0.5,
	}
end

-- A row of rock wall pieces, from one point to another, facing `yaw`.
local function rockRow(
	list: { Piece },
	from: { x: number, z: number },
	to: { x: number, z: number },
	count: number,
	yaw: number,
	random: (low: number, high: number) -> number
)
	local length = math.sqrt((to.x - from.x) ^ 2 + (to.z - from.z) ^ 2)
	local start = math.floor(random(0, 2))
	for i = 1, count do
		local along = (i - 0.5) / count
		local tile = piece(
			if (i + start) % 2 == 0 then "rock_wall_a" else "rock_wall_b",
			from.x + (to.x - from.x) * along,
			0,
			from.z + (to.z - from.z) * along,
			yaw,
			1
		)
		tile.scaleX = length / count / TILE_WIDTH
		tile.scaleY = CEILING / TILE_HEIGHT
		tile.scaleZ = WALL_DEPTH
		tile.shade = random(0.35, 0.65)
		table.insert(list, tile)
	end
end

local function seedOf(plotIndex: number, floor: number): number
	return plotIndex * 100 + floor
end

-- The rock walls of an open floor. Solid.
function Scenery.walls(plotIndex: number, floor: number): { Piece }
	local random = randomOf(seedOf(plotIndex, floor))
	local west, east, back = -GALLERY, SIZE + GALLERY, -GALLERY
	local list: { Piece } = {}
	rockRow(list, { x = west, z = back }, { x = east, z = back }, 3, SOUTH, random)
	rockRow(list, { x = west, z = back }, { x = west, z = WALL_END }, 2, EAST, random)
	rockRow(list, { x = east, z = back }, { x = east, z = WALL_END }, 2, WEST, random)
	return list
end

-- The rock over the front of a sealed floor. Solid.
function Scenery.seal(plotIndex: number, floor: number): { Piece }
	local list: { Piece } = {}
	rockRow(
		list,
		{ x = -GALLERY - 2, z = SEAL_Z },
		{ x = SIZE + GALLERY + 2, z = SEAL_Z },
		3,
		SOUTH,
		randomOf(seedOf(plotIndex, floor))
	)
	return list
end

-- Where a point `along` a wall and `out` from the build grid is, and which way faces the grid from there. Along runs
-- left to right as seen from inside, and the side walls run from the back to the shaft.
local function onWall(side: Side, along: number, out: number): (number, number, number)
	if side == "back" then
		return along, -out, SOUTH
	elseif side == "west" then
		return -out, along, EAST
	end
	return SIZE + out, along, WEST
end

-- The lists that dress one floor, and the helpers that add to them.
type Dresser = {
	list: { Piece },
	random: (low: number, high: number) -> number,
	add: (model: string, x: number, y: number, z: number, yaw: number, scale: number) -> Piece,
	on: (side: Side, model: string, along: number, out: number, y: number, yaw: number, scale: number) -> Piece,
}

local function dresser(plotIndex: number, floor: number): Dresser
	local random = randomOf(seedOf(plotIndex, floor))
	local list: { Piece } = {}
	local function add(model: string, x: number, y: number, z: number, yaw: number, scale: number): Piece
		local one = piece(model, x, y, z, yaw, scale)
		one.shade = random(0.3, 0.7)
		table.insert(list, one)
		return one
	end
	local function on(side: Side, model: string, along: number, out: number, y: number, yaw: number, scale: number)
		local x, z, facing = onWall(side, along, out)
		return add(model, x, y, z, facing + yaw, scale)
	end
	return { list = list, random = random, add = add, on = on }
end

-- The rock pillars at both sides of the opening, and, unless `open`, where the walls meet.
local function pillars(d: Dresser, corners: boolean)
	for _, x in { -8.2, SIZE + 8.2 } do
		local side = d.add("rock_pillar", x, 0, 88, d.random(0, 6), 1)
		side.scaleX, side.scaleZ = 1.5, 1.5
	end
	if corners then
		for _, x in { -GALLERY + 3.5, SIZE + GALLERY - 3.5 } do
			local corner = d.add("rock_pillar", x, 0, -GALLERY + 3.5, d.random(0, 6), 1)
			corner.scaleX, corner.scaleZ = 1.7, 1.7
			corner.near = true
		end
	end
end

-- The layer's own props, biggest first: a large one at the back, and smaller ones round the walls. `skip` leaves out
-- the medium one on the back wall, where a layer has something bigger.
local function heroes(d: Dresser, floor: number, skip: boolean?)
	local kind = HEROES[floor]
	local spin = d.random(-0.5, 0.5)
	local function out(reach: number, scale: number): number
		return reach * scale + 0.5
	end
	local scale = kind.largeScale
	local large = d.on("back", kind.large, d.random(17, 22), kind.largeFront * scale + 0.5, 0, 0, scale)
	large.light, large.range = "glow", 48
	local medium = d.random(72, 80)
	if not skip then
		d.on("back", kind.medium, medium, out(kind.mediumReach, 1.5), 0, spin, 1.5).near = true
	end
	d.on("west", kind.medium, d.random(20, 30), out(kind.mediumReach, 1.4), 0, -spin, 1.4).near = true
	d.on("east", kind.medium, d.random(34, 46), out(kind.mediumReach, 1.6), 0, spin, 1.6).near = true
	d.on("back", kind.small, 44, out(kind.smallReach, 1.6), 0, spin * 2, 1.6).near = true
	d.on("east", kind.small, d.random(60, 68), out(kind.smallReach, 2), 0, -spin * 2, 2).near = true
	d.on("west", kind.small, d.random(58, 66), out(kind.smallReach, 1.8), 0, spin * 2, 1.8).near = true
end

local function rubble(d: Dresser, count: number)
	local spots: { { any } } = {
		{ "back", "boulder_c", SIZE + 3, 8.6, 1.25 },
		{ "back", "boulder_a", 28, 4, 1.6 },
		{ "west", "boulder_b", d.random(44, 50), 5.2, 1.2 },
		{ "east", "boulder_b", d.random(10, 16), 5.6, 1.3 },
	}
	for i = 1, count do
		local spot = spots[i]
		d.on(spot[1], spot[2], spot[3], spot[4], 0, d.random(0, 6), spot[5]).near = true
	end
end

-- Stalactites along the tops of the walls, with their flat tops in the rock.
local function stalactites(d: Dresser)
	local top = CEILING + 1.2
	d.on("back", "stalactites", d.random(4, 14), 8.5, top, 0, 1.9).near = true
	d.on("back", "stalactites", d.random(52, 64), 8.5, top, math.pi, 2.1).near = true
	d.on("west", "stalactites", d.random(26, 40), 8.5, top, 0, 1.8).near = true
	d.on("east", "stalactites", d.random(54, 66), 8.5, top, math.pi, 2).near = true
end

-- Layer 1, the old mine: timber frames across the walkway along the walls, each with a lantern under it, so the
-- lanterns hang from something you can see from across the shaft.
local FRAME_OUT = 6.6
local FRAME_SCALE = 0.85
local LANTERN_SCALE = 1.4
-- From the lintel's middle to its side, where a lantern's bracket goes.
local LINTEL_SIDE = 0.85

local function mine(d: Dresser, floor: number)
	pillars(d, true)
	heroes(d, floor)
	-- The top of the lintel, which the lantern's bracket is flush with.
	local lintel = 14.1 * FRAME_SCALE
	local frames: { { any } } =
		{ { "back", 34 }, { "back", 58 }, { "west", 40 }, { "east", 22 }, { "west", 76 }, { "east", 82 } }
	for _, spot in frames do
		local side, along: number = spot[1], spot[2]
		local frame = d.on(side, "mine_frame", along, FRAME_OUT, 0, math.pi / 2, FRAME_SCALE)
		frame.near = along > 70
		-- The lantern faces along the wall, with its bracket on the side of the lintel.
		local x, z, facing = onWall(side, along, FRAME_OUT)
		local yaw = facing - math.pi / 2
		local lookX, lookZ = -math.sin(yaw), -math.cos(yaw)
		local lantern = d.add(
			"shaft_lantern",
			x - lookX * LINTEL_SIDE,
			lintel - 1.26 * LANTERN_SCALE,
			z - lookZ * LINTEL_SIDE,
			yaw,
			LANTERN_SCALE
		)
		lantern.near = true
		lantern.light, lantern.range = "lantern", 34
	end
	rubble(d, 4)
	stalactites(d)
end

-- Layer 2, the hollow: a curtain of vines hanging from the roof, and huge shelf fungus climbing the back wall.
local function hollow(d: Dresser, floor: number)
	pillars(d, true)
	heroes(d, floor)
	for i, at in { { 52, 6 }, { 60, 13 }, { 50, 20 }, { 59, 27 }, { 51, 33 } } do
		local shelf = d.on("back", "glowcap_shelf", at[1], ROCK, at[2], 0, 3.3 - i * 0.22)
		shelf.near = i > 3
	end
	local vines: { { any } } = {
		{ "back", 2, false },
		{ "back", 36, false },
		{ "back", 70, false },
		{ "back", 90, false },
		{ "west", 12, true },
		{ "west", 40, true },
		{ "west", 72, true },
		{ "east", 18, true },
		{ "east", 52, true },
		{ "east", 80, true },
	}
	for _, spot in vines do
		local vine = d.on(spot[1], "hanging_vines", spot[2], 5, CEILING + 0.5, d.random(-0.6, 0.6), 1.15)
		vine.near = spot[3]
		if not spot[3] then
			vine.light, vine.range = "glow", 26
		end
	end
	rubble(d, 2)
end

-- Layer 3, the rift: a crystal arch at the back, and crystals hanging from the roof instead of stalactites.
local function rift(d: Dresser, floor: number)
	pillars(d, true)
	heroes(d, floor, true)
	local arch = d.on("back", "prism_arch", 50, 7, 0, 0, 1.6)
	arch.light, arch.range = "glow", 40
	local crystals: { { any } } = { { "back", "prism_spire_l", 82, 1 }, { "back", "prism_spire_m", 8, 1.5 } }
	for _, spot in crystals do
		d.on(spot[1], spot[2], spot[3], 8.5, CEILING + 0.6, d.random(-0.5, 0.5), spot[4]).flip = true
	end
	local smaller: { { any } } = { { "west", 34 }, { "west", 72 }, { "east", 26 }, { "east", 64 } }
	for _, spot in smaller do
		local hanging = d.on(spot[1], "prism_spire_m", spot[2], 6, CEILING + 0.6, d.random(-0.5, 0.5), 1.4)
		hanging.flip = true
		hanging.near = true
	end
	rubble(d, 2)
end

-- Layer 4, the furnace: stepped columns of basalt with lava at their feet, beside the lava falls.
local function furnace(d: Dresser, floor: number)
	pillars(d, true)
	heroes(d, floor, true)
	local columns = d.on("back", "basalt_columns", 62, 8, 0, 0, 1.3)
	columns.light, columns.range = "glow", 40
	d.on("west", "basalt_columns", 80, 7.5, 0, 0.3, 0.85).near = true
	d.on("east", "basalt_columns", 14, 7.5, 0, -0.3, 0.95).near = true
	rubble(d, 3)
end

-- Layer 5, the vault: machined ribs up the walls and over to the roof, with storm clouds hanging between them.
local RIB_OUT = 12.4
local RIB_SCALE = 0.9

local function vault(d: Dresser, floor: number)
	pillars(d, false)
	heroes(d, floor, true)
	local ribs: { { any } } = {
		{ "back", 4 },
		{ "back", 36 },
		{ "back", 60 },
		{ "back", 92 },
		{ "west", 10 },
		{ "west", 46 },
		{ "west", 84 },
		{ "east", 10 },
		{ "east", 54 },
		{ "east", 84 },
	}
	for _, spot in ribs do
		local rib = d.on(spot[1], "vault_rib", spot[2], RIB_OUT, 0, 0, RIB_SCALE)
		rib.scaleY = CEILING / 42
		rib.near = spot[1] ~= "back"
	end
	local clouds: { { any } } =
		{ { "back", 48, false }, { "back", 76, true }, { "west", 32, true }, { "east", 66, true } }
	for _, spot in clouds do
		local scale = 0.85
		local cloud = d.on(spot[1], "storm_cloud", spot[2], 7, CEILING + 0.6, d.random(-0.3, 0.3), scale)
		cloud.near = spot[3]
		local bolt = d.on(spot[1], "storm_bolt", spot[2] + 1.5, 7, CEILING + 0.6 - 5 * scale, 0, 1)
		bolt.near = true
		bolt.light, bolt.range = "glow", 30
	end
end

-- Layer 6, the star core: rocks floating in the air, and rings of light turning round a star at the back.
local function core(d: Dresser, floor: number)
	pillars(d, false)
	heroes(d, floor, true)
	local star = d.on("back", "star_shards_m", 66, 7.5, 0, 0, 1.4)
	star.light, star.range = "glow", 40
	-- The star of star_shards_m is this high over its foot, as modelled.
	local middle = 6.14 * 1.4
	for i, lean in { 0.55, -0.45 } do
		local ring = d.on("back", "star_ring", 66, 7.5, middle, i * 1.1, 0.62)
		ring.tilt = lean
		ring.spin = if i == 1 then 0.5 else -0.35
	end
	local floating: { { any } } = {
		{ "back", "boulder_b", 30, 6, 20, 1.3 },
		{ "back", "boulder_a", 88, 5, 26, 2 },
		{ "back", "boulder_b", 44, 7, 31, 0.9 },
		{ "west", "boulder_b", 40, 6, 17, 1.1 },
		{ "west", "boulder_a", 74, 5, 24, 1.8 },
		{ "east", "boulder_b", 26, 6, 22, 1.2 },
		{ "east", "boulder_a", 76, 5, 15, 1.6 },
	}
	for i, spot in floating do
		local rock = d.on(spot[1], spot[2], spot[3], spot[4], spot[5], d.random(0, 6), spot[6])
		rock.bob = 0.8 + (i % 3) * 0.4
		rock.near = spot[1] ~= "back"
	end
end

local DRESS = { mine, hollow, rift, furnace, vault, core }

-- What stands on an open floor's gallery and hangs over it.
function Scenery.props(plotIndex: number, floor: number): { Piece }
	local d = dresser(plotIndex, floor)
	DRESS[floor](d, floor)
	-- Every other floor is the other way round, so neighbours don't look alike.
	if (plotIndex + floor) % 2 == 1 then
		for _, one in d.list do
			one.x = SIZE - one.x
			one.yaw = -one.yaw
		end
	end
	return d.list
end

-- The floor of the gallery: its middle line, out from the build grid, along each wall.
local WALK_OUT = 5.5
local WALK_WIDTH = 7
local BACK_FROM, BACK_TO = -WALK_OUT - WALK_WIDTH / 2, SIZE + WALK_OUT + WALK_WIDTH / 2
local SIDE_FROM, SIDE_TO = -WALK_OUT + WALK_WIDTH / 2, WALL_END

local function block(x: number, y: number, z: number, sizeX: number, sizeY: number, sizeZ: number, look: any): Trim
	return {
		shape = "block",
		x = x,
		y = y,
		z = z,
		sizeX = sizeX,
		sizeY = sizeY,
		sizeZ = sizeZ,
		yaw = 0,
		color = look.color,
		material = look.material or "SmoothPlastic",
		transparency = look.transparency,
		pulse = look.pulse,
	}
end

-- A strip along each of the three walls, `out` from the build grid and `width` across, its top `top` over the floor.
-- The side strips sit a hair higher, so they don't flicker where they cross the back one.
local function strips(list: { Trim }, out: number, width: number, top: number, look: any)
	local thick = 0.2
	table.insert(list, block(SIZE / 2, top - thick / 2, -out, BACK_TO - BACK_FROM, thick, width, look))
	for _, x in { -out, SIZE + out } do
		local length = SIDE_TO - SIDE_FROM
		table.insert(list, block(x, top + 0.02 - thick / 2, (SIDE_FROM + SIDE_TO) / 2, width, thick, length, look))
	end
end

-- Points along the gallery, `out` from the build grid, about `step` studs apart, from the front of the west wall round
-- to the front of the east one: x and z. They turn the corners outside the grid.
local function along(out: number, step: number, random: (number, number) -> number): { { number } }
	local points = {}
	local function line(fromX: number, fromZ: number, toX: number, toZ: number, last: boolean)
		local length = math.sqrt((toX - fromX) ^ 2 + (toZ - fromZ) ^ 2)
		local count = math.max(math.round(length / step), 1)
		for i = 0, if last then count else count - 1 do
			local t = i / count
			-- Wobbles along the way, but not at the corners.
			local wobble = if i == 0 or i == count then 0 else random(-1, 1)
			local x, z = fromX + (toX - fromX) * t, fromZ + (toZ - fromZ) * t
			if fromX == toX then
				z += wobble
			else
				x += wobble
			end
			table.insert(points, { x, z })
		end
	end
	line(-out, SIDE_TO - step / 2, -out, -out, false)
	line(-out, -out, SIZE + out, -out, false)
	line(SIZE + out, -out, SIZE + out, SIDE_TO - step / 2, true)
	return points
end

-- What is laid on an open floor's gallery: a walkway of boards in the mine, moss in the hollow, a crack of light along
-- the rift, a channel of lava in the furnace, steel deck plates with a hazard line in the vault, and stars in the core.
-- None of it is solid; it's no higher than a fifth of a stud.
function Scenery.trim(plotIndex: number, floor: number): { Trim }
	local random = randomOf(seedOf(plotIndex, floor) + 50)
	local list: { Trim } = {}
	if floor == 1 then
		strips(list, WALK_OUT, WALK_WIDTH, 0.14, { color = "#9a5a34", material = "WoodPlanks" })
		for _, offset in { -1.6, 1.6 } do
			strips(list, WALK_OUT + offset, 0.35, 0.3, { color = "#ffbf32", material = "Metal" })
		end
	elseif floor == 2 then
		for _, point in along(5, 13, random) do
			local size = random(3, 6)
			table.insert(list, {
				shape = "cylinder",
				x = point[1] + random(-1.5, 1.5),
				y = 0.06,
				z = point[2],
				sizeX = size,
				sizeY = 0.16,
				sizeZ = size,
				yaw = 0,
				color = "glow",
				material = "Neon",
				transparency = 0.45,
			})
		end
	elseif floor == 3 then
		-- A crack of light that zigzags along the gallery.
		local points = along(4, 9, random)
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local swing = if i % 2 == 0 then 1.4 else -1.4
			local ax, az = a[1], a[2]
			local bx, bz = b[1], b[2]
			-- Off its line to one side and then the other, across the way it runs.
			local dx, dz = bx - ax, bz - az
			local length = math.sqrt(dx * dx + dz * dz)
			if length > 0 then
				local sideX, sideZ = -dz / length * swing, dx / length * swing
				local crack = block((ax + bx) / 2 + sideX, 0.06, (az + bz) / 2 + sideZ, 0.7, 0.14, length + 0.7, {
					color = "accent",
					material = "Neon",
				})
				crack.yaw = math.atan2(-dx, -dz)
				table.insert(list, crack)
			end
		end
	elseif floor == 4 then
		strips(list, ROCK - 4.2, 1.6, 0.16, { color = "#2b1a2a", material = "Basalt" })
		strips(list, ROCK - 2.2, 2.6, 0.1, { color = "glow", material = "Neon", pulse = true })
	elseif floor == 5 then
		strips(list, WALK_OUT, WALK_WIDTH, 0.14, { color = "#596686", material = "DiamondPlate" })
		strips(list, 0.9, 0.5, 0.16, { color = "glow", material = "Neon" })
	elseif floor == 6 then
		for _, point in along(5, 7, random) do
			local size = random(0.5, 1.2)
			table.insert(list, {
				shape = "ball",
				x = point[1] + random(-3, 3),
				-- Sunk, so only a glowing dome shows.
				y = 0.3 - size / 2,
				z = point[2] + random(-2, 2),
				sizeX = size,
				sizeY = size,
				sizeZ = size,
				yaw = 0,
				color = if random(0, 1) < 0.5 then "accent" else "glow",
				material = "Neon",
			})
		end
	end
	if (plotIndex + floor) % 2 == 1 then
		for _, one in list do
			one.x = SIZE - one.x
			one.yaw = -one.yaw
		end
	end
	return list
end

-- What grows out of one of the shaft's corner pillars in a layer. These are in the corner's own axes instead: x to the
-- right looking at the shaft, y up from the layer's floor and z back into the rock.
function Scenery.corner(layer: number, index: number): { Piece }
	local random = randomOf(9000 + index * 10 + layer)
	local side = if (index + layer) % 2 == 0 then 1 else -1
	local list = {}
	local ledge = piece("boulder_c", side * 5, 14, -1, random(0, 6), 1.5)
	table.insert(list, ledge)
	if layer == 6 then
		ledge.bob = 1
	end
	table.insert(list, piece(HEROES[layer].medium, side * 5, 19.7, -3, NORTH + random(-0.4, 0.4), 1.5))
	local top = CEILING + 0.5
	if layer == 2 then
		table.insert(list, piece("hanging_vines", -side * 6, top, -3, random(-0.5, 0.5), 1))
	elseif layer == 3 then
		local hanging = piece("prism_spire_l", -side * 6, top, -4, random(-0.5, 0.5), 0.8)
		hanging.flip = true
		table.insert(list, hanging)
	elseif layer == 4 then
		table.insert(list, piece("basalt_columns", -side * 7, 10, -3, random(-0.4, 0.4), 0.6))
	elseif layer == 5 then
		table.insert(list, piece("storm_cloud", -side * 5, top, -3, random(-0.3, 0.3), 0.7))
		table.insert(list, piece("storm_bolt", -side * 4, top - 3.6, -3, 0, 0.9))
	elseif layer == 6 then
		local ring = piece("star_ring", side * 5, 19.7 + 6.4, -3, 0, 0.5)
		ring.tilt, ring.spin = 0.5, 0.4
		table.insert(list, ring)
	end
	return list
end

return Scenery
