--!strict
-- The surface of an open floor, with relief: the build grid laid in stones, turf, crystal facets, basalt column tops,
-- deck panels or polished tiles, one look per layer, with seams between them, and the gallery round it. Plain numbers,
-- so it also runs outside Roblox, and the same for everyone. Clients draw it, see src/client/world/FloorSurface.
--
-- Offsets are in a plot's own axes, as in Scenery: x 0 to 96 is west to east and z 0 to 96 is the back wall to the
-- shaft. The floor players walk on and build on stays flat at y 0, so the relief only goes down from there: tops are
-- at 0 or a little under, and the seams between them sink to the grout. Only the layer's own marks (veins, cracks,
-- rivers, stars, rivets and stripes) sit a few hundredths of a stud over 0, and they fade under the build grid.
--
-- Everything that stands out (a pool, a crack, a river, a grate) keeps off the ore nodes, the Core and the lift pad,
-- so nothing glows under a node or a Drill.

local Content = require("./content/Content")
local Scenery = require("./Scenery")
local WorldConfig = require("./WorldConfig")

export type Slab = {
	-- Recessed relief meshes share an eight-stud footprint. Only their luminous parts fade.
	model: string?,

	-- A wedge is a flat right triangle: half of its sizeX by sizeZ box, the half with the +x +z corner, or the -x -z one
	-- if `flip`.
	shape: "block" | "cylinder" | "wedge",
	-- The middle of it.
	x: number,
	y: number,
	z: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	yaw: number,
	flip: boolean?,
	-- Leans it about its own x axis after turning it, in radians: a plate laid a little crooked.
	tilt: number?,
	-- One of the layer's colours ("floor", "wall", "glow" and so on), "below" for the rock of the layer below, or
	-- "#rrggbb".
	color: string,
	-- How much lighter (more than 0) or darker (less than 0) than `color`, from -1 to 1.
	shade: number,
	-- Another of the layer's colours it is mixed towards, and how far.
	mix: string?,
	mixBy: number?,
	-- An Enum.Material name.
	material: string,
	transparency: number?,
	-- Pulses with the world's glow.
	pulse: boolean?,
	-- One of the layer's marks: how far it fades while the build grid shows, from 0 (not at all) to 1 (away).
	fade: number?,
}

type Rect = { x0: number, z0: number, x1: number, z1: number }

local FloorSurface = {}

local SIZE = WorldConfig.FLOOR_SIZE
local CELL = WorldConfig.CELL
-- How far the floor reaches past the build grid on the three walled sides, as the server's slab does.
FloorSurface.OVERHANG = Scenery.GALLERY + 2
local OVERHANG = FloorSurface.OVERHANG
-- The bottom of the floor, as the server's.
local BOTTOM = -1
-- The top of the grout in the seams.
FloorSurface.GROUT = -0.32
local GROUT = FloorSurface.GROUT
-- A plate is a body with a cap on it, the cap set in from the body's edge, so each one has a stepped, bevelled edge.
local BODY_TOP = -0.1
local BEVEL = 0.35
local CAP = 0.22
-- The highest a mark rises over the floor.
FloorSurface.MARK_TOP = 0.05
-- The kerb round the three walled sides of the build grid, just outside it.
local KERB_WIDTH = 1.2
local KERB_TOP = 0.2

local function randomOf(seed: number): (low: number, high: number) -> number
	local state = seed * 7919 + 104729
	return function(low, high)
		state = state * 16807 % 2147483647
		return low + (high - low) * (state / 2147483647)
	end
end

local function slab(
	shape: "block" | "cylinder" | "wedge",
	x: number,
	z: number,
	top: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	look: any
): Slab
	return {
		shape = shape,
		x = x,
		y = top - sizeY / 2,
		z = z,
		sizeX = sizeX,
		sizeY = sizeY,
		sizeZ = sizeZ,
		yaw = 0,
		color = look.color or "floor",
		shade = look.shade or 0,
		mix = look.mix,
		mixBy = look.mixBy,
		material = look.material or "SmoothPlastic",
		transparency = look.transparency,
		pulse = look.pulse,
		fade = look.fade,
	}
end

