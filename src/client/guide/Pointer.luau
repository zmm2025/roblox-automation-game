--!strict
-- What points at things in the world: an arrow that bobs over them, an outline on the floor, and a trail of chevrons
-- to follow. There's one of each, moved around. Where the arrow can't be seen, or something stands in front of the thing,
-- the thing itself glows instead: see Sign.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Sign = require(script.Parent.Sign)
local SpotGlow = require(script.Parent.SpotGlow)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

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
	-- The building it is, to glow when the arrow can't show it.
	building: { plotIndex: number, id: number }?,
	-- For a place on the floor or on a belt: the arrow's tip ends just over it, whatever stands beside it.
	isLow: boolean?,
}

local Pointer = {}

local GOLD = Theme.colors.gold
local CHEVRON = Color3.fromHex("#fff27a")

local BOB_STUDS = 1.1
-- The bars round the spot, at the dim and the bright end of a breath: how thick, and how see-through. They grow outwards.
local BAR_DIM, BAR_BRIGHT = 0.5, 0.8
local BAR_SEEN_DIM = 0.35
local CHEVRONS = 9
local CHEVRON_GAP = 4
local CHEVRON_SPEED = 9
-- There's no trail from a player who is nearer than this.
local NEAR_STUDS = 12
local FLOAT_STUDS = 0.35
-- How far over the floor to look for what's under the arrow, how much room to leave over its top, and how often to look.
local CLEAR_REACH = 16
local CLEAR_GAP = 0.6
local MEASURE_SECONDS = 0.25
-- Past the edge of something too tall to float over, such as the Core's column, by this much.
local SIDE_GAP = 2
-- About how wide the arrow is: anything this close under it counts, so it clears what stands beside a small spot too.
local ARROW_STUDS = 5
-- For a place on the floor or a belt: how high the tip is, clear of what lies on a belt, how much of the place to look over,
-- in its middle, and how high something there has to be to count as standing on it.
local LOW_STUDS = 2
local LOW_LOOK = 0.4
local LOW_MOST = 3.2
-- The middle of each quarter of a spot, as shares of its size, to look for a belt on it.
local QUARTERS = { { -0.25, -0.25 }, { 0.25, -0.25 }, { -0.25, 0.25 }, { 0.25, 0.25 } }
-- How high over the floor the bars go where a belt lies on the spot, to clear its rails.
local OVER_BELT = 1.1
-- Where on the thing to look at from the camera, as shares of its size from its middle and in studs over the floor, and how
-- many of those have to have something in front of them for it to be hidden.
local LOOKS = { { 0, 0 }, { -0.35, -0.35 }, { 0.35, -0.35 }, { -0.35, 0.35 }, { 0.35, 0.35 } }
local LOOK_UP, LOOK_UP_LOW = 4, 0.8
local HIDDEN_FROM = 3
-- A ray that gets this much of the way to it has got there.
local NEARLY = 0.97
-- What lies flat hides nothing.
local FLAT: { [string]: boolean } = { belt = true, bridge = true, splitter = true, sorter = true }

type Chevron = { left: BasePart, right: BasePart }

local folder: Folder? = nil
local arrow: { { part: BasePart, offset: CFrame, transparency: number } } = {}
local lines: { BasePart } = {}
local bars: Model? = nil
local chevrons: { Chevron } = {}

local shown: Spot? = nil
local shownAt = 0
-- What stands on the spot: how high its top is over the floor, and whether it's too tall to float over.
local clearTop: number? = nil
local tooTall = false
local measuredAt = -math.huge
-- Whether a belt or the like lies on it, something stands in front of it, and it glows.
local isOnFlat = false
local isHidden = false
local isGlowing = false

local function newPart(parent: Instance, size: Vector3, color: Color3): Part
	local part = Pieces.block(size, color, Enum.Material.Neon)
	part.Parent = parent
	return part
end

