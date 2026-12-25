--!strict
-- Placeholder icons, drawn from boxes, discs and rings on a 100 x 100 canvas. The Icon component shows them.

export type Shape = {
	kind: "box" | "ring" | "text",
	-- The centre.
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	-- Corner radius, as a share of the shorter side.
	corner: number,
	color: Color3,
	-- Rings only.
	thickness: number?,
	text: string?,
}

-- Draws an icon in shades of one colour.
type Draw = (main: Color3, dark: Color3, light: Color3) -> { Shape }

-- Names that go by another one in the art.
local ART: { [string]: string } = {
	book = "codex",
	gem = "gem_rare",
	bolt = "power",
	circle = "mark_circle",
	triangle = "mark_triangle",
	diamond = "mark_diamond",
	hexagon = "mark_hexagon",
	star = "mark_star",
	burst = "mark_burst",
	heart = "mark_heart",
}

local Icons = {
	-- Every shape is outlined this thick, in the canvas's units, outside its edge.
	OUTLINE = 6,
	-- But never thinner than this, in design pixels: a thinner line is too faint to set a small white mark apart from a
	-- bright button. A mark that is dark itself is left out of this (see components/Icon).
	LEAST_OUTLINE = 2,
	ART = ART,
}

local function hex(code: string): Color3
	return Color3.fromHex(code)
end

local INK = hex("150A2B")
local WHITE = hex("FFFFFF")
local CREAM = hex("FFF3D6")
local STEEL = hex("B9C3E6")
local SLATE = hex("59608F")
local COAL = hex("343A66")
local GOLD = hex("FFC931")
local ORANGE = hex("FF8A1F")
local RED = hex("FF4757")
local PINK = hex("FF5FB8")
local PURPLE = hex("A45CFF")
local BLUE = hex("38A8FF")
local CYAN = hex("4DE8FF")
local GREEN = hex("43E56B")
local MINT = hex("6CFFC4")
local WOOD = hex("C9813F")

local function box(
	x: number,
	y: number,
	width: number,
	height: number,
	color: Color3,
	rotation: number?,
	corner: number?
): Shape
	return {
		kind = "box",
		x = x,
		y = y,
		width = width,
		height = height,
		rotation = rotation or 0,
		corner = corner or 0.22,
		color = color,
	}
end

local function disc(x: number, y: number, size: number, color: Color3): Shape
	return box(x, y, size, size, color, 0, 0.5)
end

local function ring(x: number, y: number, size: number, thickness: number, color: Color3): Shape
	local shape = disc(x, y, size, color)
	shape.kind = "ring"
	shape.thickness = thickness
	return shape
end

local function glyph(text: string, x: number, y: number, size: number, color: Color3): Shape
	local shape = box(x, y, size, size, color)
	shape.kind = "text"
	shape.text = text
	return shape
end

-- A bar from one point to another.
local function line(x1: number, y1: number, x2: number, y2: number, thickness: number, color: Color3): Shape
	local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) + thickness * 0.6
	local angle = math.deg(math.atan2(y2 - y1, x2 - x1))
	return box((x1 + x2) / 2, (y1 + y2) / 2, length, thickness, color, angle, 0.4)
end

-- Moves every shape by the same amount, to centre an icon whose drawing isn't: see Icons.bounds.
local function move(dx: number, dy: number, shapes: { Shape }): { Shape }
	for _, shape in shapes do
		shape.x += dx
		shape.y += dy
	end
	return shapes
end

