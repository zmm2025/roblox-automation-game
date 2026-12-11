--!strict
-- What build mode draws in the world: see-through buildings, coloured cells, arrows, and an outline round a building.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Parent.factory.Colors)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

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
}

export type Arrow = { floor: number, x: number, z: number, dir: number, color: Color3 }

export type Outline = { id: number, color: Color3 }

export type Scene = {
	plotIndex: number,
	ghosts: { Ghost },
	plates: { Plate },
	arrows: { Arrow },
	outlines: { Outline },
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
-- How much of the colour for good or bad a ghost takes on.
local GOOD_TINT = 0.45
local BAD_TINT = 0.9
local ARROW_SPEED = 7

local folder: Folder? = nil
local tinted: { [Model]: { Tinted } } = {}
local outlines: { Highlight } = {}
local shown: { [string]: Shown } = {}
local spare: { [string]: { Model } } = {}
local spareCount = 0
local plates: { Part } = {}
local arrows: { ArrowParts } = {}
local scene: Scene? = nil
local shakenAt = -math.huge

function Ghosts.start()
	local made = Instance.new("Folder")
	made.Name = "Ghosts"
	made.Parent = workspace
	folder = made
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
		if part:IsA("BasePart") then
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
	at *= CFrame.new(0, 0.04, 0)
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
		part.Size = Vector3.new(plate.width * CELL - 0.2, PLATE_HEIGHT, plate.depth * CELL - 0.2)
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
			* CFrame.new(0, 1.6, bob)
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

-- Outlines ------------------------------------------------------------------------------------------------------------

local function newOutline(): Highlight
	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.6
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
	showArrows(if wanted then wanted.arrows else {})
	showOutlines(plotIndex, if wanted then wanted.outlines else {})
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

	-- A building's model changes when the building does.
	showOutlines(current.plotIndex, current.outlines)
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