local function build(): Folder
	local made = Instance.new("Folder")
	made.Name = "Guide"

	-- One continuous bevel follows the HUD pointer. The pivot is the bottom of its tip. Its light and dark sides are in
	-- its paint, and it gives its own light, so that it is the same gold in every layer: lit by the layer, the gold went
	-- olive under Glowcap Hollow's green and brown on its shaded side.
	local model = Instance.new("Model")
	model.Name = "Arrow"
	for _, piece in Pieces.of(Visuals.guidePointer) do
		local part = piece.part:Clone()
		if piece.role == "Body" then
			local light = Visuals.guidePointerLight
			part.Material = Enum.Material.Neon
			part.Color = Color3.new(part.Color.R * light, part.Color.G * light, part.Color.B * light)
		end
		part.Parent = model
		table.insert(arrow, { part = part, offset = piece.offset, transparency = part.Transparency })
	end
	-- No highlight or outline: it floats clear over what it points at, so nothing it points at hides it.
	model.Parent = made
	SpotGlow.make(made)

	local round = Instance.new("Model")
	round.Name = "Bars"
	for side = 1, 4 do
		lines[side] = newPart(round, Vector3.one, GOLD)
	end
	round.Parent = made
	bars = round
	for index = 1, CHEVRONS do
		local size = Vector3.new(0.7, 0.2, 2.2)
		chevrons[index] = { left = newPart(made, size, CHEVRON), right = newPart(made, size, CHEVRON) }
	end
	return made
end

-- The highest top over the floor of anything standing on the spot, other than this and the players. Nil for nothing.
local function measure(spot: Spot): (number?, boolean)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip: { Instance } = {}
	if folder then
		table.insert(skip, folder)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skip, player.Character)
		end
	end
	params.FilterDescendantsInstances = skip
	local floorY = spot.frame.Position.Y
	-- A little inside a big spot, so the walls and things in the next cells don't count, but as wide as the arrow at
	-- least, so it clears a building beside a single cell that it points at.
	-- Not so for a place on the floor, where the arrow goes down beside what stands there.
	local size = if spot.isLow
		then Vector3.new(spot.width * LOW_LOOK, CLEAR_REACH, spot.depth * LOW_LOOK)
		else Vector3.new(
			math.max(spot.width * 0.8, ARROW_STUDS),
			CLEAR_REACH,
			math.max(spot.depth * 0.8, ARROW_STUDS)
		)
	local box = CFrame.new(spot.frame.Position + Vector3.yAxis * (0.3 + CLEAR_REACH / 2))
	local top: number? = nil
	local tall = false
	for _, part in workspace:GetPartBoundsInBox(box, size, params) do
		if part.Transparency >= 0.95 then
			continue
		end
		local frame, extent = part.CFrame, part.Size
		local half = 0.5
			* (
				math.abs(frame.RightVector.Y) * extent.X
				+ math.abs(frame.UpVector.Y) * extent.Y
				+ math.abs(frame.LookVector.Y) * extent.Z
			)
		local over = frame.Position.Y + half - floorY
		if over > CLEAR_REACH then
			tall = true
		elseif over > (top or 0) then
			top = over
		end
	end
	return top, tall
end

-- Whether a building stands in front of most of the spot, as the camera sees it.
local function isBehind(spot: Spot, eye: Vector3): boolean
	local plotIndex, floor = WorldConfig.locate(spot.frame.Position + Vector3.yAxis)
	if plotIndex == nil or floor == nil then
		return false
	end
	local own = if spot.building then spot.building.id else nil
	local up = if spot.isLow then LOOK_UP_LOW else LOOK_UP
	local blocked = 0
	for _, look in LOOKS do
		local to = (spot.frame * CFrame.new(look[1] * spot.width, up, look[2] * spot.depth)).Position
		local id, along = FactoryView.buildingFromRay(plotIndex, floor, Ray.new(eye, to - eye))
		if id and id ~= own and along < NEARLY then
			local there = FactoryView.building(plotIndex, id)
			if there and not FLAT[there.kind] then
				blocked += 1
			end
		end
	end
	return blocked >= HIDDEN_FROM
end

-- Whether a belt or the like lies on part of the spot.
local function hasFlat(spot: Spot): boolean
	local plotIndex, floor = WorldConfig.locate(spot.frame.Position + Vector3.yAxis)
	if plotIndex == nil or floor == nil then
		return false
	end
	for _, look in QUARTERS do
		local over = (spot.frame * CFrame.new(look[1] * spot.width, LOW_MOST, look[2] * spot.depth)).Position
		local id = FactoryView.buildingFromRay(plotIndex, floor, Ray.new(over, -Vector3.yAxis * LOW_MOST))
		local there = if id then FactoryView.building(plotIndex, id) else nil
		if there and FLAT[there.kind] then
			return true
		end
	end
	return false
end