-- An arrow curving around a point, from one angle to another. Angles are in degrees, clockwise from the right.
local function curvedArrow(
	x: number,
	y: number,
	radius: number,
	from: number,
	to: number,
	thickness: number,
	color: Color3
): { Shape }
	local shapes = {}
	local steps = math.ceil(math.abs(to - from) / 15)
	local lastX, lastY = 0, 0
	for step = 0, steps do
		local angle = math.rad(from + (to - from) * step / steps)
		local nextX, nextY = x + radius * math.cos(angle), y + radius * math.sin(angle)
		if step > 0 then
			table.insert(shapes, line(lastX, lastY, nextX, nextY, thickness, color))
		end
		lastX, lastY = nextX, nextY
	end

	local heading = to + (if to > from then 90 else -90)
	local tipX = lastX + thickness * 0.9 * math.cos(math.rad(heading))
	local tipY = lastY + thickness * 0.9 * math.sin(math.rad(heading))
	for _, side in { -135, 135 } do
		local angle = math.rad(heading + side)
		local length = thickness * 1.7
		table.insert(
			shapes,
			line(tipX, tipY, tipX + length * math.cos(angle), tipY + length * math.sin(angle), thickness, color)
		)
	end
	return shapes
end

-- Templates that items share, in each item's own colour.

local function ore(main: Color3, dark: Color3, light: Color3): { Shape }
	return move(-0.3, -2.1, {
		box(66, 60, 44, 44, dark, 32),
		box(34, 64, 46, 42, main, -18),
		box(52, 42, 48, 48, light, 12),
		box(46, 36, 16, 12, WHITE, 12, 0.5),
	})
end

local function bar(main: Color3, dark: Color3, light: Color3): { Shape }
	return move(0.5, -4.5, {
		box(62, 70, 62, 28, dark, 0, 0.28),
		box(34, 70, 56, 28, main, 0, 0.28),
		box(50, 40, 64, 30, light, 0, 0.28),
		box(44, 34, 34, 8, WHITE, 0, 0.5),
	})
end

local function glass(main: Color3, dark: Color3, light: Color3): { Shape }
	return {
		box(60, 56, 54, 68, dark, 8, 0.16),
		box(42, 46, 54, 68, main, 8, 0.16),
		line(32, 62, 54, 30, 9, light),
		line(44, 66, 56, 48, 6, light),
	}
end

local function gem(main: Color3, dark: Color3, light: Color3): { Shape }
	return {
		box(50, 50, 62, 62, main, 45, 0.16),
		box(50, 50, 40, 40, dark, 45, 0.16),
		box(42, 40, 24, 24, light, 45, 0.2),
	}
end

local function lens(main: Color3, dark: Color3, light: Color3): { Shape }
	return {
		disc(50, 50, 82, dark),
		disc(50, 50, 60, main),
		box(40, 38, 26, 14, light, -38, 0.5),
	}
end

local function geode(main: Color3, dark: Color3, light: Color3): { Shape }
	return {
		box(50, 52, 82, 76, dark, 6, 0.42),
		box(50, 52, 56, 50, main, 6, 0.42),
		box(40, 56, 18, 18, light, 45, 0.15),
		box(60, 48, 22, 22, WHITE, 45, 0.15),
	}
end

local function machineBlock(main: Color3, dark: Color3): { Shape }
	return { box(50, 56, 80, 72, dark, 0, 0.18), box(50, 50, 80, 64, main, 0, 0.18) }
end

local function with(base: { Shape }, extra: { Shape }): { Shape }
	for _, shape in extra do
		table.insert(base, shape)
	end
	return base
end

local icons: { [string]: { color: Color3, draw: Draw } } = {}

local function add(name: string, color: Color3, draw: Draw)
	icons[name] = { color = color, draw = draw }
end

-- Interface -----------------------------------------------------------------

add("coin", GOLD, function(main, dark, light)
	return { disc(50, 50, 90, main), disc(50, 50, 68, dark), glyph("$", 50, 50, 66, light) }
end)

add("shop", RED, function(main)
	return move(0, -2.5, {
		box(50, 64, 72, 56, CREAM, 0, 0.12),
		box(50, 76, 24, 34, SLATE, 0, 0.12),
		box(22, 32, 24, 40, main, 0, 0.3),
		box(41, 32, 20, 40, WHITE, 0, 0.3),
		box(59, 32, 20, 40, main, 0, 0.3),
		box(78, 32, 24, 40, WHITE, 0, 0.3),
	})
end)

