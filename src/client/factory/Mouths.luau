--!strict
-- The marks that show where things go into a building and where they come out, drawn the same way on every machine,
-- on the Core and on the ghosts, from what the simulation takes on each side (see Openings).
--
-- A way in is a slot for each cell of a side: a dark mouth as wide as a belt, in a thin blue rim that lines up with the
-- belt's rails. It is quiet until a belt feeds it, then lights up, and goes loud, with an arrowhead pointing in, while
-- the player builds next to it and on a ghost. A way out is an open amber gate a little lower, with an arrowhead on
-- its lintel pointing out, high over the belt where no belt's chevrons can be taken for it, and another on the deck
-- just past it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local LanePath = require(script.Parent.LanePath)
local Layout = require(script.Parent.Layout)
local Openings = require(script.Parent.Openings)
local Pieces = require(script.Parent.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- A part, and where it goes from the middle of the footprint on the floor, facing north.
export type Made = { part: BasePart, offset: CFrame }

local Mouths = {}

Mouths.TAKE = Colors.of(Visuals.openings.take)
Mouths.GIVE = Colors.of(Visuals.openings.give)
-- A way in's rim, lit and quiet.
-- Lit, a little paler than `take`, so that it still stands out on the blue floors of the deeper layers.
Mouths.TAKE_GLOW = Colors.scale(Colors.of(Visuals.openings.lit), 0.85)
Mouths.TAKE_QUIET = Colors.of(Visuals.openings.quiet)
-- On every part made here, so that a ghost's tint leaves the two colours alone.
Mouths.ATTRIBUTE = "Opening"

local CELL = WorldConfig.CELL
local THROAT = Colors.of(Visuals.openings.throat)
-- A belt's rails are this far from its middle. The posts are a little thicker than a rail, so that the two never share
-- a face.
local RAIL_X, RAIL_THICK = 1.66, 0.42
-- How far the frame stands out past the edge of the footprint, and how deep it is.
local PROUD, DEEP = 0.18, 0.6
-- A way in: how tall its mouth is, how thick the rim over it, and the lit strip along its floor.
local SLOT_TOP, RIM, SILL = 1.75, 0.24, 0.1
-- How deep a way in's rim is: shallower than a gate, so that a quiet one sits close to the wall.
local SLOT_DEEP = 0.36
-- The inside of a lit way in: a deep blue glow, so that the mouth reads as open.
local THROAT_LIT = Colors.scale(Colors.of(Visuals.openings.take), 0.32)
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

-- How a way in is drawn: "quiet" when nothing feeds it, "fed" when something does, and "loud" while the player is
-- building next to it, or on a ghost.
export type State = "quiet" | "fed" | "loud"

-- What each part of a way in is, so that it can be woken and put back.
local ROLE = "OpeningRole"
local FED = "OpeningFed"

-- Sets a part of a way in to how it looks in a state.
local function paint(part: BasePart, state: State)
	local role = part:GetAttribute(ROLE)
	local isLit = state ~= "quiet"
	if role == "rim" then
		part.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Color = if isLit then Mouths.TAKE_GLOW else Mouths.TAKE_QUIET
	elseif role == "mouth" then
		part.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Color = if isLit then THROAT_LIT else THROAT
	elseif role == "sill" then
		part.Transparency = if isLit then 0 else 1
	elseif role == "arrow" then
		part.Transparency = if state == "loud" then 0 else 1
	end
end

-- A part of one way in, in its state.
local function slotPart(list: { Made }, part: BasePart, role: string, state: State, offset: CFrame)
	part.Name = "Opening"
	part:SetAttribute(Mouths.ATTRIBUTE, true)
	part:SetAttribute(ROLE, role)
	part:SetAttribute(FED, state == "fed")
	paint(part, state)
	table.insert(list, { part = part, offset = offset })
end

-- One way in: a dark mouth as wide as a belt, from the floor to over anything that rides one, in a thin blue rim
-- whose sides carry on a belt's rails, so that a belt plugs into it. Lit, a strip glows along its floor at the height
-- of the belt's deck; loud, an arrowhead on its lintel points in. `at` is at the middle of the cell's edge on the
-- floor, looking out.
local function addSlot(list: { Made }, at: CFrame, state: State)
	local middle = PROUD - SLOT_DEEP / 2
	local outer = (RAIL_X + RAIL_THICK / 2) * 2
	-- The dark inside, just proud of the building's wall.
	slotPart(
		list,
		Pieces.block(Vector3.new(outer - 0.1, SLOT_TOP, 0.12), THROAT, Enum.Material.SmoothPlastic),
		"mouth",
		state,
		at * CFrame.new(0, SLOT_TOP / 2, -0.08)
	)
	for _, side in { -1, 1 } do
		slotPart(
			list,
			Pieces.block(Vector3.new(RAIL_THICK, SLOT_TOP, SLOT_DEEP), Mouths.TAKE_QUIET),
			"rim",
			state,
			at * CFrame.new(side * RAIL_X, SLOT_TOP / 2, -middle)
		)
	end
	slotPart(
		list,
		Pieces.block(Vector3.new(outer, RIM, SLOT_DEEP), Mouths.TAKE_QUIET),
		"rim",
		state,
		at * CFrame.new(0, SLOT_TOP + RIM / 2, -middle)
	)
	slotPart(
		list,
		Pieces.block(Vector3.new(RAIL_X * 2 - RAIL_THICK, SILL, SLOT_DEEP + 0.1), Mouths.TAKE_GLOW, Enum.Material.Neon),
		"sill",
		state,
		at * CFrame.new(0, LanePath.DECK - SILL / 2, -middle - 0.05)
	)
	local wedge = Instance.new("WedgePart")
	Pieces.still(wedge, Color3.new(1, 1, 1), Enum.Material.Neon)
	wedge.Size = Vector3.new(ARROW_THICK, ARROW, ARROW)
	-- Pointing in.
	slotPart(
		list,
		wedge,
		"arrow",
		state,
		at * CFrame.new(0, SLOT_TOP + RIM + ARROW_THICK / 2, -middle) * CFrame.Angles(0, math.pi, 0) * POINTING
	)
end

-- One side of a footprint, all of whose cells open the same way. `side` is at the middle of that edge on the floor,
-- looking out, and `cells` is how many cells long the edge is. `states` has how each cell's way in is drawn, from the
-- left as seen from outside.
local function addSide(list: { Made }, side: CFrame, cells: number, way: Openings.Way, states: { State })
	local half = cells * CELL / 2
	local middle = PROUD - DEEP / 2
	if way == "in" then
		for i = 1, cells do
			addSlot(list, side * CFrame.new(-half + (i - 0.5) * CELL, 0, 0), states[i] or "quiet")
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

-- The parts for a list of openings round a footprint of `width` by `depth` cells. They have no parent yet. `fed` has
-- the ways in that something feeds, by Layout.slot, and `loud` draws every way in loud.
function Mouths.build(
	openings: { Openings.Opening },
	width: number,
	depth: number,
	fed: { [string]: boolean }?,
	loud: boolean?
): { Made }
	local list: { Made } = {}
	-- Each side opens one way along its whole length, or not at all.
	local ways: { [number]: Openings.Way } = {}
	local states: { [number]: { State } } = {}
	for _, opening in openings do
		local dir = opening.dir
		ways[dir] = opening.way
		-- Which cell along the side this is, counted the way addSide counts them.
		local middle =
			Vector3.new((opening.x + 0.5) * CELL - width * CELL / 2, 0, (opening.z + 0.5) * CELL - depth * CELL / 2)
		local along = if dir % 2 == 0 then width else depth
		local across = turn(dir):VectorToObjectSpace(middle).X
		local index = math.round((across + along * CELL / 2) / CELL + 0.5)
		local row = states[dir] or {}
		states[dir] = row
		local isFed = fed ~= nil and fed[Layout.slot(opening)] == true
		row[index] = if loud then "loud" elseif isFed then "fed" else "quiet"
	end
	for dir, way in ways do
		local along = if dir % 2 == 0 then width else depth
		local out = (if dir % 2 == 0 then depth else width) * CELL / 2
		addSide(list, turn(dir) * CFrame.new(0, 0, -out), along, way :: any, states[dir])
	end
	return list
end

-- The parts for a building facing `rot`, with the ways in that something feeds.
function Mouths.of(typeId: string, rot: number, width: number, depth: number, fed: { [string]: boolean }?): { Made }
	return Mouths.build(Openings.of(typeId, rot), width, depth, fed)
end

-- Draws every way in of a building's model loud, while the player builds next to it, or as it was again.
function Mouths.wake(model: Model, isAwake: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute(ROLE) ~= nil then
			paint(part, if isAwake then "loud" elseif part:GetAttribute(FED) == true then "fed" else "quiet")
		end
	end
end

return Mouths