-- Puts the arrow in its place, and returns how much of it shows, and whether it is on the screen.
local function placeArrow(spot: Spot, clock: number): (number, boolean)
	local camera = workspace.CurrentCamera
	if clock - measuredAt >= MEASURE_SECONDS or clock < measuredAt then
		measuredAt = clock
		clearTop, tooTall = measure(spot)
		isHidden = isBehind(spot, camera.CFrame.Position)
		isOnFlat = spot.isLow == true and hasFlat(spot)
	end
	local base = spot.frame.Position
	local height = spot.height
	if tooTall then
		-- Beside it instead, at its own height, on the side towards the camera.
		local away = (camera.CFrame.Position - base) * Vector3.new(1, 0, 1)
		if away.Magnitude > 0.1 then
			base += away.Unit * (math.max(spot.width, spot.depth) / 2 + SIDE_GAP)
		end
	elseif spot.isLow and (clearTop or 0) <= LOW_MOST then
		height = LOW_STUDS
	elseif clearTop then
		height = clearTop + CLEAR_GAP
	end
	local tip = base + Vector3.yAxis * height
	local bob = Sign.bob(clock, Comfort.still())
	local at = tip + Vector3.yAxis * (0.8 + BOB_STUDS * bob)
	-- Square on to the camera, upright as far as it can be, so it reads as an arrow from any angle.
	local toCamera = camera.CFrame.Position - at
	local flat = toCamera * Vector3.new(1, 0, 1)
	local frame = if flat.Magnitude > 0.1
		then CFrame.lookAt(at, at + toCamera)
		else CFrame.lookAt(at, at + toCamera, camera.CFrame.UpVector)
	local seen = Sign.arrow(toCamera.Magnitude, camera.FieldOfView)
	for _, piece in arrow do
		piece.part.CFrame = frame * CFrame.Angles(0, math.rad(13), 0) * piece.offset
		piece.part.Transparency = 1 - (1 - piece.transparency) * seen
	end
	local _, isOnScreen = camera:WorldToViewportPoint(at + Vector3.yAxis * Sign.ARROW_STUDS / 2)
	return seen, isOnScreen
end

-- The light on the thing itself, or, for a place on the floor that a machine hides, on the bars round it. Returns whether
-- it's on the bars.
local function placeGlow(spot: Spot, beat: number): boolean
	local building = spot.building
	local model = if isGlowing and building then FactoryView.buildingModel(building.plotIndex, building.id) else nil
	if model then
		SpotGlow.building(model, beat, isHidden)
	elseif isGlowing and isHidden and bars then
		SpotGlow.bars(bars, beat)
		return true
	else
		SpotGlow.hide()
	end
	return false
end

local function placeLines(spot: Spot, beat: number, isLit: boolean)
	local thick = BAR_DIM + (BAR_BRIGHT - BAR_DIM) * beat
	-- Their inner edge stays where it is.
	local width, depth = spot.width + thick, spot.depth + thick
	local floor = spot.frame * CFrame.new(0, if isOnFlat then OVER_BELT else FLOAT_STUDS, 0)
	for side, part in lines do
		local isLong = side <= 2
		local sign = if side % 2 == 0 then 1 else -1
		part.Size = if isLong then Vector3.new(width + thick, 0.3, thick) else Vector3.new(thick, 0.3, depth - thick)
		part.CFrame = floor
			* (if isLong then CFrame.new(0, 0, sign * depth / 2) else CFrame.new(sign * width / 2, 0, 0))
		-- A Highlight leaves out any part that's even a little see-through, so under the light they stay solid, and it's the
		-- light that breathes.
		part.Transparency = if isLit then 0 else BAR_SEEN_DIM * (1 - beat)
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
	local seen, isOnScreen = placeArrow(spot, clock)
	isGlowing = Sign.glows(isGlowing, seen, isOnScreen, isHidden)
	local beat = Sign.beat(clock, Comfort.still())
	placeLines(spot, beat, placeGlow(spot, beat))
	placeChevrons(spot, clock)
end

-- Points at something, or at nothing with nil.
function Pointer.show(spot: Spot?)
	if spot and (shown == nil or (shown.frame.Position - spot.frame.Position).Magnitude > 0.5) then
		shownAt = os.clock()
		measuredAt = -math.huge
		isHidden, isGlowing = false, false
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

-- Whether what it points at glows.
function Pointer.isGlowing(): boolean
	return shown ~= nil and isGlowing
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
	RunService.PreRender:Connect(FrameProbe.wrap("guide.Pointer", frame))
end

return Pointer
