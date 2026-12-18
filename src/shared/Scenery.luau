--!strict
-- What the caves are dressed with, and where. Plain numbers, so it also runs outside Roblox, and the same for everyone.
--
-- Offsets are in a plot's own axes, from a floor's north-west corner: x 0 to 96 is west to east and z 0 to 96 is the
-- back wall to the shaft. Players can build on all of that, so everything here stands outside it, in the gallery
-- between the build grid and the rock.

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

-- How high a lantern's hook is over the floor. The lantern hangs about 7 studs under it.
local LANTERN_Y = 12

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

-- What stands on an open floor's gallery and hangs over it.
function Scenery.props(plotIndex: number, floor: number): { Piece }
	local random = randomOf(seedOf(plotIndex, floor))
	local list: { Piece } = {}

	local function add(model: string, x: number, y: number, z: number, yaw: number, scale: number): Piece
		local one = piece(model, x, y, z, yaw, scale)
		one.shade = random(0.3, 0.7)
		table.insert(list, one)
		return one
	end
	-- `out` is how far from the build grid, and `along` how far down the wall from its left end, seen from inside.
	local function onBack(model: string, along: number, out: number, y: number, yaw: number, scale: number): Piece
		return add(model, along, y, -out, SOUTH + yaw, scale)
	end
	local function onWest(model: string, along: number, out: number, y: number, yaw: number, scale: number): Piece
		return add(model, -out, y, along, EAST + yaw, scale)
	end
	local function onEast(model: string, along: number, out: number, y: number, yaw: number, scale: number): Piece
		return add(model, SIZE + out, y, along, WEST + yaw, scale)
	end

	-- Pillars at both sides of the opening, and where the walls meet.
	for _, x in { -8.2, SIZE + 8.2 } do
		local side = add("rock_pillar", x, 0, 88, random(0, 6), 1)
		side.scaleX, side.scaleZ = 1.5, 1.5
	end
	for _, x in { -GALLERY + 3.5, SIZE + GALLERY - 3.5 } do
		local corner = add("rock_pillar", x, 0, -GALLERY + 3.5, random(0, 6), 1)
		corner.scaleX, corner.scaleZ = 1.7, 1.7
		corner.near = true
	end

	-- The props, biggest first.
	local heroes = HEROES[floor]
	local function largeOut(scale: number): number
		return heroes.largeFront * scale + 0.5
	end
	local function out(reach: number, scale: number): number
		return reach * scale + 0.5
	end
	local spin = random(-0.5, 0.5)
	local scale = heroes.largeScale
	local large = onBack(heroes.large, random(17, 22), largeOut(scale), 0, 0, scale)
	large.light, large.range = "glow", 48
	onBack(heroes.medium, random(72, 80), out(heroes.mediumReach, 1.5), 0, spin, 1.5).near = true
	onWest(heroes.medium, random(20, 30), out(heroes.mediumReach, 1.4), 0, -spin, 1.4).near = true
	onEast(heroes.medium, random(34, 46), out(heroes.mediumReach, 1.6), 0, spin, 1.6).near = true
	onBack(heroes.small, 36, out(heroes.smallReach, 1.6), 0, spin * 2, 1.6).near = true
	onEast(heroes.small, random(60, 68), out(heroes.smallReach, 2), 0, -spin * 2, 2).near = true
	onWest(heroes.small, random(58, 66), out(heroes.smallReach, 1.8), 0, spin * 2, 1.8).near = true
	if floor == 2 then
		-- Shelves climbing the back wall.
		for i, at in { { 44, 15 }, { 52, 20 }, { 58, 13 } } do
			onBack("glowcap_shelf", at[1], GALLERY - RELIEF, at[2], 0, 2.4 - i * 0.2).near = i > 1
		end
	elseif floor == 3 then
		onBack("prism_arch", 50, 7, 0, 0, 1.3)
	end

	-- Rubble.
	onBack("boulder_c", SIZE + 3, 8.6, 0, random(0, 6), 1.25).near = true
	onBack("boulder_a", 28, 4, 0, random(0, 6), 1.6).near = true
	onWest("boulder_b", random(44, 50), 5.2, 0, random(0, 6), 1.2).near = true
	onEast("boulder_b", random(10, 16), 5.6, 0, random(0, 6), 1.3).near = true

	-- Stalactites along the tops of the walls, with their flat tops in the rock.
	local top = CEILING + 1.2
	onBack("stalactites", random(4, 14), 8.5, top, 0, 1.9).near = true
	onBack("stalactites", random(52, 64), 8.5, top, math.pi, 2.1).near = true
	onWest("stalactites", random(26, 40), 8.5, top, 0, 1.8).near = true
	onEast("stalactites", random(54, 66), 8.5, top, math.pi, 2).near = true

	-- Lanterns on the walls, hanging low over the walkway along them so that the floor shows under them from across
	-- the shaft. Hung high, they seemed to float over nothing.
	local hook = GALLERY - RELIEF
	local lanterns = {
		onBack("shaft_lantern", 34, hook, LANTERN_Y, 0, 1.9),
		onBack("shaft_lantern", 64, hook, LANTERN_Y + 1, 0, 1.9),
		onWest("shaft_lantern", 46, hook, LANTERN_Y, 0, 1.9),
		onEast("shaft_lantern", 22, hook, LANTERN_Y + 1, 0, 1.9),
	}
	for _, lantern in lanterns do
		lantern.near = true
		lantern.light, lantern.range = "lantern", 34
	end

	-- Every other floor is the other way round, so neighbours don't look alike.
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
	local list = { piece("boulder_c", side * 5, 14, -1, random(0, 6), 1.5) }
	table.insert(list, piece(HEROES[layer].medium, side * 5, 19.7, -3, NORTH + random(-0.4, 0.4), 1.5))
	return list
end

return Scenery
