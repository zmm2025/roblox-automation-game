--!strict
-- Puts together what is drawn for one building.

local GeometryService = game:GetService("GeometryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local Kinds = require(script.Parent.Kinds)
local LanePath = require(script.Parent.LanePath)
local Layout = require(script.Parent.Layout)
local Mouths = require(script.Parent.Mouths)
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
	-- How high anything floating over it reaches, such as the gems over an upgraded one: labels over it go above this.
	crown: number,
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
	-- What it's set to: a sorter's item or a tube's channel, as the simulation has it.
	config: number?,
}

local CELL = WorldConfig.CELL
-- The belts' colours, for the slopes.
local RAIL = Color3.fromHex("#19d3c5")
local DECK = Colors.of(Visuals.beltDeck)
-- The gems over an upgraded building: how big, how far apart, and how high over its top.
local TIER_GEM = { size = 1.1, gap = 1.7, lift = 1.2 }
-- How tall the glowing band round an upgraded building's foot is.
local BAND_STUDS = 1

local BuildingModel = {}

-- Belts with a rail cut away, where another belt joins from the side, by which rails and model: see prepareCuts. Until
-- they're made, such belts are drawn whole.
local cuts: { [string]: BasePart } = {}
-- Where the cut goes, in the belt model's own space: the length of the side belt's deck, from the deck up through the
-- rail. The cut face takes the cutter's colour, the deck's.
local CUT_SIZE = Vector3.new(0.62, 0.6, 3.02)
local CUT_X, CUT_Y = 1.79, 0.72 + 0.3
local OPENS: { [string]: { number } } = { left = { -1 }, right = { 1 }, both = { -1, 1 } }
-- Goes up when a cut is ready, so that belts drawn whole before it are drawn again.
local cutsMade = 0

function BuildingModel.turn(rot: number): CFrame
	return CFrame.Angles(0, -rot * math.pi / 2, 0)
end

local function add(self: BuildingModel, part: BasePart, offset: CFrame)
	part.CFrame = self.origin * offset
	-- So that pointing at it in a Studio playtest doesn't draw Studio's own selection box round the building.
	part.Locked = true
	part.Parent = self.model
	table.insert(self.parts, part)
	table.insert(self.offsets, offset)
	table.insert(self.sizes, part.Size)
end

export type Tint = { color: Color3, material: Enum.Material?, transparency: number? }

-- How a sorter's lens or a tube's ring looks, from what it's set to: a tube's ring in its channel's colour; a sorter's
-- lens lit in its item's colour, a clear white light for any rare, and dim when it picks out nothing.
function BuildingModel.tint(kind: string, config: number?): Tint?
	if kind == "tube_in" or kind == "tube_out" then
		return { color = Colors.of(Visuals.channels[Settings.channel(config or 0)]) }
	elseif kind == "sorter" then
		local id = Settings.filterId(config or Settings.NO_FILTER)
		if id == nil then
			return { color = Colors.of(Visuals.sorterNone) }
		elseif config == Settings.ANY_VARIANT then
			return {
				color = Colors.glow(Visuals.sorterAnyVariant),
				material = Enum.Material.Neon,
				transparency = Visuals.sorterClear,
			}
		end
		local art = Visuals.items[id]
		return {
			color = Colors.glow(if art then art.color else Visuals.sorterAnyVariant),
			material = Enum.Material.Neon,
		}
	end
	return nil
end

-- Adds a model's parts. `tint` colours its Tint parts, and `body`, if there is one, stands in for its body: the same
-- shape with something cut away, at its own offset from the model's pivot.
local function addModel(self: BuildingModel, name: string, at: CFrame, tint: Tint?, body: BasePart?)
	for _, piece in Pieces.of(name) do
		local isCut = body ~= nil and piece.role == "Body"
		local part = if isCut then (body :: BasePart):Clone() else piece.part:Clone()
		local offset = at * (if isCut then (body :: BasePart).CFrame else piece.offset)
		add(self, part, offset)
		if piece.role == "Glow" then
			table.insert(self.glows, { part = part, color = part.Color })
		elseif piece.role == "Tint" and tint then
			part.Color = tint.color
			part.Material = tint.material or part.Material
			part.Transparency = tint.transparency or part.Transparency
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

-- How high the parts so far reach over the floor.
local function topOf(self: BuildingModel): number
	local top = 0
	for i, offset in self.offsets do
		top = math.max(top, math.min(offset.Y + self.sizes[i].Y / 2, WorldConfig.FLOOR_HEIGHT / 2))
	end
	return top
