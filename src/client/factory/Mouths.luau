--!strict
-- The marks that show where things go into a building and where they come out, drawn the same way on every machine,
-- on the Core and on the ghosts, from what the simulation takes on each side (see Openings).
--
-- A way in is a dark doorway as wide as a belt, framed in blue, with an arrowhead on its lintel pointing in. A way out
-- is an open amber gate a little lower, with an arrowhead on its lintel pointing out, high over the belt where no
-- belt's chevrons can be taken for it, and another on the deck just past it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local LanePath = require(script.Parent.LanePath)
local Openings = require(script.Parent.Openings)
local Pieces = require(script.Parent.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- A part, and where it goes from the middle of the footprint on the floor, facing north.
export type Made = { part: BasePart, offset: CFrame }

local Mouths = {}

Mouths.TAKE = Colors.of(Visuals.openings.take)
Mouths.GIVE = Colors.of(Visuals.openings.give)
-- On every part made here, so that a ghost's tint leaves the two colours alone.
Mouths.ATTRIBUTE = "Opening"

local CELL = WorldConfig.CELL
local THROAT = Colors.of(Visuals.openings.throat)
-- A belt's rails are this far from its middle. The posts are a little thicker than a rail, so that the two never share
-- a face.
local RAIL_X, RAIL_THICK = 1.66, 0.42
-- How far the frame stands out past the edge of the footprint, and how deep it is.
local PROUD, DEEP = 0.18, 0.6
-- The doorway: from the belt's deck up to the lintel.
local DOOR_TOP, LINTEL = 2.45, 0.4
-- A way out's gate: its cheeks carry on a belt's rails, up to a lintel that clears anything riding the belt.
local GATE_TOP, GATE_LINTEL = 2.1, 0.32
-- Big enough to read as an arrow from where the camera usually is, not a speck.
local ARROW = 1.1
local ARROW_THICK = 0.14
-- A way out's arrowhead: how far past the cheeks it starts, and how far over a belt's deck it floats.
local OUT_ARROW_GAP, OUT_ARROW_LIFT = 0.08, 0.12

-- Turns a wedge so that its square corner points north, lying flat.
local DIAGONAL = math.sqrt(0.5)
local POINTING = CFrame.fromMatrix(
	Vector3.zero,
	Vector3.yAxis,
	Vector3.new(DIAGONAL, 0, DIAGONAL),
	Vector3.new(DIAGONAL, 0, -DIAGONAL)
)

local function turn(dir: number): CFrame
	return CFrame.Angles(0, -dir * math.pi / 2, 0)
end

local function block(list: { Made }, size: Vector3, color: Color3, material: Enum.Material, offset: CFrame)
	local part = Pieces.block(size, color, material)
	part.Name = "Opening"
	part:SetAttribute(Mouths.ATTRIBUTE, true)
	table.insert(list, { part = part :: BasePart, offset = offset })
end

-- A flat arrowhead pointing along -Z of `offset`.
local function arrowhead(list: { Made }, color: Color3, offset: CFrame)
	local wedge = Instance.new("WedgePart")
	Pieces.still(wedge, color, Enum.Material.Neon)
	wedge.Name = "Opening"
	wedge.Size = Vector3.new(ARROW_THICK, ARROW, ARROW)
	wedge:SetAttribute(Mouths.ATTRIBUTE, true)
	table.insert(list, { part = wedge :: BasePart, offset = offset * POINTING })
end

-- One side of a footprint, all of whose cells open the same way. `side` is at the middle of that edge on the floor,
-- looking out, and `cells` is how many cells long the edge is.
local function addSide(list: { Made }, side: CFrame, cells: number, way: Openings.Way)
	local half = cells * CELL / 2
	local middle = PROUD - DEEP / 2
	if way == "in" then
		local glow = Colors.glow(Visuals.openings.take)
		-- The dark of the doorway, just proud of the building's wall, from the belt's deck up.
		local tall = DOOR_TOP - LanePath.DECK
		block(
			list,
			Vector3.new(cells * CELL - 0.5, tall, 0.12),
			THROAT,
			Enum.Material.SmoothPlastic,
			side * CFrame.new(0, LanePath.DECK + tall / 2, -0.08)
		)
		block(
			list,
			Vector3.new(cells * CELL - 0.3, LINTEL, DEEP),
			glow,
			Enum.Material.Neon,
			side * CFrame.new(0, DOOR_TOP + LINTEL / 2, -middle)
		)
		-- A post at each end, and one between each two doorways, in line with the rails of the belts that come in.
		for i = 0, cells do
			local isEnd = i == 0 or i == cells
			local wide = if isEnd then RAIL_THICK else (CELL / 2 - RAIL_X) * 2 + RAIL_THICK
			local x = -half + i * CELL
			if isEnd then
				x += (if i == 0 then 1 else -1) * (CELL / 2 - RAIL_X)
			end
			block(
				list,
				Vector3.new(wide, DOOR_TOP, DEEP),
				glow,
				Enum.Material.Neon,
				side * CFrame.new(x, DOOR_TOP / 2, -middle)
			)
		end
		for i = 1, cells do
			local x = -half + (i - 0.5) * CELL
			-- Pointing in.
			arrowhead(
				list,
				Color3.new(1, 1, 1),
				side * CFrame.new(x, DOOR_TOP + LINTEL + ARROW_THICK / 2, -middle) * CFrame.Angles(0, math.pi, 0)
			)
		end
	else
		local glow = Colors.glow(Visuals.openings.give)
		for i = 0, cells do
			local isEnd = i == 0 or i == cells
			local wide = if isEnd then RAIL_THICK else (CELL / 2 - RAIL_X) * 2 + RAIL_THICK
			local x = -half + i * CELL
			if isEnd then
				x += (if i == 0 then 1 else -1) * (CELL / 2 - RAIL_X)
			end
			block(
				list,
				Vector3.new(wide, GATE_TOP, DEEP),
				glow,
				Enum.Material.Neon,
				side * CFrame.new(x, GATE_TOP / 2, -middle)
			)
		end
		block(
			list,
			Vector3.new(cells * CELL - 0.3, GATE_LINTEL, DEEP),
			glow,
			Enum.Material.Neon,
			side * CFrame.new(0, GATE_TOP + GATE_LINTEL / 2, -middle)
		)
		for i = 1, cells do
			local x = -half + (i - 0.5) * CELL
			-- Pointing out, on the lintel.
			arrowhead(
				list,
				Color3.new(1, 1, 1),
				side * CFrame.new(x, GATE_TOP + GATE_LINTEL + ARROW_THICK / 2, -middle)
			)
			-- And just past the cheeks, over a belt's deck: inside the edge, the building's body hides it.
			arrowhead(
				list,
				glow,
				side
					* CFrame.new(
						x,
						LanePath.DECK + OUT_ARROW_LIFT + ARROW_THICK / 2,
						-(PROUD + OUT_ARROW_GAP + ARROW / 2)
					)
			)
		end
	end
end

-- The parts for a list of openings round a footprint of `width` by `depth` cells. They have no parent yet.
function Mouths.build(openings: { Openings.Opening }, width: number, depth: number): { Made }
	local list: { Made } = {}
	-- Each side opens one way along its whole length, or not at all.
	local ways: { [number]: Openings.Way } = {}
	for _, opening in openings do
		ways[opening.dir] = opening.way
	end
	for dir, way in ways do
		local along = if dir % 2 == 0 then width else depth
		local out = (if dir % 2 == 0 then depth else width) * CELL / 2
		addSide(list, turn(dir) * CFrame.new(0, 0, -out), along, way :: any)
	end
	return list
end

-- The parts for a building facing `rot`.
function Mouths.of(typeId: string, rot: number, width: number, depth: number): { Made }
	return Mouths.build(Openings.of(typeId, rot), width, depth)
end

return Mouths
