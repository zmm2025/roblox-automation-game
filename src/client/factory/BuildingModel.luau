--!strict
-- Puts together what is drawn for one building.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local Kinds = require(script.Parent.Kinds)
local LanePath = require(script.Parent.LanePath)
local Layout = require(script.Parent.Layout)
local Pieces = require(script.Parent.Pieces)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

export type Spinner = {
	part: BasePart,
	-- The spindle when it hasn't turned, and the way from the spindle back to the part.
	spindle: CFrame,
	back: CFrame,
	axis: Vector3,
}

export type Slider = {
	part: BasePart,
	rest: CFrame,
	axis: Vector3,
	low: number,
	high: number,
}

export type BuildingModel = {
	model: Model,
	-- The middle of the footprint, on the floor, facing north.
	origin: CFrame,
	-- How tall it is, not counting a lift's tube.
	height: number,
	parts: { BasePart },
	-- Where each part goes from the origin, and how big it is.
	offsets: { CFrame },
	sizes: { Vector3 },
	spinners: { Spinner },
	sliders: { Slider },
	glows: { { part: BasePart, color: Color3 } },
	destroyed: boolean,
}

type Options = {
	typeId: string,
	tier: number,
	look: Layout.Look,
	origin: CFrame,
	-- Floors down, for a lift.
	drop: number?,
	-- A Sorter's filter or a tube's channel.
	config: number?,
}

local CELL = WorldConfig.CELL
-- The belts' colours, for the slopes.
local RAIL = Color3.fromHex("#19d3c5")
local DECK = Colors.of(Visuals.beltDeck)

local BuildingModel = {}

function BuildingModel.turn(rot: number): CFrame
	return CFrame.Angles(0, -rot * math.pi / 2, 0)
end

local function add(self: BuildingModel, part: BasePart, offset: CFrame)
	part.CFrame = self.origin * offset
	part.Parent = self.model
	table.insert(self.parts, part)
	table.insert(self.offsets, offset)
	table.insert(self.sizes, part.Size)
end

-- Adds a model's parts.
local function addModel(self: BuildingModel, name: string, at: CFrame, tint: string?)
	for _, piece in Pieces.of(name) do
		local part = piece.part:Clone()
		local offset = at * piece.offset
		add(self, part, offset)
		if piece.role == "Glow" then
			table.insert(self.glows, { part = part, color = part.Color })
		elseif tint then
			part.Color = Colors.of(tint)
		end
		if piece.role == "Spin" then
			table.insert(self.spinners, {
				part = part,
				spindle = part.CFrame * part.PivotOffset,
				back = part.PivotOffset:Inverse(),
				axis = part:GetAttribute("SpinAxis") :: Vector3,
			})
		elseif piece.role == "Bob" then
			table.insert(self.sliders, {
				part = part,
				rest = part.CFrame,
				axis = part:GetAttribute("BobAxis") :: Vector3,
				low = part:GetAttribute("BobMin") :: number,
				high = part:GetAttribute("BobMax") :: number,
			})
		end
	end
end

-- A lift joins two floors: a way in on one, a way out on the other, and a tube between.
local function addLift(self: BuildingModel, art: Visuals.Building, rot: number, drop: number)
	local base, segment, top = art.model :: string, art.segment :: string, art.top :: string
	local turn = BuildingModel.turn(rot)
	local height = WorldConfig.FLOOR_HEIGHT
	addModel(self, base, turn)
	-- The last piece of tube would be out of sight in the slab.
	local last = height - 2 * CELL
	if drop < 0 then
		for y = CELL, last, CELL do
			addModel(self, segment, CFrame.new(0, y, 0) * turn)
		end
		addModel(self, top, CFrame.new(0, height, 0) * turn)
	else
		for y = CELL, last, CELL do
			addModel(self, segment, CFrame.new(0, y - height, 0) * turn)
		end
		-- The bottom of the tube, with its mouth to the front.
		addModel(self, base, CFrame.new(0, -height, 0) * turn * CFrame.Angles(0, math.pi, 0))
	end
end