end

-- Glowing trim in the colour of the building's Mk. A bigger building gets a band right round its foot, and a glowing
-- gem for each Mk floating over it, so that an upgraded one reads at a glance from across the floor.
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
		-- The band round its foot: tall and thick enough to read from across the floor.
		local halfX, halfZ = width * CELL / 2 - 0.2, depth * CELL / 2 - 0.2
		for _, side in { -1, 1 } do
			strip(Vector3.new(0.5, BAND_STUDS, depth * CELL - 0.2), CFrame.new(side * halfX, BAND_STUDS / 2, 0))
			strip(Vector3.new(width * CELL - 0.2, BAND_STUDS, 0.5), CFrame.new(0, BAND_STUDS / 2, side * halfZ))
		end
		-- A gem for each Mk, over the top.
		local top = topOf(self) + TIER_GEM.lift
		-- A gem is turned onto its corner, so it reaches out half its diagonal.
		self.crown = math.max(self.crown, top + TIER_GEM.size * math.sqrt(3) / 2)
		for index = 1, tier do
			local along = (index - (tier + 1) / 2) * TIER_GEM.gap
			add(
				self,
				Pieces.block(Vector3.one * TIER_GEM.size, color, Enum.Material.Neon),
				CFrame.new(along, top, 0) * CFrame.Angles(0, math.pi / 4, math.pi / 4)
			)
		end
	end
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
	local art: Visuals.Building = Visuals.buildings[typeId]
	local def = Kinds.def[typeId]
	local model = Instance.new("Model")
	model.Name = typeId
	local self: BuildingModel = {
		model = model,
		origin = options.origin,
		height = 0,
		crown = 0,
		parts = {},
		offsets = {},
		sizes = {},
		spinners = {},
		sliders = {},
		glows = {},
		destroyed = false,
	}
	local turn = BuildingModel.turn(look.turn)
	local width, depth = def.width, def.depth

	if def.kind == "lift" then
		addLift(self, art, look.turn, options.drop or 1)
	else
		local name = if look.bend == "left" then art.left elseif look.bend == "right" then art.right else art.model
		local body = if look.open then cuts[`{name}{look.open}`] else nil
		addModel(self, name :: string, turn, BuildingModel.tint(def.kind, options.config), body)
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
	-- How tall the building itself is, before the gems that float over an upgraded one.
	self.height = topOf(self)
	self.crown = self.height
	-- Where things go in and come out, on whichever sides the simulation takes them and gives them.
	local across, along = Kinds.size(typeId, look.turn)
	for _, made in Mouths.of(typeId, look.turn, across, along, look.fed) do
		add(self, made.part, made.offset)
	end
	if options.tier > 1 then
		addTrim(self, def.kind, look, width, depth, options.tier)
	end
	model.WorldPivot = options.origin * turn
	return self
end

-- Makes the belts with a rail cut away, in the background, and calls `ready` once they're all made. A model with only
-- one body piece is cut; anything else is left whole.
function BuildingModel.prepareCuts(ready: () -> ())
	local art: Visuals.Building = Visuals.buildings.belt
	local name = art.model :: string
	local body: Pieces.Piece? = nil
	for _, piece in Pieces.of(name) do
		if piece.role == "Body" then
			if body then
				return
			end
			body = piece
		end
	end
	if body == nil then
		return
	end
	local whole = body
	task.spawn(function()
		for open, sides in OPENS do
			local ok, made = pcall(function(): BasePart?
				local source = whole.part:Clone()
				source.CFrame = whole.offset
				local cutters = {}
				for _, side in sides do
					local cutter = Instance.new("Part")
					cutter.Size = CUT_SIZE
					cutter.CFrame = CFrame.new(side * CUT_X, CUT_Y, 0)
					cutter.Color = DECK
					table.insert(cutters, cutter)
				end
				local pieces = GeometryService:SubtractAsync(source, cutters, {
					CollisionFidelity = Enum.CollisionFidelity.Box,
					RenderFidelity = Enum.RenderFidelity.Precise,
					SplitApart = false,
				})
				return pieces[1]
			end)
			if ok and made then
				Pieces.still(made, made.Color, made.Material)
				cuts[`{name}{open}`] = made
			else
				warn(`Couldn't cut a belt's rail away: {made}`)
			end
		end
		cutsMade += 1
		ready()
	end)
end

-- Goes up each time cut belts are ready; part of what says whether a building needs drawing again.
function BuildingModel.cutsVersion(): number
	return cutsMade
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
