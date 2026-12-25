--!strict
-- What build mode draws in the world: see-through buildings, coloured cells, arrows, and an outline round a building.

local GeometryService = game:GetService("GeometryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Parent.factory.Colors)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Mouths = require(script.Parent.Parent.factory.Mouths)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Theme = require("../ui/Theme")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local WorldLabels = require("../ui/WorldLabels")

export type Ghost = {
	-- The same for the same thing in two frames running. One that has moved glides there.
	key: string,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	-- For belts and bridges.
	look: Layout.Look?,
	-- For lifts: 1 down, -1 up.
	drop: number?,
	ok: boolean,
	-- The building it is drawn in place of, which is hidden while it shows.
	replaces: number?,
}

-- A rectangle of cells.
export type Plate = {
	floor: number,
	x: number,
	z: number,
	width: number,
	depth: number,
	color: Color3,
	-- 0 for one that can hardly be seen, 1 for one that can't be missed.
	strength: number,
	-- Right to the edges of its cells, for strips that are laid end to end. Others stop a little short.
	whole: boolean?,
}

-- A square target round some cells: four bars that pulse, and for a loud one a beam of light too. `x` and `z` are its
-- north-west cell, and `size` how many cells it is across.
export type Target = { floor: number, x: number, z: number, size: number, color: Color3, loud: boolean }

-- A see-through sheet laid over the deck of a dragged line of belts, so the line reads as one green or red piece. `x`
-- and `z` are its north-west cell; `width` and `depth` are in cells. A straight run is as narrow as a belt's deck across
-- it, and a corner covers its whole cell.
export type Slab = {
	floor: number,
	x: number,
	z: number,
	width: number,
	depth: number,
	color: Color3,
	corner: boolean,
	alongX: boolean,
	-- A corner's way out, and the side of its cell that items come in at.
	rot: number?,
	from: number?,
	-- Lit up, for a highlight that has to stand out over items and belts, such as the run the Clear tool would empty.
	glow: boolean?,
}

-- `lift` raises it, in studs: a bridge's two lanes each get one, at their own height.
export type Arrow = { floor: number, x: number, z: number, dir: number, color: Color3, lift: number? }

-- A word over a place on the floor. `x` and `z` are in cells, with fractions.
export type Tag = { floor: number, x: number, z: number, text: string, color: Color3 }

export type Outline = { id: number, color: Color3 }

export type Scene = {
	plotIndex: number,
	ghosts: { Ghost },
	plates: { Plate },
	slabs: { Slab }?,
	arrows: { Arrow },
	tags: { Tag },
	targets: { Target },
	outlines: { Outline },
	-- Real buildings next to what is being built, by id, whose ways in show at full strength.
	woken: { number },
}

type ArrowParts = { left: Part, right: Part }

type Shown = { model: Model, looks: string, at: CFrame, goal: CFrame, ok: boolean, settled: boolean }

-- A part of a ghost, and the colour it has when it isn't one.
type Tinted = { part: BasePart, color: Color3 }

local Ghosts = {}

Ghosts.GOOD = Colors.of("#4dff8a")
Ghosts.BAD = Colors.of("#ff3b5c")
Ghosts.GOLD = Colors.of("#ffd64a")
Ghosts.BLUE = Colors.of("#5fd8ff")
Ghosts.PINK = Colors.of("#ff6fd0")
Ghosts.WHITE = Colors.of("#ffffff")

local CELL = WorldConfig.CELL
-- How fast a ghost catches up with where it should be, per second.
local GLIDE = 30
local SHAKE_SECONDS = 0.28
local SHAKE_STUDS = 0.55
-- Models that aren't in use are kept for the next time, as belts come and go a lot.
local MOST_SPARE = 60
-- Roblox only draws so many at once.
local MOST_OUTLINES = 24
local PLATE_HEIGHT = 0.12
-- A slab lies just over a belt's deck and under its arrows, as wide as the deck.
local SLAB_LIFT = 0.82
-- Thin enough that the ends of two slabs that meet never show as a line between them.
local SLAB_HEIGHT = 0.004
local SLAB_ACROSS = 3
local SLAB_TRANSPARENCY = 0.45
local GLOW_TRANSPARENCY = 0.25
-- How much of the colour for good or bad a ghost takes on.
local GOOD_TINT = 0.45
local BAD_TINT = 0.9
local ARROW_SPEED = 7
-- The words over a ghost's sides, in studs, how high over the floor they float, and how far off they can be read.
local TAG_STUDS = Vector2.new(2.4, 1.1)
local TAG_HEIGHT = 3.4
local TAG_REACH_STUDS = 160
-- How fast a target breathes, in radians a second, and how tall the beam of light over the loud one is.
local TARGET_SPEED, TARGET_LOUD_SPEED = 2.2, 4.5
local TARGET_BEAM_STUDS = 16
-- A ghost that stands in for a real belt sits this far over it, so that the real belt's running arrows are under its deck.
local STAND_IN_LIFT = 0.16

local folder: Folder? = nil
local tinted: { [Model]: { Tinted } } = {}
local outlines: { Highlight } = {}
local shown: { [string]: Shown } = {}
local spare: { [string]: { Model } } = {}
local spareCount = 0
local plates: { Part } = {}
local slabs: { Part } = {}
-- A corner's slab is the deck's own L, round on the outside like the belt, so nothing of it shows past the rails. Made
-- once, in two hands: the one that comes in from +z and the one from -z, both going out to +x.
local cornerTemplates: { [boolean]: BasePart } = {}
local corners: { BasePart } = {}
local arrows: { ArrowParts } = {}
local tags: { BillboardGui } = {}
type TargetParts = { bars: { Part }, beam: Part }
local targets: { TargetParts } = {}
-- The real buildings that are hidden while a ghost stands in for them, by model.
local hidden: { [Model]: boolean } = {}
-- The real buildings whose ways in are drawn loud, by model.
local woken: { [Model]: boolean } = {}
local scene: Scene? = nil
local shakenAt = -math.huge

-- Made further down, with the other slabs.
local makeCorners: () -> ()

function Ghosts.start()
	local made = Instance.new("Folder")
	made.Name = "Ghosts"
	made.Parent = workspace
	folder = made
	makeCorners()
end

-- Models --------------------------------------------------------------------------------------------------------------

-- The same for two ghosts that the same model can be used for.
local function looksOf(ghost: Ghost): string
	local look = ghost.look
	return `{ghost.typeId} {ghost.tier} {if look then `{look.key} {look.turn}` else ""} {ghost.drop or 0}`
end

local function take(ghost: Ghost, looks: string): Model
	local list = spare[looks]
	local model = list and table.remove(list)
	if model then
		spareCount -= 1
		return model
	end
	local made = FactoryView.ghost(ghost.typeId, 0, ghost.tier, ghost.look, ghost.drop)
	local parts: { Tinted } = {}
	for _, part in made:GetDescendants() do
		-- The ways in and out keep their own colours, whether or not it fits.
		if part:IsA("BasePart") and part:GetAttribute(Mouths.ATTRIBUTE) ~= true then
			table.insert(parts, { part = part, color = part.Color })
		end
	end
	tinted[made] = parts
	return made
end

-- Colours a ghost for whether it can go where it is.
local function tint(model: Model, ok: boolean)
	local color = if ok then Ghosts.GOOD else Ghosts.BAD
	for _, entry in tinted[model] do
		entry.part.Color = entry.color:Lerp(color, if ok then GOOD_TINT else BAD_TINT)
	end
	-- A ghost that can't be placed doesn't call out where things go in.
	Mouths.wake(model, ok)
end

local function release(looks: string, model: Model)
	if spareCount >= MOST_SPARE then
		tinted[model] = nil
		model:Destroy()
		return
	end
	model.Parent = nil
	local list = spare[looks] or {}
	spare[looks] = list
	table.insert(list, model)
	spareCount += 1
end

local function frameOf(plotIndex: number, ghost: Ghost): CFrame
	local at = FactoryView.ghostFrame(plotIndex, ghost.typeId, ghost.floor, ghost.x, ghost.z, ghost.rot)
	-- A little bigger than what it's on top of.
	at *= CFrame.new(0, if ghost.replaces then STAND_IN_LIFT else 0.04, 0)
	-- The look of a belt turns it already.
	return if ghost.look then at else at * CFrame.Angles(0, -ghost.rot * math.pi / 2, 0)
end

local function showGhosts(plotIndex: number, list: { Ghost })
	local present: { [string]: boolean } = {}
	for _, ghost in list do
		present[ghost.key] = true
		local looks = looksOf(ghost)
		local goal = frameOf(plotIndex, ghost)
		local before = shown[ghost.key]
		if before and before.looks ~= looks then
			release(before.looks, before.model)
			before = nil :: any
		end
		if before then
			-- A long way off, it doesn't glide.
			if (before.goal.Position - goal.Position).Magnitude > CELL * 5 then
				before.at = goal
			end
			if before.goal ~= goal then
				before.goal = goal
				before.settled = false
			end
			if before.ok ~= ghost.ok then
				before.ok = ghost.ok
				tint(before.model, ghost.ok)
			end
		else
			local model = take(ghost, looks)
			model:PivotTo(goal)
			tint(model, ghost.ok)
			model.Parent = folder
			shown[ghost.key] = { model = model, looks = looks, at = goal, goal = goal, ok = ghost.ok, settled = true }
		end
	end
	for key, entry in shown do
		if not present[key] then
			shown[key] = nil
			release(entry.looks, entry.model)
		end
	end
end

-- Plates and arrows ---------------------------------------------------------------------------------------------------

local function newPlate(): Part
	local part = Pieces.block(Vector3.one, Color3.new(1, 1, 1), Enum.Material.Neon)
	part.Name = "Plate"
	return part
end

local function showPlates(plotIndex: number, list: { Plate })
	for i, plate in list do
		local part: Part = plates[i] or newPlate()
		plates[i] = part
		local x, z = plate.x + (plate.width - 1) / 2, plate.z + (plate.depth - 1) / 2
		local gap = if plate.whole then 0 else 0.2
		part.Size = Vector3.new(plate.width * CELL - gap, PLATE_HEIGHT, plate.depth * CELL - gap)
		part.CFrame = WorldConfig.cellToWorld(plotIndex, plate.floor, x, z)
			* CFrame.new(0, PLATE_HEIGHT / 2 + 0.05 + i * 0.002, 0)
		part.Color = plate.color
		part.Transparency = 0.85 - 0.55 * plate.strength
		part.Parent = folder
	end
	for i = #list + 1, #plates do
		plates[i].Parent = nil
	end
end

local function newSlab(): Part
	local part = Pieces.block(Vector3.one, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	part.Name = "Slab"
	part.CastShadow = false
	return part
end

-- Makes the corner slabs' shapes from a straight piece in, one out and a round outer corner, in the background.
function makeCorners()
	-- Made thick, as the engine joins thin parts poorly, then pressed flat when used.
	local thick = 0.4
	for _, fromPlusZ in { true, false } do
		task.spawn(function()
			local side = if fromPlusZ then 1 else -1
			local into = Pieces.block(Vector3.new(SLAB_ACROSS, thick, CELL / 2), Color3.new(1, 1, 1))
			into.CFrame = CFrame.new(0, 0, side * CELL / 4)
			local out = Pieces.block(Vector3.new(CELL / 2, thick, SLAB_ACROSS), Color3.new(1, 1, 1))
			out.CFrame = CFrame.new(CELL / 4, 0, 0)
			local round = Pieces.block(Vector3.new(thick, SLAB_ACROSS, SLAB_ACROSS), Color3.new(1, 1, 1))
			round.Shape = Enum.PartType.Cylinder
			round.CFrame = CFrame.Angles(0, 0, math.pi / 2)
			local ok, made = pcall(function(): any
				return GeometryService:UnionAsync(into, { out, round }, {
					CollisionFidelity = Enum.CollisionFidelity.Box,
					RenderFidelity = Enum.RenderFidelity.Precise,
					SplitApart = false,
				})
			end)
			local piece: any = ok and made[1]
			if piece then
				piece.Name = "Slab"
				piece.UsePartColor = true
				piece.Anchored = true
				piece.CanCollide = false
				piece.CanQuery = false
				piece.CanTouch = false
				piece.CastShadow = false
				piece:SetAttribute("Thick", thick)
				-- The piece's middle isn't the cell's: keep where the cell's middle is from it.
				piece:SetAttribute("Centre", piece.CFrame:PointToObjectSpace(Vector3.zero))
				cornerTemplates[fromPlusZ] = piece
			end
			into:Destroy()
			out:Destroy()
			round:Destroy()
		end)
	end
end

-- The rotation that turns +x to the way `dir` goes: 0 north (-z), 1 east (+x), 2 south (+z), 3 west (-x).
local function yawOf(dir: number): CFrame
	return CFrame.Angles(0, (1 - dir) * math.pi / 2, 0)
end

-- Lays a corner's slab as the deck's L. False if the shapes aren't made yet.
local function showCorner(plotIndex: number, index: number, slab: Slab): boolean
	local rot, from = slab.rot, slab.from
	if rot == nil or from == nil then
		return false
	end
	local yaw = yawOf(rot)
	-- Where +z goes once turned, to pick the hand that comes in from the right side.
	local plusZ = yaw:VectorToWorldSpace(Vector3.zAxis)
	local fromX, fromZ = ({ 0, 1, 0, -1 })[from + 1], ({ -1, 0, 1, 0 })[from + 1]
	local fromPlusZ = math.abs(plusZ.X - fromX) + math.abs(plusZ.Z - fromZ) < 0.5
	local template: BasePart? = cornerTemplates[fromPlusZ]
	if not template then
		return false
	end
	local old: BasePart? = corners[index]
	local part: BasePart
	if old and old:GetAttribute("FromPlusZ") == fromPlusZ then
		part = old
	else
		if old then
			old:Destroy()
		end
		part = template:Clone()
		part:SetAttribute("FromPlusZ", fromPlusZ)
		corners[index] = part
	end
	local thick = template:GetAttribute("Thick") :: number
	local centre = template:GetAttribute("Centre") :: Vector3
	local size = template.Size
	part.Size = Vector3.new(size.X, size.Y * SLAB_HEIGHT / thick, size.Z)
	-- The cell's middle, turned, then back from there to where the piece's own middle is.
	local cell = WorldConfig.cellToWorld(plotIndex, slab.floor, slab.x, slab.z) * CFrame.new(0, SLAB_LIFT, 0) * yaw
	part.CFrame = cell * CFrame.new(-centre.X, 0, -centre.Z)
	part.Color = slab.color
	part.Transparency = SLAB_TRANSPARENCY
	part.Parent = folder
	return true
end

local function showSlabs(plotIndex: number, list: { Slab })
	local cornerCount = 0
	for i, slab in list do
		local part: Part = slabs[i] or newSlab()
		slabs[i] = part
		if slab.corner and showCorner(plotIndex, cornerCount + 1, slab) then
			cornerCount += 1
			part.Parent = nil
			continue
		end
		local x, z = slab.x + (slab.width - 1) / 2, slab.z + (slab.depth - 1) / 2
		local alongX = slab.alongX
		local long = math.max(slab.width, slab.depth) * CELL
		local across = if slab.corner then CELL else SLAB_ACROSS
		part.Size = if slab.corner
			then Vector3.new(CELL, SLAB_HEIGHT, CELL)
			elseif alongX then Vector3.new(long, SLAB_HEIGHT, across)
			else Vector3.new(across, SLAB_HEIGHT, long)
		part.CFrame = WorldConfig.cellToWorld(plotIndex, slab.floor, x, z) * CFrame.new(0, SLAB_LIFT, 0)
		part.Color = slab.color
		part.Material = if slab.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Transparency = if slab.glow then GLOW_TRANSPARENCY else SLAB_TRANSPARENCY
		part.Parent = folder
	end
	for i = #list + 1, #slabs do
		slabs[i].Parent = nil
	end
	for i = cornerCount + 1, #corners do
		corners[i].Parent = nil
	end
end

local function newArrow(): ArrowParts
	local size = Vector3.new(0.5, 0.3, 1.9)
	local arrow: ArrowParts = {
		left = Pieces.block(size, Color3.new(1, 1, 1), Enum.Material.Neon),
		right = Pieces.block(size, Color3.new(1, 1, 1), Enum.Material.Neon),
	}
	arrow.left.Name = "Arrow"
	arrow.right.Name = "Arrow"
	return arrow
end

local function moveArrows(now: number)
	local current = scene
	if current == nil then
		return
	end
	local bob = math.sin(now * ARROW_SPEED) * 0.35
	for i, arrow in current.arrows do
		local parts = arrows[i]
		local at = WorldConfig.cellToWorld(current.plotIndex, arrow.floor, arrow.x, arrow.z)
			* CFrame.Angles(0, -arrow.dir * math.pi / 2, 0)
			* CFrame.new(0, 1.6 + (arrow.lift or 0), bob)
		parts.left.CFrame = at * CFrame.new(-0.55, 0, 0) * CFrame.Angles(0, -math.pi / 4, 0)
		parts.right.CFrame = at * CFrame.new(0.55, 0, 0) * CFrame.Angles(0, math.pi / 4, 0)
	end
end

local function showArrows(list: { Arrow })
	for i, arrow in list do
		local parts: ArrowParts = arrows[i] or newArrow()
		arrows[i] = parts
		for _, part in { parts.left, parts.right } do
			part.Color = arrow.color
			part.Transparency = 0.15
			part.Parent = folder
		end
	end
	for i = #list + 1, #arrows do
		arrows[i].left.Parent = nil
		arrows[i].right.Parent = nil
	end
end

-- Targets -------------------------------------------------------------------------------------------------------------

local function newTarget(): TargetParts
	local bars: { Part } = {}
	for i = 1, 4 do
		local bar = Pieces.block(Vector3.one, Color3.new(1, 1, 1), Enum.Material.Neon)
		bar.Name = "Target"
		bars[i] = bar
	end
	local beam = Pieces.block(Vector3.one, Color3.new(1, 1, 1), Enum.Material.Neon)
	beam.Name = "TargetBeam"
	beam.Shape = Enum.PartType.Cylinder
	return { bars = bars, beam = beam }
end

-- Sizes and places the targets. They breathe: slowly for a quiet one, and a little faster for the loud one.
local function moveTargets(now: number)
	local current = scene
	if current == nil then
		return
	end
	for i, target in current.targets do
		local parts = targets[i]
		local beat = 0.5 + 0.5 * math.sin(now * (if target.loud then TARGET_LOUD_SPEED else TARGET_SPEED) + i)
		local span = target.size * CELL + (if target.loud then 1.2 else 0.6) + beat * (if target.loud then 1 else 0.5)
		local thick = if target.loud then 0.55 else 0.3
		local middle = WorldConfig.cellToWorld(
			current.plotIndex,
			target.floor,
			target.x + (target.size - 1) / 2,
			target.z + (target.size - 1) / 2
		) * CFrame.new(0, 0.25, 0)
		for side, bar in parts.bars do
			local turn = CFrame.Angles(0, (side - 1) * math.pi / 2, 0)
			bar.Size = Vector3.new(span + thick, thick, thick)
			bar.CFrame = middle * turn * CFrame.new(0, 0, -span / 2)
			bar.Transparency = if target.loud then 0.05 else 0.35 + 0.3 * beat
		end
		if target.loud then
			parts.beam.Size = Vector3.new(TARGET_BEAM_STUDS, 1.1 + 0.5 * beat, 1.1 + 0.5 * beat)
			parts.beam.CFrame = middle * CFrame.new(0, TARGET_BEAM_STUDS / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
			parts.beam.Transparency = 0.45 + 0.2 * beat
		end
	end
end

local function showTargets(list: { Target })
	for i, target in list do
		local parts: TargetParts = targets[i] or newTarget()
		targets[i] = parts
		for _, bar in parts.bars do
			bar.Color = target.color
			bar.Parent = folder
		end
		parts.beam.Color = target.color
		parts.beam.Parent = if target.loud then folder else nil
	end
	for i = #list + 1, #targets do
		for _, bar in targets[i].bars do
			bar.Parent = nil
		end
		targets[i].beam.Parent = nil
	end
end

-- Stand-ins ----------------------------------------------------------------------------------------------------------

local function setHidden(model: Model, isHidden: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if isHidden then 1 else 0
		end
	end
end

-- Hides the real building under each ghost that stands in for it, and shows the ones no ghost stands in for any more.
-- A building's model changes when the building does, so this is looked at every frame.
local function hideReplaced(plotIndex: number, list: { Ghost })
	local wanted: { [Model]: boolean } = {}
	for _, ghost in list do
		local model = if ghost.replaces then FactoryView.buildingModel(plotIndex, ghost.replaces) else nil
		if model then
			wanted[model] = true
			if not hidden[model] then
				hidden[model] = true
				setHidden(model, true)
			end
		end
	end
	for model in hidden do
		if not wanted[model] then
			hidden[model] = nil
			if model.Parent then
				setHidden(model, false)
			end
		end
	end
end

-- Wakes the ways in of each building in the list, and puts back the rest. A building's model changes when the
-- building does, so this is looked at every frame too.
local function wakeNear(plotIndex: number, list: { number })
	local wanted: { [Model]: boolean } = {}
	for _, id in list do
		local model = FactoryView.buildingModel(plotIndex, id)
		if model then
			wanted[model] = true
			if not woken[model] then
				woken[model] = true
				Mouths.wake(model, true)
			end
		end
	end
	for model in woken do
		if not wanted[model] then
			woken[model] = nil
			if model.Parent then
				Mouths.wake(model, false)
			end
		end
	end
end

-- Tags ----------------------------------------------------------------------------------------------------------------

local function newTag(): BillboardGui
	local anchor = Instance.new("Attachment")
	anchor.Name = "GhostTag"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "GhostTag"
	gui.LightInfluence = 0
	gui.MaxDistance = TAG_REACH_STUDS
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Theme.colors.ink
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Ring"
	stroke.Thickness = 3
	stroke.Parent = back
	back.Parent = gui
	local words = Instance.new("TextLabel")
	words.Name = "Words"
	words.BackgroundTransparency = 1
	words.Position = UDim2.fromScale(0.08, 0.08)
	words.Size = UDim2.fromScale(0.84, 0.84)
	words.FontFace = Theme.fonts.display
	words.TextScaled = true
	words.Parent = back
	gui.Parent = folder
	WorldLabels.add(gui, TAG_STUDS.X, TAG_STUDS.Y, WorldLabels.ICON)
	return gui
end

local function showTags(plotIndex: number, list: { Tag })
	for i, tag in list do
		local gui: BillboardGui = tags[i] or newTag()
		tags[i] = gui
		local back = gui:FindFirstChild("Back") :: Frame
		local words = back:FindFirstChild("Words") :: TextLabel
		words.Text = tag.text
		words.TextColor3 = tag.color;
		(back:FindFirstChild("Ring") :: UIStroke).Color = tag.color;
		(gui.Adornee :: Attachment).WorldPosition = (
			WorldConfig.cellToWorld(plotIndex, tag.floor, tag.x, tag.z) * CFrame.new(0, TAG_HEIGHT, 0)
		).Position
		gui.Enabled = true
	end
	for i = #list + 1, #tags do
		tags[i].Enabled = false
	end
end

-- Outlines ------------------------------------------------------------------------------------------------------------

-- A soft tint over the whole building, with no edge line round it: no outline rings.
local function newOutline(): Highlight
	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = folder
	return highlight
end

local function showOutlines(plotIndex: number, list: { Outline })
	for i = 1, math.max(#outlines, math.min(#list, MOST_OUTLINES)) do
		local outline = list[i]
		local highlight: Highlight = outlines[i] or newOutline()
		outlines[i] = highlight
		local model = if outline then FactoryView.buildingModel(plotIndex, outline.id) else nil
		highlight.Adornee = model
		highlight.Enabled = model ~= nil
		if outline then
			highlight.FillColor = outline.color
			highlight.OutlineColor = outline.color
		end
	end
end

-- Scenes --------------------------------------------------------------------------------------------------------------

-- Draws a scene, or nothing. Cheap when little has changed.
function Ghosts.show(wanted: Scene?)
	scene = wanted
	local plotIndex = if wanted then wanted.plotIndex else 0
	showGhosts(plotIndex, if wanted then wanted.ghosts else {})
	showPlates(plotIndex, if wanted then wanted.plates else {})
	showSlabs(plotIndex, if wanted and wanted.slabs then wanted.slabs else {})
	showArrows(if wanted then wanted.arrows else {})
	showTags(plotIndex, if wanted then wanted.tags else {})
	showTargets(if wanted then wanted.targets else {})
	hideReplaced(plotIndex, if wanted then wanted.ghosts else {})
	moveTargets(os.clock())
	showOutlines(plotIndex, if wanted then wanted.outlines else {})
	wakeNear(plotIndex, if wanted then wanted.woken else {})
end

-- Whether a building of the player's own is tinted, as what a tool is pointed at or about to change.
function Ghosts.isMarked(id: number): boolean
	if scene then
		for _, outline in scene.outlines do
			if outline.id == id then
				return true
			end
		end
	end
	return false
end

-- Shakes the ghosts, for something that can't be done.
function Ghosts.shake()
	shakenAt = os.clock()
end

-- How far to one side things are shaken, in studs.
function Ghosts.shakeOffset(now: number): number
	local t = (now - shakenAt) / SHAKE_SECONDS
	return if t < 1 then math.sin(t * math.pi * 6) * SHAKE_STUDS * (1 - t) else 0
end

-- Call each frame.
function Ghosts.frame(now: number, dt: number)
	local current = scene
	if current == nil then
		return
	end
	local offset = Ghosts.shakeOffset(now)
	local sideways = workspace.CurrentCamera.CFrame.RightVector * offset
	local blend = 1 - math.exp(-GLIDE * dt)
	for _, entry in shown do
		if offset ~= 0 or not entry.settled then
			local near = (entry.at.Position - entry.goal.Position).Magnitude < 0.02
				and entry.at.LookVector:Dot(entry.goal.LookVector) > 0.9999
			entry.at = if near then entry.goal else entry.at:Lerp(entry.goal, blend)
			entry.model:PivotTo(entry.at + sideways)
			entry.settled = near and offset == 0
		end
	end
	moveArrows(now)
	moveTargets(now)

	-- A building's model changes when the building does.
	showOutlines(current.plotIndex, current.outlines)
	hideReplaced(current.plotIndex, current.ghosts)
	wakeNear(current.plotIndex, current.woken)
end

-- The cells that a building covers.
function Ghosts.footprint(
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	color: Color3,
	strength: number
): Plate
	local width, depth = Kinds.size(typeId, rot)
	return { floor = floor, x = x, z = z, width = width, depth = depth, color = color, strength = strength }
end

return Ghosts