-- A slope from a belt's surface up to a bridge on one side of it.
local function addSlope(self: BuildingModel, side: number)
	local rise = LanePath.UPPER - LanePath.DECK
	local run = LanePath.SLOPE * CELL
	local length = math.sqrt(rise * rise + run * run)
	local middle = CFrame.new(0, LanePath.DECK + rise / 2, run / 2 - CELL / 2)
		* CFrame.Angles(math.atan2(rise, run), 0, 0)
	local at = BuildingModel.turn(side) * middle
	add(self, Pieces.block(Vector3.new(3.1, 0.24, length), DECK), at * CFrame.new(0, -0.13, 0))
	for _, x in { -1, 1 } do
		add(self, Pieces.block(Vector3.new(0.36, 0.62, length + 0.2), RAIL), at * CFrame.new(x * 1.66, 0, 0))
	end
end

-- The level bit between two bridges in a row.
local function addSpan(self: BuildingModel, dir: number)
	local at = BuildingModel.turn(dir) * CFrame.new(0, LanePath.UPPER, 0)
	add(self, Pieces.block(Vector3.new(3.1, 0.3, CELL), DECK), at * CFrame.new(0, -0.16, 0))
	for _, x in { -1, 1 } do
		add(self, Pieces.block(Vector3.new(0.36, 0.62, CELL), RAIL), at * CFrame.new(x * 1.66, 0, 0))
	end
end

