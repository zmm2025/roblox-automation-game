--!strict
-- The set piece that grows out of a wall in each layer. Each takes a spot on the wall looking away from it, and stays
-- within about 12 studs of that spot at scale 1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local Shapes = require(script.Parent.Shapes)

export type Colors = {
	rock: Color3,
	wall: Color3,
	floor: Color3,
	glow: Color3,
	accent: Color3,
	accent2: Color3,
}

type Piece = (parent: Instance, spot: CFrame, scale: number, random: Random, colors: Colors) -> ()

local NEON = Enum.Material.Neon

-- A frame at `position` whose y axis is `up`.
local function standing(position: Vector3, up: Vector3): CFrame
	return CFrame.new(position) * CFrame.fromRotationBetweenVectors(Vector3.yAxis, up.Unit)
end

-- A direction leaning out from the wall: `out`, `up` and `side` are how strongly.
local function lean(spot: CFrame, out: number, up: number, side: number): Vector3
	return (spot.LookVector * out + spot.UpVector * up + spot.RightVector * side).Unit
end

local function crystals(parent: Instance, spot: CFrame, scale: number, random: Random, colors: Colors)
	local fan = {
		{ side = -0.75, tall = false, color = colors.accent2 },
		{ side = -0.2, tall = true, color = colors.glow },
		{ side = 0.3, tall = true, color = colors.accent },
		{ side = 0.8, tall = false, color = colors.glow },
	}
	for _, one in fan do
		local direction = lean(spot, 0.8, 0.7, one.side)
		Shapes.spike(
			parent,
			spot.Position + spot.RightVector * one.side * 3 * scale - direction * 2,
			direction,
			scale * (if one.tall then 3.6 else 2.6),
			scale * (if one.tall then 13 else 8) * random:NextNumber(0.85, 1.15) + 2,
			random:NextNumber(0, 6),
			{ color = one.color, material = NEON }
		)
	end
end

local function glowcaps(parent: Instance, spot: CFrame, scale: number, random: Random, colors: Colors)
	for i = 1, 2 do
		local big = i == 1
		local size = scale * (if big then 1 else 0.62)
		local base = (spot * CFrame.new(scale * (if big then -2.5 else 4), scale * (if big then 0 else -3), 0)).Position
		local direction = lean(spot, 0.75, 0.8, random:NextNumber(-0.2, 0.2))
		local tip = base + direction * 9 * size
		local cap = standing(tip, direction + Vector3.yAxis * 1.5)
		Shapes.cylinder(
			parent,
			standing((base + tip) / 2, direction),
			2 * size,
			10 * size,
			{ color = Color3.fromHex("#d8fff0") }
		)
		Shapes.dome(
			parent,
			cap,
			Vector3.new(13, 7, 13) * size,
			{ color = if big then colors.accent else colors.accent2 }
		)
		-- Glowing gills.
		Shapes.cylinder(
			parent,
			cap * CFrame.new(0, -0.7 * size, 0),
			12 * size,
			1.2 * size,
			{ color = colors.glow, material = NEON }
		)
	end
end

local function prisms(parent: Instance, spot: CFrame, scale: number, random: Random, colors: Colors)
	for i, color in { colors.accent, colors.glow, colors.accent2 } do
		local middle = i == 2
		local side = i - 2
		local length = scale * (if middle then 16 else 10)
		local direction = lean(spot, 0.6, if middle then 1.2 else 0.6, side * 0.4)
		-- A wedge on its side is a three-sided prism.
		Shapes.wedge(
			parent,
			standing(spot.Position + spot.RightVector * side * 4 * scale, direction)
				* CFrame.Angles(0, random:NextNumber(0, 6), 0)
				* CFrame.new(0, length / 2 - 2, 0)
				* CFrame.Angles(0, 0, math.pi / 2),
			Vector3.new(length, 2.8, 2.8) * Vector3.new(1, scale, scale),
			{ color = color, material = NEON }
		)
	end
