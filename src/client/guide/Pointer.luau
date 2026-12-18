--!strict
-- What points at things in the world: an arrow that bobs over them, a beam of light, an outline on the floor, and a
-- trail of chevrons to follow. There's one of each, moved around.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Theme = require("../ui/Theme")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

export type Spot = {
	-- The middle of the outline, on the floor, and its size in studs.
	frame: CFrame,
	width: number,
	depth: number,
	-- How high over the floor the arrow points at.
	height: number,
	-- The way for a belt, if that's what it is. Otherwise the trail comes from the player.
	path: { Vector3 }?,
	-- What the arrow at the edge of the screen says while this is out of view, if anything.
	label: string?,
	-- For something that moves, such as an item on a belt: where it is now. Nil once it's gone.
	follow: (() -> Vector3?)?,
}

local Pointer = {}

local GOLD = Theme.colors.gold
local CHEVRON = Color3.fromHex("#fff27a")

-- The arrow's head and shaft, in studs, and how thick it is.
local HEAD_STUDS, HEAD_WIDTH = 2.4, 4.8
local SHAFT_STUDS, SHAFT_WIDTH = 2.3, 2.1
local THICK = 0.6
local BOB_STUDS, BOB_SECONDS = 1.1, 0.8
-- The beam of light is for finding the arrow from far off. It rises from the arrow's tail, thinner than the shaft, and
-- isn't there at all from close by, where it would only muddle the arrow's shape.
local BEAM_STUDS, BEAM_WIDTH = 34, 1.5
local BEAM_FROM, BEAM_FULL = 45, 90
local BEAM_CLEAR = 0.72
local LINE_STUDS = 0.5
local CHEVRONS = 9
local CHEVRON_GAP = 4
local CHEVRON_SPEED = 9
-- There's no trail from a player who is nearer than this.
local NEAR_STUDS = 12
local FLOAT_STUDS = 0.35

type Chevron = { left: BasePart, right: BasePart }

local folder: Folder? = nil
local arrow: { { part: BasePart, offset: CFrame } } = {}
local beam: BasePart
local lines: { BasePart } = {}
local chevrons: { Chevron } = {}

local shown: Spot? = nil
local shownAt = 0

local function newPart(parent: Instance, size: Vector3, color: Color3): Part
	local part = Pieces.block(size, color, Enum.Material.Neon)
	part.Parent = parent
	return part
end

local function build(): Folder
	local made = Instance.new("Folder")
	made.Name = "Guide"

	-- A fat arrow pointing down, seen from the front: a shaft, and a head of two wedges that meet down the middle. Its
	-- point is at the origin, and it is turned to face the camera every frame, so it never shows its edge. It is one
	-- flat shape and nothing else: a second copy behind it, for depth, showed as a second set of corners.
	local model = Instance.new("Model")
	model.Name = "Arrow"
	local function add(part: BasePart, offset: CFrame)
		part.Name = "Arrow"
		part.Parent = model
		table.insert(arrow, { part = part, offset = offset })
	end
	add(
		Pieces.block(Vector3.new(SHAFT_WIDTH, SHAFT_STUDS, THICK), GOLD, Enum.Material.Neon),
		CFrame.new(0, HEAD_STUDS + SHAFT_STUDS / 2, 0)
	)
	for _, side in { -1, 1 } do
		-- Half of the head: a wedge with its square corner at the top of the head, in the middle. A wedge is full
		-- height at its back (+z) and slopes down to nothing at its front, so its back edge goes up the middle of
		-- the arrow and its slope runs from the point out to the side.
		local wedge = Instance.new("WedgePart")
		Pieces.still(wedge, GOLD, Enum.Material.Neon)
		wedge.Size = Vector3.new(THICK, HEAD_STUDS, HEAD_WIDTH / 2)
		add(
			wedge,
			CFrame.fromMatrix(
				Vector3.new(side * HEAD_WIDTH / 4, HEAD_STUDS / 2, 0),
				Vector3.new(0, 0, -side),
				Vector3.new(0, -1, 0),
				Vector3.new(-side, 0, 0)
			)
		)
	end
	-- So it shows up against anything, and through it.
	local outline = Instance.new("Highlight")
	outline.OutlineColor = Theme.colors.ink
	outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	outline.FillColor = GOLD
	outline.FillTransparency = 0.15
	outline.Parent = model
	model.Parent = made

	beam = newPart(made, Vector3.new(BEAM_STUDS, BEAM_WIDTH, BEAM_WIDTH), GOLD);
	(beam :: Part).Shape = Enum.PartType.Cylinder
	beam.Transparency = 1
	for side = 1, 4 do
		lines[side] = newPart(made, Vector3.one, GOLD)
	end
	for index = 1, CHEVRONS do
		local size = Vector3.new(0.7, 0.2, 2.2)
		chevrons[index] = { left = newPart(made, size, CHEVRON), right = newPart(made, size, CHEVRON) }
	end
	return made
end