-- A box from one corner to the other, its top at `top`.
local function box(
	list: { Slab },
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	top: number,
	thick: number,
	look: any
)
	table.insert(list, slab("block", (x0 + x1) / 2, (z0 + z1) / 2, top, x1 - x0, thick, z1 - z0, look))
end

-- Two or three clear steps of shade between neighbouring plates, so the floor reads as laid, not painted.
local TONES = { -0.13, 0, 0.13 }
local function tone(random: (number, number) -> number): number
	return TONES[math.floor(random(1, #TONES + 0.999))] + random(-0.03, 0.03)
end

export type PlateExtra = {
	-- Sunk this far, at its highest corner.
	top: number?,
	-- Laid crooked by this many radians about x; its high edge stays at `top`.
	tilt: number?,
	-- Its +x +z corner broken off, this many studs along each edge.
	chip: number?,
	-- How its body looks, if not a paler shade of its cap.
	body: any?,
}

-- A plate filling a rectangle of the grid less half a seam on each side: a pale body that catches the light, with a cap
-- set into it further from the body's -x and -z edges than from the others, so each plate has a lit bevel on two sides
-- and a dark seam round it.
local function plate(
	list: { Slab },
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	seam: number,
	look: any,
	extra: PlateExtra?
)
	local more: PlateExtra = extra or {}
	local tilt = more.tilt or 0
	-- How far the low edge drops, so the high one stays at `top`.
	local drop = math.abs(math.sin(tilt)) * (z1 - z0) / 2
	local capTop = (more.top or 0) - drop
	local half = seam / 2
	local body: any
	if more.body ~= nil then
		body = more.body
	else
		body = table.clone(look)
		body.shade = (look.shade or 0) + 0.16
	end
	local parts = {}
	box(parts, x0 + half, z0 + half, x1 - half, z1 - half, capTop + BODY_TOP, 0.3, body)
	local cx0, cz0 = x0 + half + BEVEL * 1.5, z0 + half + BEVEL * 1.5
	local cx1, cz1 = x1 - half - BEVEL * 0.5, z1 - half - BEVEL * 0.5
	local chip = more.chip
	if chip and tilt == 0 then
		box(parts, cx0, cz0, cx1 - chip, cz1, capTop, CAP, look)
		box(parts, cx1 - chip, cz0, cx1, cz1 - chip, capTop, CAP, look)
		local corner = slab("wedge", cx1 - chip / 2, cz1 - chip / 2, capTop, chip, CAP, chip, look)
		corner.flip = true
		table.insert(parts, corner)
	else
		box(parts, cx0, cz0, cx1, cz1, capTop, CAP, look)
	end
	for _, one in parts do
		if tilt ~= 0 then
			one.tilt = tilt
		end
		table.insert(list, one)
	end
end

-- A line laid on the floor from one point to another, its top at `top`.
local function segment(
	list: { Slab },
	ax: number,
	az: number,
	bx: number,
	bz: number,
	width: number,
	top: number,
	thick: number,
	look: any
)
	local dx, dz = bx - ax, bz - az
	local length = math.sqrt(dx * dx + dz * dz)
	local one = slab("block", (ax + bx) / 2, (az + bz) / 2, top, width, thick, length + width * 0.6, look)
	one.yaw = math.atan2(-dx, -dz)
	table.insert(list, one)
end

local function disc(list: { Slab }, x: number, z: number, size: number, top: number, thick: number, look: any)
	table.insert(list, slab("cylinder", x, z, top, size, thick, size, look))
end

-- Darker towards the walls and lighter in the middle, so the floor has a soft pool of light where the factory is.
local function falloff(x: number, z: number): number
	local dx, dz = (x - SIZE / 2) / (SIZE / 2), (z - SIZE * 0.55) / (SIZE / 2)
	return 0.1 - 0.24 * math.min(dx * dx + dz * dz, 1.3)
end

-- What must keep clear of marks: each ore node, the Core and the lift pad, in studs, with `margin` round each.
local function keepOut(floor: number, margin: number): { Rect }
	local rects: { Rect } = {}
	local function add(x: number, z: number, width: number, depth: number)
		table.insert(rects, {
			x0 = x * CELL - margin,
			z0 = z * CELL - margin,
			x1 = (x + width) * CELL + margin,
			z1 = (z + depth) * CELL + margin,
		})
	end
	local def = Content.floors[floor]
	for _, node in (if def then def.nodes else {}) :: { any } do
		add(node.x, node.z, Content.nodeSize, Content.nodeSize)
	end
	local core = Content.core
	add(core.x, core.z, core.width, core.depth)
	local pad = WorldConfig.LIFT_PAD
	add(pad.x0, pad.z0, pad.x1 - pad.x0 + 1, pad.z1 - pad.z0 + 1)
	return rects
end

local function isClear(rects: { Rect }, x: number, z: number, reach: number): boolean
	for _, rect in rects do
		if x + reach > rect.x0 and x - reach < rect.x1 and z + reach > rect.z0 and z - reach < rect.z1 then
			return false
		end
	end
	return true
end

-- Lays a line from one point to another in pieces about `step` long, leaving out the pieces that would cross a node.
local function clearLine(
	list: { Slab },
	rects: { Rect },
	ax: number,
	az: number,
	bx: number,
	bz: number,
	width: number,
	top: number,
	look: any
)
	local length = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	local count = math.max(math.round(length / 4), 1)
	for i = 0, count - 1 do
		local t0, t1 = i / count, (i + 1) / count
		local px, pz = ax + (bx - ax) * t0, az + (bz - az) * t0
		local qx, qz = ax + (bx - ax) * t1, az + (bz - az) * t1
		if isClear(rects, (px + qx) / 2, (pz + qz) / 2, width / 2 + length / count / 2) then
			segment(list, px, pz, qx, qz, width, top, 0.04, look)
		end
	end
end

-- Layer 1, the old mine: flagstones in courses, each its own shade, some with a vein of sunstone glowing in a crack.
local function flagstones(list: { Slab }, random: (number, number) -> number, rects: { Rect })
	local course = 2 * CELL
	local widths = { 2 * CELL, 3 * CELL, 3 * CELL, 4 * CELL }
	local stones = {}
	for row = 0, SIZE / course - 1 do
		local z0 = row * course
		local x = 0
		-- Courses start staggered, so the joints don't line up.
		local first = true
		while x < SIZE do
			local width = widths[math.floor(random(1, #widths + 0.999))]
			if first then
				width = CELL * math.floor(random(1, 3.999))
				first = false
			end
			local x1 = math.min(x + width, SIZE)
			local roll = random(0, 1)
			-- Laid a little unevenly: some stones sunk, a few crooked, a few with a corner broken off.
			local extra: PlateExtra = { top = -0.04 * math.floor(random(0, 2.999)) }
			if roll < 0.1 then
				extra.tilt = random(0.012, 0.02) * (if random(0, 1) < 0.5 then 1 else -1)
			elseif roll < 0.25 then
				extra.chip = random(1.2, 2)
			end
			local shade = tone(random) + falloff((x + x1) / 2, z0 + course / 2)
			plate(list, x, z0, x1, z0 + course, 0.5, {
				color = "floor",
				shade = shade,
				mix = "wall",
				mixBy = random(0, 0.3),
			}, extra)
			table.insert(stones, { x0 = x, z0 = z0, x1 = x1, z1 = z0 + course })
			x = x1
		end
	end
	-- A few joints glow with sunstone from below, down in the seam rather than on the stones, and broken where they
	-- would pass under a node.
	local look = { color = "glow", mix = "floor", mixBy = 0.25, material = "Neon", transparency = 0.2, fade = 0.8 }
	local veins = 0
	for _ = 1, 40 do
		local stone = stones[math.floor(random(1, #stones + 0.999))]
		if veins < 4 and stone.z1 < SIZE and stone.x1 < SIZE and stone.x0 > 0 then
			veins += 1
			clearLine(list, rects, stone.x0, stone.z1, stone.x1, stone.z1, 0.3, -0.12, look)
			clearLine(list, rects, stone.x1, stone.z0, stone.x1, stone.z1, 0.3, -0.12, look)
		end
	end
end

-- Relief has its origin on its underside, forty hundredths of a stud below the highest point.
local function relief(
	list: { Slab },
	name: string,
	x: number,
	z: number,
	size: number,
	top: number,
	yaw: number,
	look: any
)
	local one = slab("block", x, z, top, size, 0.4, size, look)
	one.model = name
	one.yaw = yaw
	table.insert(list, one)
end

-- Layer 2: overlapping banks with occasional hollows.
local function moss(list: { Slab }, random: (number, number) -> number, rects: { Rect })
	for i = 0, 11 do
		for j = 0, 11 do
			local x = (i + 0.5) * 8 + random(-0.6, 0.6)
			local z = (j + 0.5) * 8 + random(-0.6, 0.6)
			local size = math.min(random(8.8, 11), 2 * (SIZE - z - 0.1))
			local level = i % 2 + 2 * (j % 2)
			local yaw = math.floor(random(0, 4)) * math.pi / 2
			local hollow = random(0, 1) < 0.14 and isClear(rects, x, z, 3)
			relief(
				list,
				"moss_bank",
				x,
				z,
				size,
				if hollow then -0.22 - level * 0.01 else -0.018 - level * 0.024,
				yaw,
				{
					color = "floor",
					shade = 0.29 - level * 0.055 + falloff(x, z),
					mix = "glow",
					mixBy = random(0.06, 0.28),
				}
			)
		end
	end
end

-- A pair fits inside one cell, so FloorProps can hide the whole thing when that cell is built on.
-- Keep an extra cell clear around deposits, the pad and the Core.
function FloorSurface.mushrooms(plotIndex: number, floor: number): { { x: number, z: number, yaw: number } }
	local pairs = {}
	if floor == 2 then
		local random = randomOf(plotIndex * 20 + floor)
		local rects = keepOut(floor, CELL)
		for i = 0, WorldConfig.GRID - 1, 2 do
			for j = 0, WorldConfig.GRID - 1, 2 do
				if random(0, 1) < 0.16 then
					local x = i + math.floor(random(0, 2))
					local z = j + math.floor(random(0, 2))
					local yaw = math.floor(random(0, 4)) * math.pi / 2
					if isClear(rects, (x + 0.5) * CELL, (z + 0.5) * CELL, CELL / 2) then
						table.insert(pairs, { x = x, z = z, yaw = yaw })
					end
				end
			end
		end
	end
	return pairs
end

-- Layer 3, the crystal rift: square plates each cut corner to corner into two facets at slightly different heights,
-- with a burst of cracks of light across them.
local function facets(list: { Slab }, random: (number, number) -> number, rects: { Rect })
	local tile = 3 * CELL
	local seam = 0.35
	for i = 0, SIZE / tile - 1 do
		for j = 0, SIZE / tile - 1 do
			local x, z = (i + 0.5) * tile, (j + 0.5) * tile
			local side = tile - seam
			local base = tone(random) + falloff(x, z)
			box(list, x - side / 2, z - side / 2, x + side / 2, z + side / 2, -0.12, 0.3, {
				color = "floor",
				shade = base - 0.2,
			})
			local turned = random(0, 1) < 0.5
			for half = 0, 1 do
				local one =
					slab("wedge", x, z, if half == 0 then 0 else -0.06, side - 2 * BEVEL, CAP, side - 2 * BEVEL, {
						color = "floor",
						shade = base + (if half == 0 then 0.1 else -0.1),
						mix = if half == 0 then "accent2" else "glow",
						mixBy = random(0.06, 0.2),
					})
				one.flip = half == 1
				one.yaw = if turned then math.pi / 2 else 0
				table.insert(list, one)
			end
		end
	end
	-- Cracks of light bursting from one point, each forking once.
	local cx, cz = 34, 42
	local look = { color = "accent", mix = "floor", mixBy = 0.3, material = "Neon", transparency = 0.55, fade = 0.75 }
	for i = 0, 6 do
		local angle = i * math.pi * 2 / 7 + random(-0.2, 0.2)
		local reach = random(28, 46)
		local ex = math.clamp(cx + math.cos(angle) * reach, 2, SIZE - 2)
		local ez = math.clamp(cz + math.sin(angle) * reach, 2, SIZE - 2)
		clearLine(list, rects, cx, cz, ex, ez, 0.3, 0.03, look)
		local mx, mz = (cx + ex) / 2, (cz + ez) / 2
		local fork = angle + (if i % 2 == 0 then 0.6 else -0.6)
		local fx = math.clamp(mx + math.cos(fork) * reach * 0.4, 2, SIZE - 2)
		local fz = math.clamp(mz + math.sin(fork) * reach * 0.4, 2, SIZE - 2)
		clearLine(list, rects, mx, mz, fx, fz, 0.2, 0.03, look)
	end
end

-- Layer 4, the furnace: the tops of basalt columns, packed close and stepped, with two rivers of lava winding between
-- them in sunken channels.
local function basalt(list: { Slab }, random: (number, number) -> number, rects: { Rect })
	local rivers = {}
	for _, start in { 26, 70 } do
		local x, z = start, 0
		local points = { { x, z } }
		while z < SIZE - 8 do
			z = math.min(z + 12, SIZE - 1.6)
			-- Winds, steering round the nodes.
			local best = math.clamp(x + random(-7, 7), 6, SIZE - 6)
			for _ = 1, 8 do
				if isClear(rects, best, z, 3.5) and isClear(rects, (x + best) / 2, z - 6, 3.5) then
					break
				end
				best = math.clamp(x + random(-14, 14), 6, SIZE - 6)
			end
			x = best
			table.insert(points, { x, z })
		end
		table.insert(rivers, points)
	end
	-- In pieces, leaving out those that would cross a node: the lava runs on under the rock.
	local pieces = {}
	for _, points in rivers do
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local length = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
			local count = math.max(math.round(length / 4), 1)
			for k = 0, count - 1 do
				local t0, t1 = k / count, (k + 1) / count
				local ax, az = a[1] + (b[1] - a[1]) * t0, a[2] + (b[2] - a[2]) * t0
				local bx, bz = a[1] + (b[1] - a[1]) * t1, a[2] + (b[2] - a[2]) * t1
				if isClear(rects, (ax + bx) / 2, (az + bz) / 2, 1.3 + length / count / 2) then
					table.insert(pieces, { ax, az, bx, bz })
				end
			end
		end
	end
	local function nearRiver(x: number, z: number, reach: number): boolean
		for _, piece in pieces do
			local ax, az = piece[1], piece[2]
			local dx, dz = piece[3] - ax, piece[4] - az
			local t = math.clamp(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
			if (x - ax - dx * t) ^ 2 + (z - az - dz * t) ^ 2 < reach * reach then
				return true
			end
		end
		return false
	end
	for _, piece in pieces do
		-- Glowing lava down in the channel, under the columns' tops.
		segment(list, piece[1], piece[2], piece[3], piece[4], 2.4, -0.2, 0.08, {
			color = "glow",
			mix = "accent2",
			mixBy = 0.3,
			material = "Neon",
			transparency = 0.25,
			pulse = true,
			fade = 0.6,
		})
	end
	local step = 8.6
	-- Slabs have corners, so stagger their centres but leave a full width between rows.
	local rowStep = step
	local heights = { 0, -0.05, -0.1, -0.15 }
	local row = 0
	local z = rowStep / 2
	while z < SIZE do
		local x = if row % 2 == 0 then step / 2 else 0
		while x < SIZE + step / 2 do
			-- Never touching, so no two tops overlap.
			local jx, jz = x + random(-0.3, 0.3), z + random(-0.3, 0.3)
			local size = random(7.2, 7.9)
			local radius = size / 2
			if jz + radius <= SIZE - 0.2 and not nearRiver(jx, jz, radius + 1.2) then
				local level = math.floor(random(1, #heights + 0.999))
				-- One that runs on under the gallery is sunk a little, so its top never meets the gallery's.
				if jx - radius < 0 or jx + radius > SIZE or jz - radius < 0 then
					level = math.max(level, 2)
				end
				local yaw = math.floor(random(0, 4)) * math.pi / 2
				relief(list, "basalt_crust", jx, jz, size, heights[level], yaw, {
					fade = if isClear(rects, jx, jz, radius) then 0.75 else nil,
					color = "floor",
					shade = 0.32 - level * 0.06 + random(-0.05, 0.05) + falloff(jx, jz),
					mix = "rock",
					mixBy = random(0.05, 0.25),
				})
			end
			x += step
		end
		z += rowStep
		row += 1
	end
end

-- Layer 5, the vault: a deck of bevelled steel panels in bright, mid and dark steel, four great plates of them with rows
-- of rivets along their seams, sunken grates glowing yellow from beneath, and hazard stripes along the back and the
-- shaft side.
local function deck(list: { Slab }, random: (number, number) -> number, rects: { Rect })
	local panel = 3 * CELL
	local great = SIZE / 2
	-- Bright green steel, mid steel and dark steel. Each great plate is bright or mid, with a few panels of another.
	local tones = { 0.34, 0.12, -0.14 }
	local grates = 0
	for i = 0, SIZE / panel - 1 do
		for j = 0, SIZE / panel - 1 do
			local x0, z0 = i * panel, j * panel
			local base = if (math.floor(x0 / great) + math.floor(z0 / great)) % 2 == 0 then 1 else 2
			local roll = random(0, 1)
			local which = if roll < 0.12 then 3 elseif roll < 0.24 then 3 - base else base
			local look = {
				color = "floor",
				shade = tones[which] + random(-0.03, 0.03) + falloff(x0 + 6, z0 + 6) * 0.5,
				mix = "#8fa3c0",
				mixBy = 0.2,
			}
			local middleX, middleZ = x0 + panel / 2, z0 + panel / 2
			local isGrate = grates < 9 and random(0, 1) < 0.18 and isClear(rects, middleX, middleZ, panel / 2 + 1)
			if isGrate then
				grates += 1
				-- A sunken grate with the layer's light glowing up between its slats, in a frame.
				box(list, x0 + 0.3, z0 + 0.3, x0 + panel - 0.3, z0 + panel - 0.3, -0.24, 0.06, {
					color = "glow",
					mix = "floor",
					mixBy = 0.25,
					material = "Neon",
					transparency = 0.3,
					pulse = true,
					fade = 0.6,
				})
				for slat = 1, 5 do
					local sz = z0 + 1.2 + (slat - 0.5) * (panel - 2.4) / 5
					box(list, x0 + 1.2, sz - 0.4, x0 + panel - 1.2, sz + 0.4, -0.04, 0.2, {
						color = "floor",
						shade = -0.35,
						mix = "#596686",
						mixBy = 0.4,
					})
				end
				for _, edge in
					{
						{ 0, 0, panel, 1.2 },
						{ 0, panel - 1.2, panel, panel },
						{ 0, 1.2, 1.2, panel - 1.2 },
						{ panel - 1.2, 1.2, panel, panel - 1.2 },
					}
				do
					box(
						list,
						x0 + edge[1] + 0.25,
						z0 + edge[2] + 0.25,
						x0 + edge[3] - 0.25,
						z0 + edge[4] - 0.25,
						0,
						0.3,
						look
					)
				end
			else
				plate(list, x0, z0, x0 + panel, z0 + panel, 0.4, look)
			end
		end
	end
	-- Rows of rivets along the seams between the great plates.
	local rivet = { color = "#e4ecf6", fade = 0.35 }
	for along = 3, SIZE - 3, 6 do
		for _, side in { -1.4, 1.4 } do
			for _, spot in { { great + side, along }, { along, great + side } } do
				if isClear(rects, spot[1], spot[2], 0.6) then
					disc(list, spot[1], spot[2], 0.7, 0.04, 0.06, rivet)
				end
			end
		end
	end
	local stripe = { color = "#ffc629", fade = 0.35 }
	for _, z in { 1.6, SIZE - 1.6 } do
		for x = 2, SIZE - 2, 4 do
			if isClear(rects, x, z, 1.5) then
				local one = slab("block", x, z, 0.03, 1.2, 0.04, 2.6, stripe)
				one.yaw = math.pi / 4
				table.insert(list, one)
			end
		end
	end
end

-- Layer 6, the core: polished tiles of night sky in clear steps of shade, with two clouds of nebula glowing magenta and
-- cyan up through glassy tiles, and a star chart set faintly into them: a ring, and stars joined into constellations.
local function starTiles(list: { Slab }, random: (number, number) -> number, rects: { Rect })
	local tile = 3 * CELL
	-- Two clouds of nebula, violet-magenta and violet-cyan, lighting the tiles from under the glass: a soft tint that
	-- fades across several tiles, so no single tile stands out like a chosen build cell.
	local clouds = {
		{ x = 24, z = 30, radius = 34, tint = "#e040ff" },
		{ x = 72, z = 66, radius = 38, tint = "#4a86ff" },
	}
	for i = 0, SIZE / tile - 1 do
		for j = 0, SIZE / tile - 1 do
			local x0, z0 = i * tile, j * tile
			local x, z = x0 + tile / 2, z0 + tile / 2
			local nebula, tint = 0, "#e040ff"
			for _, cloud in clouds do
				local d = math.min(math.sqrt((x - cloud.x) ^ 2 + (z - cloud.z) ^ 2) / cloud.radius, 1)
				-- Smooth falloff: full in the middle, easing to nothing at the edge.
				local strength = 1 - d * d * (3 - 2 * d)
				if strength > nebula then
					nebula, tint = strength, cloud.tint
				end
			end
			-- Clear steps of shade, lifted toward a pale lilac at random so dark tiles still show their neighbours.
			local shade = tone(random) * 2.2 + 0.18 + falloff(x, z) + 0.1 * nebula
			local look = {
				color = "floor",
				shade = shade,
				mix = tint,
				mixBy = 0.45 * nebula,
			}
			if nebula < 0.2 then
				look.mix = "#a98cff"
				look.mixBy = random(0, 0.14)
			end
			local body = table.clone(look)
			body.shade = shade + 0.4
			body.mixBy = (look.mixBy or 0) + 0.08
			local extra: PlateExtra = { top = if (i + j) % 2 == 0 then 0 else -0.05, body = body }
			plate(list, x0, z0, x0 + tile, z0 + tile, 0.4, look, extra)
		end
	end
	local cx, cz, radius = 48, 44, 34
	local count = 24
	local ring = { color = "glow", mix = "floor", mixBy = 0.5, material = "Neon", transparency = 0.65, fade = 0.75 }
	for i = 0, count - 1 do
		local a, b = i * math.pi * 2 / count, (i + 1) * math.pi * 2 / count
		clearLine(
			list,
			rects,
			cx + math.cos(a) * radius,
			cz + math.sin(a) * radius,
			cx + math.cos(b) * radius,
			cz + math.sin(b) * radius,
			0.3,
			0.03,
			ring
		)
	end
	local stars = {
		{ { 20, 20 }, { 32, 26 }, { 40, 18 }, { 52, 24 } },
		{ { 62, 56 }, { 72, 48 }, { 80, 58 }, { 74, 70 }, { 62, 56 } },
		{ { 22, 62 }, { 30, 72 }, { 42, 66 } },
	}
	local line = { color = "accent", mix = "floor", mixBy = 0.5, material = "Neon", transparency = 0.72, fade = 0.75 }
	local star = { color = "accent", mix = "floor", mixBy = 0.4, material = "Neon", transparency = 0.5, fade = 0.75 }
	for _, constellation in stars do
		for i, one in constellation do
			if isClear(rects, one[1], one[2], 1) then
				disc(list, one[1], one[2], 1, 0.05, 0.05, star)
			end
			local nextStar = constellation[i + 1]
			if nextStar then
				clearLine(list, rects, one[1], one[2], nextStar[1], nextStar[2], 0.2, 0.02, line)
			end
		end
	end
end

local LAYERS = { flagstones, moss, facets, basalt, deck, starTiles }

-- What each layer's kerb and gallery are made of.
local GALLERY = {
	{ kerb = "wall", kerbShade = 0.1, ground = -0.08 },
	{ kerb = "wall", kerbShade = -0.1, ground = -0.12 },
	{ kerb = "accent2", kerbShade = -0.2, ground = -0.1 },
	{ kerb = "rock", kerbShade = -0.15, ground = -0.12 },
	-- Lower, so the glowing line along the deck's edge (see Scenery.trim) shows over it.
	{ kerb = "#596686", kerbShade = 0, ground = -0.1, kerbTop = 0.1 },
	{ kerb = "wall", kerbShade = 0.1, ground = -0.1 },
}

-- The whole surface of an open floor, in place of the server's flat slab.
function FloorSurface.build(plotIndex: number, floor: number): { Slab }
	local list: { Slab } = {}
	local random = randomOf(plotIndex * 100 + floor + 90)
	local style = GALLERY[floor] or GALLERY[1]
	-- The slab under the floor, as the server's, which this hides as its top is over the grout. It is the colour of the
	-- rock of the layer below, as it is that layer's ceiling.
	box(list, -OVERHANG, -OVERHANG, SIZE + OVERHANG, SIZE, BOTTOM, WorldConfig.SLAB_THICKNESS + BOTTOM, {
		color = "below",
		material = "Slate",
	})
	-- The grout under the build grid, which shows in the seams.
	box(list, 0, 0, SIZE, SIZE, GROUT, GROUT - BOTTOM, { color = "floor", shade = -0.42 })
	-- The gallery round three sides, flat at the floor's height.
	local ground = { color = "floor", shade = style.ground }
	box(list, -OVERHANG, -OVERHANG, SIZE + OVERHANG, 0, 0, -BOTTOM, ground)
	box(list, -OVERHANG, 0, 0, SIZE, 0, -BOTTOM, ground)
	box(list, SIZE, 0, SIZE + OVERHANG, SIZE, 0, -BOTTOM, ground)
	-- A low kerb round the build grid, just outside it.
	local kerb = { color = style.kerb, shade = style.kerbShade }
	local top = style.kerbTop or KERB_TOP
	box(list, -KERB_WIDTH, -KERB_WIDTH, SIZE + KERB_WIDTH, 0, top, 0.4, kerb)
	box(list, -KERB_WIDTH, 0, 0, SIZE, top + 0.01, 0.4, kerb)
	box(list, SIZE, 0, SIZE + KERB_WIDTH, SIZE, top + 0.01, 0.4, kerb)
	-- Mirrored on every other plot, as Scenery's pattern is, but the nodes are not, so what keeps clear of them is
	-- mirrored first.
	local mirrored = (plotIndex + floor) % 2 == 1
	local rects = keepOut(floor, 1)
	if mirrored then
		for _, rect in rects do
			rect.x0, rect.x1 = SIZE - rect.x1, SIZE - rect.x0
		end
	end
	-- Rubble and chips of the layer's stone gathered along the kerb, on the gallery side, where nothing is built.
	for _, side in { "back", "west", "east" } do
		local length = if side == "back" then SIZE + 2 * KERB_WIDTH else SIZE - 4
		local along = random(0, 3)
		while along < length do
			local out = KERB_WIDTH + random(0.3, 1.6)
			local size = random(0.5, 1.3)
			local x, z
			if side == "back" then
				x, z = -KERB_WIDTH + along, -out
			elseif side == "west" then
				x, z = -out, along
			else
				x, z = SIZE + out, along
			end
			local chip = random(0, 1) < 0.25
			local one =
				slab("block", x, z, size * random(0.35, 0.6), size, size * random(0.35, 0.6), size * random(0.7, 1.1), {
					color = if chip then "wall" else "rock",
					shade = if chip then random(0.1, 0.3) else random(-0.15, 0.05),
				})
			one.yaw = random(0, math.pi)
			table.insert(list, one)
			along += random(2.5, 6)
		end
	end
	local lay = LAYERS[floor]
	if lay then
		lay(list, random, rects)
	end
	if mirrored then
		-- A mirrored wedge covers the other diagonal.
		for _, one in list do
			one.x = SIZE - one.x
			one.yaw = -one.yaw
			if one.shape == "wedge" then
				one.yaw -= math.pi / 2
			end
		end
	end
	return list
end

FloorSurface.keepOut = keepOut

return FloorSurface