-- Glowing trim in the colour of the building's Mk.
local function addTrim(self: BuildingModel, kind: string, look: Layout.Look, width: number, depth: number, tier: number)
	local color = Colors.glow(Visuals.tierColors[math.min(tier, #Visuals.tierColors)])
	local function strip(size: Vector3, offset: CFrame)
		add(self, Pieces.block(size, color, Enum.Material.Neon), BuildingModel.turn(look.turn) * offset)
	end
	if width == 1 and depth == 1 then
		if look.bend == "straight" and (kind == "belt" or kind == "bridge") then
			for _, x in { -1.72, 1.72 } do
				strip(Vector3.new(0.2, 0.08, 4), CFrame.new(x, 1.02, 0))
			end
		else
			-- One stud in each corner that has a post.
			for _, x in { -1.75, 1.75 } do
				strip(Vector3.new(0.44, 0.14, 0.44), CFrame.new(x, 1.03, -1.75))
				if look.bend == "straight" or (look.bend == "left") == (x < 0) then
					strip(Vector3.new(0.44, 0.14, 0.44), CFrame.new(x, 1.03, 1.75))
				end
			end
		end
	else
		local x = width * CELL / 2 - 0.3
		for _, side in { -x, x } do
			strip(Vector3.new(0.3, 0.16, depth * CELL - 2.2), CFrame.new(side, 0.82, 0.5))
		end
	end
end

-- Placeholders until these have models of their own -------------------------------------------------------------------

-- A ring in the tube's channel colour around its top, so that a pair can be told apart from the others.
local function addChannelRing(self: BuildingModel, config: number)
	local color = Colors.glow(Visuals.channels[Settings.channel(config)])
	local reach, thick = 1.9, 0.36
	for side = 0, 3 do
		local turn = BuildingModel.turn(side)
		local bar = Pieces.block(Vector3.new(reach * 2 + thick, 0.5, thick), color, Enum.Material.Neon)
		add(self, bar, turn * CFrame.new(0, 2.7, -reach))
	end
	local core = Pieces.block(Vector3.new(1.6, 0.3, 1.6), color, Enum.Material.Neon)
	add(self, core, CFrame.new(0, 2.6, 0))
end

-- A gem of the colour of what a Sorter sends straight ahead, floating over it. White for any rare.
local function addFilterPip(self: BuildingModel, config: number)
	local id = Settings.filterId(config)
	if id == nil then
		return
	end
	local item = Visuals.items[id]
	local color = if item and config ~= Settings.ANY_VARIANT then Colors.glow(item.color) else Color3.new(1, 1, 1)
	local pip = Pieces.block(Vector3.new(1.2, 1.2, 1.2), color, Enum.Material.Neon)
	add(self, pip, CFrame.new(0, 3.4, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35.26)))
end

-- The glowing stripes on a Generator, which are bright while it burns fuel and dim without.
local function addGeneratorGlow(self: BuildingModel, width: number, depth: number)
	local color = Colors.glow(Visuals.generator.fuelled)
	for _, x in { -0.3, 0.3 } do
		local stripe: BasePart = Pieces.block(Vector3.new(0.5, 3.2, depth * CELL - 0.4), color, Enum.Material.Neon)
		add(self, stripe, CFrame.new(x * width * CELL, 2, 0))
		table.insert(self.glows, { part = stripe, color = color })
	end
	local flame: BasePart = Pieces.block(Vector3.new(1.6, 1.6, 1.6), color, Enum.Material.Neon)
	add(self, flame, CFrame.new(0, 4.8, 0) * CFrame.Angles(0, math.rad(45), 0))
	table.insert(self.glows, { part = flame, color = color })
end

-- The middle of a footprint on a plot's floor, facing north.
function BuildingModel.origin(
	plotIndex: number,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number
): CFrame
	local width, depth = Kinds.size(typeId, rot)
	return WorldConfig.cellToWorld(plotIndex, floor, x + (width - 1) / 2, z + (depth - 1) / 2)
end

-- Has no parent yet.
function BuildingModel.new(options: Options): BuildingModel
	local typeId, look = options.typeId, options.look
	local art: Visuals.Building = Visuals.buildings[typeId] or { box = "#ff00ff" }
	local def = Kinds.def[typeId]
	local model = Instance.new("Model")
	model.Name = typeId
	local self: BuildingModel = {
		model = model,
		origin = options.origin,
		height = 0,
		parts = {},
		offsets = {},
		sizes = {},
		spinners = {},
		sliders = {},
		glows = {},
		destroyed = false,
	}
	local turn = BuildingModel.turn(look.turn)
	local width, depth = if def then def.width else 1, if def then def.depth else 1

	if art.box then
		local size = Vector3.new(width * CELL - 0.6, 4, depth * CELL - 0.6)
		add(self, Pieces.block(size, Colors.of(art.box)), turn * CFrame.new(0, 2, 0))
		add(
			self,
			Pieces.block(Vector3.new(size.X - 1, 0.3, 1), Colors.glow(Visuals.blocked), Enum.Material.Neon),
			turn * CFrame.new(0, 4, 1 - size.Z / 2)
		)
	elseif def.kind == "lift" then
		addLift(self, art, look.turn, options.drop or 1)
	else
		local name = if look.bend == "left" then art.left elseif look.bend == "right" then art.right else art.model
		addModel(self, name :: string, turn, art.tint)
	end

	if look.up and #look.downFrom > 0 then
		addSpan(self, look.turn)
	else
		for _, side in look.downFrom do
			addSlope(self, side)
		end
		if look.up then
			-- A bend is turned the way its model goes, not the way it points.
			local way = if look.bend == "left" then 3 elseif look.bend == "right" then 1 else 0
			addSlope(self, (look.turn + way) % 4)
		end
	end
	if options.tier > 1 then
		addTrim(self, def.kind, look, width, depth, options.tier)
	end
	local kind = def and def.kind
	if kind == "tube_in" or kind == "tube_out" then
		addChannelRing(self, options.config or 0)
	elseif kind == "sorter" then
		addFilterPip(self, options.config or 0)
	elseif kind == "generator" then
		addGeneratorGlow(self, width, depth)
	end
	for i, offset in self.offsets do
		self.height = math.max(self.height, math.min(offset.Y + self.sizes[i].Y / 2, WorldConfig.FLOOR_HEIGHT / 2))
	end
	model.WorldPivot = options.origin * turn
	return self
end

-- Draws it at a fraction of its size.
-- `turn` is how far round it is, in radians.
function BuildingModel.scale(self: BuildingModel, scale: number, turn: number?)
	if self.destroyed then
		return
	end
	local origin = if turn then self.origin * CFrame.Angles(0, turn, 0) else self.origin
	for i, part in self.parts do
		local offset = self.offsets[i]
		part.Size = self.sizes[i] * scale
		part.CFrame = origin * (offset.Rotation + offset.Position * scale)
	end
end

function BuildingModel.destroy(self: BuildingModel)
	self.destroyed = true
	self.model:Destroy()
end

return BuildingModel