end

local function lavafall(parent: Instance, spot: CFrame, scale: number, random: Random, colors: Colors)
	local height = 20 * scale
	local fall = spot * CFrame.new(0, -height / 4, -0.8)
	Shapes.block(parent, fall, Vector3.new(6 * scale, height, 1.2), { color = colors.glow, material = NEON })
	Shapes.block(
		parent,
		fall * CFrame.new(scale, 0, -0.4),
		Vector3.new(2 * scale, height, 1),
		{ color = colors.accent, material = NEON }
	)
	for _, side in { -1, 1 } do
		Shapes.spike(
			parent,
			(spot * CFrame.new(side * 4.5 * scale, -2 * scale, 2)).Position,
			lean(spot, 1, 0.9, side * 0.5),
			5 * scale,
			11 * scale,
			random:NextNumber(0, 6),
			{ color = colors.rock, material = Enum.Material.Basalt }
		)
	end
end

local function stormCoil(parent: Instance, spot: CFrame, scale: number, random: Random, colors: Colors)
	local frame = standing(spot.Position, lean(spot, 0.9, 0.5, random:NextNumber(-0.2, 0.2)))
	Shapes.cylinder(parent, frame * CFrame.new(0, 4 * scale, 0), 2 * scale, 12 * scale, { color = colors.rock })
	for i = 1, 2 do
		Shapes.cylinder(
			parent,
			frame * CFrame.new(0, (1 + 3 * i) * scale, 0),
			(6 - i) * scale,
			0.9 * scale,
			{ color = colors.accent2, material = NEON }
		)
	end
	local tip = (frame * CFrame.new(0, 11 * scale, 0)).Position
	Shapes.ball(parent, tip, 4 * scale, { color = colors.glow, material = NEON })
	-- A bolt zigzagging back towards the wall.
	local from = tip
	for i = 1, 3 do
		local sideways = if i % 2 == 0 then -3 else 3
		local offset = -spot.UpVector * 5 * i + spot.RightVector * sideways - spot.LookVector * 2 * i
		local to = tip + offset * scale
		Shapes.block(
			parent,
			CFrame.lookAt((from + to) / 2, to),
			Vector3.new(0.7 * scale, 0.7 * scale, (to - from).Magnitude + 0.5),
			{ color = colors.accent, material = NEON }
		)
		from = to
	end
end

local function stars(parent: Instance, spot: CFrame, scale: number, random: Random, colors: Colors)
	local centre = spot * CFrame.new(0, 2 * scale, -6 * scale)
	Shapes.ball(parent, centre.Position, 4.5 * scale, { color = colors.glow, material = NEON })
	-- Rainbow rays.
	local hue = random:NextNumber()
	for i = 1, 3 do
		Shapes.block(
			parent,
			centre * CFrame.Angles(0, 0, (i - 1) * math.pi / 3 + math.pi / 2),
			Vector3.new(if i == 1 then 17 else 12, 0.7, 0.7) * scale,
			{ color = Color3.fromHSV((hue + i / 3) % 1, 0.75, 1), material = NEON }
		)
	end
end

local PIECES: { Piece } = { crystals, glowcaps, prisms, lavafall, stormCoil, stars }

local Dressing = {}

-- A layer's palette as Color3s.
function Dressing.colors(layer: number): Colors
	local palette = LayerPalettes[layer]
	return {
		rock = Color3.fromHex(palette.rock),
		wall = Color3.fromHex(palette.wall),
		floor = Color3.fromHex(palette.floor),
		glow = Color3.fromHex(palette.glow),
		accent = Color3.fromHex(palette.accent),
		accent2 = Color3.fromHex(palette.accent2),
	}
end

function Dressing.place(layer: number, parent: Instance, spot: CFrame, scale: number, random: Random)
	PIECES[layer](parent, spot, scale, random, Dressing.colors(layer))
end

return Dressing