-- Puts the arrow over the spot, and the beam on its tail.
local function placeArrow(spot: Spot, clock: number)
	local camera = workspace.CurrentCamera
	local tip = spot.frame.Position + Vector3.yAxis * spot.height
	local bob = if Comfort.still() then 0.5 else math.abs(math.sin(clock / BOB_SECONDS * math.pi))
	local at = tip + Vector3.yAxis * (0.8 + BOB_STUDS * bob)
	-- Square on to the camera, upright as far as it can be, so it reads as an arrow from any angle.
	local toCamera = camera.CFrame.Position - at
	local flat = toCamera * Vector3.new(1, 0, 1)
	local frame = if flat.Magnitude > 0.1
		then CFrame.lookAt(at, at + toCamera)
		else CFrame.lookAt(at, at + toCamera, camera.CFrame.UpVector)
	for _, piece in arrow do
		piece.part.CFrame = frame * piece.offset
	end

	local tail = frame * Vector3.new(0, HEAD_STUDS + SHAFT_STUDS, 0)
	local far = math.clamp((toCamera.Magnitude - BEAM_FROM) / (BEAM_FULL - BEAM_FROM), 0, 1)
	local flicker = if Comfort.still() then 0 else 0.06 * math.sin(clock * 5)
	beam.CFrame = CFrame.new(tail + Vector3.yAxis * BEAM_STUDS / 2) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Transparency = 1 - (1 - BEAM_CLEAR - flicker) * far
end

local function placeLines(spot: Spot, clock: number)
	local beat = if Comfort.still() then 0 else 0.5 + 0.5 * math.sin(clock * 6)
	local width, depth = spot.width + beat * 0.9, spot.depth + beat * 0.9
	local floor = spot.frame * CFrame.new(0, FLOAT_STUDS, 0)
	for side, part in lines do
		local isLong = side <= 2
		local sign = if side % 2 == 0 then 1 else -1
		part.Size = if isLong
			then Vector3.new(width + LINE_STUDS, 0.3, LINE_STUDS)
			else Vector3.new(LINE_STUDS, 0.3, depth + LINE_STUDS)
		part.CFrame = floor
			* (if isLong then CFrame.new(0, 0, sign * depth / 2) else CFrame.new(sign * width / 2, 0, 0))
		part.Transparency = 0.35 * beat
	end
end

local function hideChevrons(from: number)
	for index = from, CHEVRONS do
		chevrons[index].left.Transparency = 1
		chevrons[index].right.Transparency = 1
	end
end

-- The points to lead the player along.
local function trailOf(spot: Spot): { Vector3 }?
	if spot.path then
		return spot.path
	end
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if root == nil then
		return nil
	end
	local to = spot.frame.Position
	local from = Vector3.new(root.Position.X, to.Y, root.Position.Z)
	local away = to - from
	local stop = away.Magnitude - math.max(spot.width, spot.depth) / 2
	if stop < NEAR_STUDS - 4 or math.abs(root.Position.Y - to.Y) > 20 then
		return nil
	end
	return { from + away.Unit * 4, from + away.Unit * stop }
end

local function placeChevrons(spot: Spot, clock: number)
	local points = trailOf(spot)
	if points == nil then
		hideChevrons(1)
		return
	end
	local lengths, total = {}, 0
	for index = 1, #points - 1 do
		lengths[index] = (points[index + 1] - points[index]).Magnitude
		total += lengths[index]
	end
	local gap = math.max(CHEVRON_GAP, total / CHEVRONS)
	local offset = if Comfort.still() then 0 else (clock * CHEVRON_SPEED) % gap
	local used = 0
	for index = 1, CHEVRONS do
		local along = offset + (index - 1) * gap
		if along > total then
			break
		end
		local leg, rest = 1, along
		while leg < #lengths and rest > lengths[leg] do
			rest -= lengths[leg]
			leg += 1
		end
		local from, to = points[leg], points[leg + 1]
		if lengths[leg] < 0.1 then
			continue
		end
		used += 1
		local at = CFrame.lookAt(from:Lerp(to, math.min(rest / lengths[leg], 1)), to + (to - from))
			* CFrame.new(0, FLOAT_STUDS, 0)
		-- They fade in at one end and out at the other.
		local edge = math.min(along, total - along) / 3
		local transparency = 1 - math.clamp(edge, 0, 1) * 0.9
		local chevron = chevrons[used]
		for side, part in { [-1] = chevron.left, [1] = chevron.right } do
			part.CFrame = at * CFrame.Angles(0, side * math.rad(42), 0) * CFrame.new(side * 0.1, 0, 0.75)
			part.Transparency = transparency
		end
	end
	hideChevrons(used + 1)
end

local function frame()
	local spot = shown
	if spot == nil or workspace.CurrentCamera == nil then
		return
	end
	local follow = spot.follow
	local now = if follow then follow() else nil
	if now then
		spot.frame = CFrame.new(now)
	end
	local clock = os.clock() - shownAt
	placeArrow(spot, clock)
	placeLines(spot, clock)
	placeChevrons(spot, clock)
end

-- Points at something, or at nothing with nil.
function Pointer.show(spot: Spot?)
	if spot and (shown == nil or (shown.frame.Position - spot.frame.Position).Magnitude > 0.5) then
		shownAt = os.clock()
	end
	shown = spot
	local made = folder
	if made then
		made.Parent = if spot then workspace else nil
	end
end

-- Where it's pointing.
function Pointer.at(): Vector3?
	return if shown then shown.frame.Position + Vector3.yAxis * shown.height else nil
end

-- What the arrow at the edge of the screen says while what it points at is out of view.
function Pointer.label(): string?
	return if shown then shown.label else nil
end

-- A block of cells on a floor.
function Pointer.cells(plotIndex: number, floor: number, x: number, z: number, width: number, depth: number): Spot
	return {
		frame = WorldConfig.cellToWorld(plotIndex, floor, x + (width - 1) / 2, z + (depth - 1) / 2),
		width = width * WorldConfig.CELL,
		depth = depth * WorldConfig.CELL,
		height = 5,
	}
end

function Pointer.start()
	folder = build()
	RunService.PreRender:Connect(frame)
end

return Pointer