add("codex", BLUE, function(main, dark)
	return {
		box(52, 54, 70, 84, dark, 0, 0.14),
		box(56, 50, 62, 76, CREAM, 0, 0.1),
		box(48, 48, 66, 80, main, 0, 0.14),
		box(22, 48, 14, 80, dark, 0, 0.3),
		box(56, 46, 28, 28, GOLD, 45, 0.16),
	}
end)

add("recore", WHITE, function(main)
	local shapes = curvedArrow(50, 50, 37, 200, 320, 14, main)
	table.move(curvedArrow(50, 50, 37, 20, 140, 14, main), 1, 100, #shapes + 1, shapes)
	table.insert(shapes, box(50, 50, 30, 30, GOLD, 45, 0.2))
	return shapes
end)

add("more", WHITE, function(main)
	return { disc(16, 50, 29, main), disc(50, 50, 29, main), disc(84, 50, 29, main) }
end)

add("gear", STEEL, function(main, dark)
	return {
		box(50, 50, 24, 96, main, 0),
		box(50, 50, 24, 96, main, 45),
		box(50, 50, 24, 96, main, 90),
		box(50, 50, 24, 96, main, 135),
		disc(50, 50, 72, main),
		disc(50, 50, 36, dark),
		disc(50, 50, 22, INK),
	}
end)

add("hammer", STEEL, function(main, dark)
	return move(-5, 6, {
		line(22, 84, 66, 34, 17, WOOD),
		box(62, 30, 66, 34, main, 48, 0.24),
		box(78, 48, 18, 34, dark, 48, 0.24),
	})
end)

add("pickaxe", STEEL, function(main, dark, light)
	return move(0, -3, {
		box(50, 58, 14, 72, WOOD, 0, 0.4),
		box(28, 30, 42, 16, dark, -24, 0.4),
		box(72, 30, 42, 16, dark, 24, 0.4),
		box(50, 22, 34, 20, main, 0, 0.3),
		box(46, 18, 14, 6, light),
	})
end)

add("check", WHITE, function(main)
	return move(-1, -2, { line(20, 54, 42, 76, 20, main), line(42, 76, 82, 28, 20, main) })
end)

add("cross", WHITE, function(main)
	return { line(26, 26, 74, 74, 20, main), line(74, 26, 26, 74, 20, main) }
end)

-- A light bulb, for a tip.
add("bulb", GOLD, function(main, dark, light)
	return move(0, -2.5, {
		disc(50, 42, 70, main),
		box(50, 74, 30, 22, main, 0, 0.3),
		disc(38, 32, 20, light),
		box(50, 84, 32, 8, SLATE, 0, 0.5),
		-- By itself under the rest, so it has to be seen on a dark panel too.
		box(50, 94, 22, 8, STEEL, 0, 0.5),
		line(44, 66, 50, 50, 5, dark),
		line(56, 66, 50, 50, 5, dark),
	})
end)

-- A list, for the quest list. Its dots are all bright, as it shows on purple and navy.
add("list", WHITE, function(main)
	return {
		disc(20, 26, 16, GREEN),
		box(62, 26, 56, 12, main, 0, 0.5),
		disc(20, 50, 16, GOLD),
		box(62, 50, 56, 12, main, 0, 0.5),
		disc(20, 74, 16, CYAN),
		box(62, 74, 56, 12, main, 0, 0.5),
	}
end)

-- Points right: what a quest leads to, and the next layer.
add("next", GOLD, function(main, _, light)
	return move(-3, 0, {
		box(40, 50, 46, 22, main, 0, 0.3),
		line(54, 22, 80, 50, 22, main),
		line(80, 50, 54, 78, 22, main),
		box(36, 45, 30, 6, light, 0, 0.5),
	})
end)

-- Two chevrons, for skipping ahead.
add("skip", WHITE, function(main)
	return {
		line(22, 24, 46, 50, 15, main),
		line(46, 50, 22, 76, 15, main),
		line(52, 24, 76, 50, 15, main),
		line(76, 50, 52, 76, 15, main),
	}
end)

add("rotate", WHITE, function(main)
	return move(1.3, 3.1, curvedArrow(50, 53, 32, 20, 300, 16, main))
end)

-- Points down: a shaft, and a head that is one square turned on its corner, so that its point is sharp and nothing
-- crosses inside it. The point is at the very bottom edge.
add("pointer", GOLD, function(main, _, light)
	return {
		box(50, 26, 32, 44, main, 0, 0.2),
		box(50, 64, 48, 48, main, 45, 0.06),
		box(42, 24, 8, 28, light, 0, 0.5),
	}
end)

add("trash", WHITE, function(main, dark)
	return {
		box(50, 12, 26, 14, dark),
		box(50, 62, 60, 64, main, 0, 0.16),
		box(50, 24, 82, 16, main, 0, 0.4),
		box(37, 64, 8, 38, dark, 0, 0.5),
		box(50, 64, 8, 38, dark, 0, 0.5),
		box(63, 64, 8, 38, dark, 0, 0.5),
	}
end)

-- A broom: a slanted handle, a band, and a fan of bristles.
add("broom", WHITE, function(main, dark)
	return move(6.5, -2.7, {
		line(78, 10, 52, 52, 10, main),
		box(46, 58, 30, 12, dark, -32, 0.3),
		line(42, 62, 14, 90, 9, main),
		line(46, 64, 26, 94, 9, main),
		line(50, 66, 40, 96, 9, main),
		line(38, 60, 8, 80, 9, main),
	})
end)

add("pause", WHITE, function(main)
	return { box(34, 50, 20, 64, main, 0, 0.3), box(66, 50, 20, 64, main, 0, 0.3) }
end)

-- A triangle pointing right.
add("play", WHITE, function(main)
	return move(-3.8, 0, {
		line(30, 18, 30, 82, 18, main),
		line(30, 18, 80, 50, 18, main),
		line(30, 82, 80, 50, 18, main),
		box(44, 50, 26, 40, main, 0, 0.2),
	})
end)

-- Four arrows out from the middle, with heads set apart from each other so the outline doesn't fill them in.
add("move", WHITE, function(main)
	return {
		box(50, 50, 14, 62, main),
		box(50, 50, 62, 14, main),
		line(50, 7, 37, 21, 15, main),
		line(50, 7, 63, 21, 15, main),
		line(50, 93, 37, 79, 15, main),
		line(50, 93, 63, 79, 15, main),
		line(7, 50, 21, 37, 15, main),
		line(7, 50, 21, 63, 15, main),
		line(93, 50, 79, 37, 15, main),
		line(93, 50, 79, 63, 15, main),
	}
end)

add("upgrade", WHITE, function(main)
	return {
		line(50, 20, 22, 46, 18, main),
		line(50, 20, 78, 46, 18, main),
		line(50, 54, 22, 80, 18, main),
		line(50, 54, 78, 80, 18, main),
	}
end)

-- The green arrow in Core Boost's art, to put over another picture: a solid head on a shaft, light on the left half and
-- dark on the right. The head is rows of boxes inside its two slanted edges: none reaches past an edge.
add("boost_arrow", GREEN, function(main, _, light)
	local shade = hex("1FA845")
	return {
		line(50, 12.4, 25.5, 42.3, 5, main),
		line(50, 12.4, 74.5, 42.3, 5, shade),
		box(48.4, 15.5, 3.2, 5, main, 0, 0),
		box(46.75, 20.25, 6.5, 7, main, 0, 0),
		box(44, 27.25, 12, 8, main, 0, 0),
		box(41, 34.5, 18, 7.5, main, 0, 0),
		box(38.25, 41.25, 23.5, 7, main, 0, 0),
		box(43.5, 67, 13, 49, main, 0, 0.08),
		box(53.25, 20.25, 6.5, 7, shade, 0, 0),
		box(56, 27.25, 12, 8, shade, 0, 0),
		box(59, 34.5, 18, 7.5, shade, 0, 0),
		box(61.75, 41.25, 23.5, 7, shade, 0, 0),
		box(56.5, 67, 13, 49, shade, 0, 0.08),
		line(45, 21.5, 33, 36, 4, light),
	}
end)

add("undo", WHITE, function(main)
	return move(1, -4, curvedArrow(54, 54, 30, 100, -150, 16, main))
end)

add("copy", WHITE, function(main, dark)
	return { box(62, 38, 50, 56, dark, 0, 0.18), box(40, 60, 50, 56, main, 0, 0.18) }
end)

add("lock", GOLD, function(main, dark)
	return { ring(50, 36, 50, 11, STEEL), box(50, 66, 70, 52, main), disc(50, 60, 18, dark), box(50, 72, 8, 20, dark) }
end)

add("backpack", ORANGE, function(main, dark, light)
	return {
		ring(50, 20, 32, 9, dark),
		box(16, 64, 16, 40, dark, 0, 0.4),
		box(84, 64, 16, 40, dark, 0, 0.4),
		box(50, 58, 66, 74, main, 0, 0.34),
		box(50, 76, 46, 30, light),
		box(50, 70, 14, 10, dark),
	}
end)

add("clock", WHITE, function(main, dark)
	return {
		disc(50, 50, 88, BLUE),
		disc(50, 50, 66, main),
		line(50, 50, 50, 30, 9, INK),
		line(50, 50, 64, 56, 9, INK),
		disc(50, 50, 10, dark),
	}
end)

add("meteor", ORANGE, function(main, dark, light)
	return {
		line(14, 12, 60, 58, 15, GOLD),
		line(38, 10, 70, 48, 11, RED),
		line(10, 38, 48, 70, 11, RED),
		disc(64, 64, 60, main),
		disc(58, 58, 18, light),
		disc(74, 72, 14, dark),
	}
end)

add("bolt", GOLD, function(main)
	return { line(62, 10, 38, 50, 20, main), line(34, 52, 66, 48, 18, main), line(60, 50, 38, 90, 18, main) }
end)

-- Two people, one nearer, for Friend Boost.
add("friends", WHITE, function(main)
	return {
		disc(76, 34, 26, CYAN),
		-- Round shoulders, and a flat foot.
		box(76, 69, 32, 30, CYAN, 0, 0.5),
		box(76, 77, 32, 18, CYAN, 0, 0.15),
		disc(31, 28, 34, main),
		box(31, 68, 48, 36, main, 0, 0.5),
		box(31, 77, 48, 18, main, 0, 0.15),
	}
end)

add("trophy", GOLD, function(main, dark, light)
	return {
		ring(26, 34, 34, 8, dark),
		ring(74, 34, 34, 8, dark),
		box(50, 36, 50, 54, main, 0, 0.3),
		box(50, 66, 14, 20, dark),
		box(50, 84, 48, 18, main),
		box(42, 30, 10, 26, light, 0, 0.5),
	}
end)

add("book", GREEN, function(main, dark)
	return move(0, -2.9, {
		box(50, 56, 90, 66, dark, 0, 0.14),
		box(29, 50, 42, 64, CREAM, -4, 0.1),
		box(71, 50, 42, 64, WHITE, 4, 0.1),
		line(18, 40, 38, 38, 6, main),
		line(18, 54, 38, 52, 6, main),
		line(62, 38, 82, 40, 6, main),
		line(62, 52, 82, 54, 6, main),
	})
end)

-- Rarity symbols ------------------------------------------------------------

add("circle", hex("AEB9C7"), function(main)
	return { disc(50, 50, 74, main) }
end)

add("triangle", GREEN, function(main)
	return { glyph("▲", 50, 46, 92, main) }
end)

add("diamond", BLUE, function(main, _, light)
	return { box(50, 50, 60, 60, main, 45, 0.12), box(44, 42, 20, 20, light, 45, 0.12) }
end)

add("hexagon", PURPLE, function(main)
	return {
		box(50, 50, 44, 76, main, 0, 0.06),
		box(50, 50, 44, 76, main, 60, 0.06),
		box(50, 50, 44, 76, main, 120, 0.06),
	}
end)

add("star", GOLD, function(main)
	return { glyph("★", 50, 46, 100, main) }
end)

add("burst", RED, function(main, _, light)
	return {
		box(50, 50, 62, 62, main, 0, 0.08),
		box(50, 50, 62, 62, main, 30, 0.08),
		box(50, 50, 62, 62, main, 60, 0.08),
		disc(50, 50, 30, light),
	}
end)

add("crown", WHITE, function(main)
	return {
		line(18, 34, 28, 70, 18, main),
		line(82, 34, 72, 70, 18, main),
		line(50, 22, 50, 70, 22, main),
		box(50, 74, 66, 26, main, 0, 0.2),
		disc(18, 28, 17, RED),
		disc(50, 18, 17, CYAN),
		disc(82, 28, 17, GOLD),
	}
end)

-- The Shiny variant: an eight-ray starburst. The art (icon_sparkle) is used wherever it's loaded; this is its
-- stand-in.
add("sparkle", hex("8FF3FF"), function(main, _, light)
	return {
		box(50, 50, 16, 92, main, 0, 0.5),
		box(50, 50, 92, 16, main, 0, 0.5),
		box(50, 50, 14, 64, main, 45, 0.5),
		box(50, 50, 14, 64, main, -45, 0.5),
		disc(50, 50, 30, light),
	}
end)

-- Sparks, the currency: a four-point star shard. The art (icon_sparks) is used wherever it's loaded; this is its
-- stand-in.
add("sparks", BLUE, function(main, dark, light)
	return {
		box(50, 50, 46, 46, dark, 45, 0.1),
		box(50, 50, 22, 92, main, 0, 0.5),
		box(50, 50, 92, 22, main, 0, 0.5),
		box(44, 44, 14, 14, light, 45, 0.2),
	}
end)

add("heart", PURPLE, function(main)
	return { glyph("♥", 50, 47, 96, main) }
end)

-- Buildings -----------------------------------------------------------------

add("drill", ORANGE, function(main, dark, light)
	return move(0, -3.2, {
		box(50, 90, 14, 20, STEEL, 45, 0.1),
		box(50, 78, 28, 16, SLATE),
		box(50, 66, 44, 16, STEEL),
		box(50, 54, 58, 16, SLATE),
		box(50, 28, 70, 44, dark),
		box(50, 24, 70, 38, main),
		box(40, 20, 26, 12, light, 0, 0.5),
	})
end)

add("belt", SLATE, function(main, _, light)
	return move(0, -4, {
		box(50, 70, 96, 36, main, 0, 0.5),
		disc(20, 70, 18, light),
		disc(50, 70, 18, light),
		disc(80, 70, 18, light),
		box(50, 36, 34, 32, GOLD),
		box(44, 30, 14, 8, CREAM, 0, 0.5),
	})
end)

add("forge", RED, function(main, dark)
	return move(
		0,
		4,
		with(
			{ box(74, 18, 20, 36, SLATE) },
			with(machineBlock(main, dark), {
				box(50, 62, 48, 44, INK, 0, 0.3),
				box(50, 68, 36, 30, ORANGE, 0, 0.4),
				box(50, 74, 20, 18, GOLD, 0, 0.4),
			})
		)
	)
end)

add("bridge", PURPLE, function(main, dark, light)
	return move(0, -9, {
		box(50, 78, 34, 30, SLATE),
		box(16, 66, 22, 52, dark),
		box(84, 66, 22, 52, dark),
		box(50, 40, 94, 30, main, 0, 0.4),
		line(36, 40, 60, 40, 9, light),
		line(52, 32, 62, 40, 8, light),
		line(52, 48, 62, 40, 8, light),
	})
end)

add("splitter", BLUE, function(main, _, light)
	return {
		line(50, 86, 50, 52, 22, main),
		line(50, 52, 22, 22, 22, main),
		line(50, 52, 78, 22, 22, main),
		disc(50, 54, 34, light),
		disc(20, 20, 24, GOLD),
		disc(80, 20, 24, GOLD),
	}
end)

add("cracker", PURPLE, function(main, dark, light)
	return move(
		0,
		3,
		with(
			geode(PINK, main, light),
			{ line(46, 14, 56, 34, 8, INK), line(56, 34, 46, 46, 8, INK), box(50, 10, 40, 14, dark) }
		)
	)
end)

add("cash_portal", GREEN, function(main, dark, light)
	return { disc(50, 50, 92, main), disc(50, 50, 68, dark), glyph("$", 50, 50, 66, light) }
end)

add("lift", CYAN, function(main, dark)
	return {
		box(50, 50, 66, 94, dark, 0, 0.16),
		box(50, 50, 46, 80, INK, 0, 0.16),
		line(50, 24, 34, 40, 13, main),
		line(50, 24, 66, 40, 13, main),
		line(50, 54, 34, 70, 13, main),
		line(50, 54, 66, 70, 13, main),
	}
end)

add("assembler", PINK, function(main, dark)
	return move(
		0,
		-5,
		with(machineBlock(main, dark), {
			box(50, 50, 16, 56, GOLD),
			box(50, 50, 16, 56, GOLD, 60),
			box(50, 50, 16, 56, GOLD, 120),
			disc(50, 50, 40, GOLD),
			disc(50, 50, 18, INK),
		})
	)
end)

add("generator", GOLD, function(main, dark)
	return move(
		0,
		-4.5,
		with(
			machineBlock(COAL, SLATE),
			{ line(58, 22, 42, 50, 14, main), line(42, 50, 60, 50, 14, main), line(58, 52, 44, 80, 14, dark) }
		)
	)
end)

add("sorter", MINT, function(main, dark)
	return move(0, -4, {
		line(20, 22, 50, 54, 20, main),
		line(80, 22, 50, 54, 20, main),
		box(50, 24, 76, 20, main, 0, 0.5),
		line(50, 54, 50, 88, 20, dark),
	})
end)

-- A tube end: a ring with an arrow into it (in) or out of it (out).
local function tube(isIn: boolean): Draw
	return function(main, dark, light)
		local tip, tail = if isIn then 30 else 14, if isIn then 86 else 64
		return move(0, if isIn then 7.1 else 18.1, {
			ring(50, 30, 70, 14, main),
			disc(50, 30, 34, dark),
			line(50, tail, 50, tip + 20, 16, light),
			line(50, tip, 34, tip + 18, 14, light),
			line(50, tip, 66, tip + 18, 14, light),
		})
	end
end

add("tube_in", PURPLE, tube(true))
add("tube_out", PINK, tube(false))

add("core", GOLD, function(main, dark, light)
	return move(0, -1.6, {
		box(50, 90, 16, 16, light, 45, 0.1),
		box(50, 80, 26, 16, dark),
		box(50, 68, 42, 16, main),
		box(50, 56, 58, 16, dark),
		box(50, 26, 78, 48, main),
		box(50, 26, 50, 26, INK, 0, 0.5),
		box(50, 26, 38, 14, CYAN, 0, 0.5),
	})
end)

-- Items ---------------------------------------------------------------------

add("ore", GOLD, ore)
add("bar", GOLD, bar)
add("gem", CYAN, gem)

local ITEMS: { [string]: { draw: Draw, color: string } } = {
	sunstone_ore = { draw = ore, color = "FFB91F" },
	sunstone_bar = { draw = bar, color = "FFC931" },
	sporeglass_ore = { draw = ore, color = "3CE8A8" },
	glowglass = { draw = glass, color = "5CFFC0" },
	geode = { draw = geode, color = "FF6FC8" },
	gem_common = { draw = gem, color = "C3CEDC" },
	gem_uncommon = { draw = gem, color = "5BE36A" },
	gem_rare = { draw = gem, color = "1F8BFF" },
	gem_epic = { draw = gem, color = "B45CFF" },
	gem_legendary = { draw = gem, color = "FFD02E" },
	gem_mythic = { draw = gem, color = "FF2E5F" },
	gem_secret = { draw = gem, color = "FF9BF2" },
	prism_ore = { draw = ore, color = "38B6FF" },
	prism_lens = { draw = lens, color = "3FE0FF" },
	sun_prism = {
		draw = function(main, dark, light)
			return move(
				0,
				-3.6,
				with(
					gem(CYAN, BLUE, WHITE),
					{ box(50, 84, 70, 18, main), box(50, 92, 50, 10, dark), box(40, 82, 20, 6, light) }
				)
			)
		end,
		color = "FFC931",
	},
	glow_lantern = {
		draw = function(main, dark, light)
			return {
				ring(50, 20, 34, 9, SLATE),
				box(50, 58, 56, 64, dark),
				box(50, 58, 36, 48, main),
				disc(50, 58, 22, light),
				box(50, 30, 64, 14, SLATE),
				box(50, 88, 64, 14, SLATE),
			}
		end,
		color = "FF6FC8",
	},
	ember_ore = { draw = ore, color = "FF6A1A" },
	ember_ingot = { draw = bar, color = "FF5A2E" },
	magma_cell = { draw = lens, color = "FF7A1F" },
	heat_engine = { draw = lens, color = "FF4757" },
	voltite_ore = { draw = ore, color = "F0F53B" },
	volt_coil = { draw = lens, color = "A45CFF" },
	storm_battery = { draw = bar, color = "8B6CFF" },
	stardust = { draw = ore, color = "FF45E0" },
	bolt_crystal = { draw = gem, color = "FFF04D" },
	starsteel = { draw = bar, color = "FF7BF0" },
	pocket_star = {
		draw = function(main)
			return { disc(50, 50, 90, PURPLE), glyph("★", 50, 46, 70, main) }
		end,
		color = "FFE95C",
	},
}

for id, item in ITEMS do
	add(id, hex(item.color), item.draw)
end

local FALLBACK = "gem"

-- The shapes that make up an icon, back to front. An unknown name gets a plain gem.
function Icons.get(name: string, color: Color3?): { Shape }
	local icon = icons[name] or icons[FALLBACK]
	local main = color or icon.color
	return icon.draw(main, main:Lerp(INK, 0.38), main:Lerp(WHITE, 0.5))
end

-- The main colour an icon is drawn in, unless it's given another.
function Icons.colorOf(name: string): Color3
	return (icons[name] or icons[FALLBACK]).color
end

function Icons.exists(name: string): boolean
	return icons[name] ~= nil
end

-- Every icon drawn from shapes, by name, sorted.
function Icons.names(): { string }
	local names = {}
	for name in icons do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

export type Bounds = { left: number, top: number, right: number, bottom: number }

-- The box around what one shape draws, on the canvas, with `outline` added all round. Text isn't measured: how big a
-- glyph is drawn depends on the font, so a text shape counts as nothing.
function Icons.shapeBounds(shape: Shape, outline: number): Bounds?
	if shape.kind == "text" then
		return nil
	end
	-- A box with rounded corners, turned: its straight middle turns, and the corners add their radius all round.
	local radius = math.min(shape.corner, 0.5) * math.min(shape.width, shape.height)
	local angle = math.rad(shape.rotation)
	local cos, sin = math.abs(math.cos(angle)), math.abs(math.sin(angle))
	local halfWidth, halfHeight = shape.width / 2 - radius, shape.height / 2 - radius
	local reachX = cos * halfWidth + sin * halfHeight + radius + outline
	local reachY = sin * halfWidth + cos * halfHeight + radius + outline
	return { left = shape.x - reachX, top = shape.y - reachY, right = shape.x + reachX, bottom = shape.y + reachY }
end

-- The box around everything an icon draws, on its 100 x 100 canvas, with `outline` added all round (0 for the fills
-- alone, Icons.OUTLINE with their outline). nil when it's only text.
function Icons.bounds(name: string, outline: number): Bounds?
	local all: Bounds? = nil
	for _, shape in Icons.get(name) do
		local one = Icons.shapeBounds(shape, outline)
		if one then
			all = if all
				then {
					left = math.min(all.left, one.left),
					top = math.min(all.top, one.top),
					right = math.max(all.right, one.right),
					bottom = math.max(all.bottom, one.bottom),
				}
				else one
		end
	end
	return all
end

return Icons
