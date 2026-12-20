--!strict
-- What goes with the factory on a plot's open floor: the ore nodes, and the glow of the Core as it sells things. The
-- Core itself is part of the world, see src/server/world/FloorBuilder. A Geode being cracked by hand shows its cracks:
-- one more glowing crack runs across the rock with each hit, laid on its surface, the same shape for everyone.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local FloorSurface = require(ReplicatedStorage.Shared.FloorSurface)
local Kit = require(ReplicatedStorage.Shared.Kit)
local CrackPaths = require(ReplicatedStorage.Shared.CrackPaths)
local Mouths = require(script.Parent.Mouths)
local Openings = require(script.Parent.Openings)
local Pieces = require(script.Parent.Pieces)
local Surface = require(script.Parent.Parent.world.FloorSurface)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local Warmth = require(script.Parent.Warmth)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Glow = { part: BasePart, color: Color3, phase: number }

-- What makes a Geode rock look like treasure: gem-coloured glints over it, a slow sparkle, and a soft coloured light.
type Treasure = {
	glints: { { part: BasePart, home: CFrame, phase: number } },
	light: PointLight,
	sparkles: ParticleEmitter,
}

type Node = {
	-- The middle of it, on the floor.
	at: CFrame,
	parts: { { part: BasePart, frame: CFrame } },
	glows: { Glow },
	-- When it was last hit, and which way that tips it.
	hitAt: number,
	tip: Vector3,
	treasure: Treasure?,
	-- The colour its glow breathes towards while it's a Hyper Vein.
	charged: Color3?,
	-- A Geode's cracks, one list of parts for each hit it takes, made at its first hit.
	cracks: { { BasePart } }?,
	-- Its corner cell, and what its layer adds round it, with how see-through each part is when shown.
	x: number,
	z: number,
	dress: { { part: BasePart, shown: number } },
	covered: boolean,
	-- Glints of its ore rising off it, so it reads as something to mine rather than a machine or a rock. Off while a
	-- building covers it.
	glints: ParticleEmitter?,
}

export type FloorProps = {
	plotIndex: number,
	floor: number,
	model: Model,
	-- By their place in the content.
	nodes: { [number]: Node },
	mushrooms: { { x: number, z: number, parts: { [string]: BasePart } } },
	-- The glowing part of the Core's intake, once the server has built it, and its colour.
	core: BasePart?,
	coreColor: Color3,
	-- Where sold items go in.
	mouth: Vector3,
	-- How warm the Core's glow is from what has gone into it lately.
	warmth: Warmth.Warmth,
}

local PULSE_SECONDS = 2.2
local PULSE_DEPTH = 0.3
-- A Hyper Vein's node breathes this far towards the vein's colour, once every so many seconds.
local CHARGE_DEPTH = 0.75
local CHARGE_SECONDS = 1.4
local SHAKE_SECONDS = 0.22
local SHAKE_RADIANS = 0.16
local WHITE = Color3.new(1, 1, 1)
-- What the Core warms up towards as it sells things, no brighter than other glowing parts, and how far towards it it
-- goes at the most. A steady line of sales makes it glow; it never flashes with each one.
local FLASH = Color3.new():Lerp(WHITE, Visuals.glowBrightness)
local WARMEST = 0.35

-- The gems a Geode rock's glints show, and how they sit over it: a few studs up, around its middle.
local GLINT_GEMS = { "gem_rare", "gem_legendary", "gem_epic", "gem_uncommon" }
local GLINT_STUDS = 0.7
local GLINT_RING = 1.6
local GLINT_HEIGHT = 4.05
-- The light and sparkle, as usual and while a quest wants gems, when the rocks should be the brightest thing about.
local CALM = { light = 0.9, range = 11, rate = 2, glint = 1 }
local CALLING = { light = 2.6, range = 18, rate = 9, glint = 1.5 }
local HUE_SECONDS = 6

local FloorProps = {}

-- Whether a quest wants gems right now.
local calling = false

-- Gem glints, a light and a sparkle over a Geode rock. Only on the player's own plot, as each one is a few parts.
local function addTreasure(model: Model, at: CFrame, parts: { BasePart }): Treasure
	local top = parts[1]
	for _, part in parts do
		if part.Position.Y + part.Size.Y / 2 > top.Position.Y + top.Size.Y / 2 then
			top = part
		end
	end
	local glints = {}
	for index, gem in GLINT_GEMS do
		local angle = (index - 1) / #GLINT_GEMS * 2 * math.pi
		local home = at
			* CFrame.new(math.cos(angle) * GLINT_RING, GLINT_HEIGHT + (index % 2) * 0.6, math.sin(angle) * GLINT_RING)
		local glint = Pieces.block(Vector3.one * GLINT_STUDS, Colors.of(Visuals.items[gem].color), Enum.Material.Neon)
		glint.Name = "Glint"
		glint.CFrame = home
		glint.Parent = model
		table.insert(glints, { part = glint :: BasePart, home = home, phase = index * 1.7 })
	end
	local light = Instance.new("PointLight")
	light.Color = Colors.of(Visuals.items.gem_rare.color)
	light.Shadows = false
	light.Parent = top

	local host = Instance.new("Attachment")
	host.Name = "Sparkle"
	host.Position = top.CFrame:PointToObjectSpace((at * CFrame.new(0, 2.2, 0)).Position)
	host.Parent = top
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	local keys = {}
	for index, gem in GLINT_GEMS do
		table.insert(
			keys,
			ColorSequenceKeypoint.new((index - 1) / (#GLINT_GEMS - 1), Colors.of(Visuals.items[gem].color))
		)
	end
	sparkles.Color = ColorSequence.new(keys)
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Lifetime = NumberRange.new(0.8, 1.4)
	sparkles.Speed = NumberRange.new(1, 3)
	sparkles.SpreadAngle = Vector2.new(70, 70)
	sparkles.Acceleration = Vector3.new(0, 2, 0)
	sparkles.Rate = CALM.rate
	sparkles.Parent = host
	return { glints = glints, light = light, sparkles = sparkles }
end

-- Glints of an ore rising slowly off its node, in the ore's colour: the node's motion, which no machine or player has.
local GLINT_RATE = 4
local function addGlints(at: CFrame, item: string, parent: Instance): ParticleEmitter?
	local art = Visuals.items[item]
	if art == nil then
		return nil
	end
	local host = Instance.new("Part")
	host.Name = "Glints"
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.Transparency = 1
	host.Size = Vector3.new(3, 0.2, 3)
	host.CFrame = at * CFrame.new(0, 0.6, 0)
	host.Parent = parent
	local color = Colors.glow(art.color)
	local glints = Instance.new("ParticleEmitter")
	glints.LightEmission = 1
	glints.LightInfluence = 0
	glints.Color = ColorSequence.new(color:Lerp(WHITE, 0.45), color)
	glints.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.35, 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	glints.Lifetime = NumberRange.new(1.2, 1.8)
	glints.Speed = NumberRange.new(1.5, 2.5)
	glints.SpreadAngle = Vector2.new(20, 20)
	glints.EmissionDirection = Enum.NormalId.Top
	glints.Rate = GLINT_RATE
	glints.Parent = host
	return glints
end

-- Adds a model, `scale` times its size, and returns its glowing parts, and all of them.
local function place(parent: Instance, name: string, at: CFrame, scale: number?): ({ Glow }, { BasePart })
	local glows: { Glow } = {}
	local parts: { BasePart } = {}
	local grow = scale or 1
	for _, piece in Pieces.of(name) do
		local part = piece.part:Clone()
		part.Name = name
		part.Size = piece.size * grow
		part.CFrame = at * (piece.offset - piece.offset.Position + piece.offset.Position * grow)
		part.Parent = parent
		table.insert(parts, part)
		if piece.role == "Glow" then
			table.insert(glows, { part = part, color = part.Color, phase = at.X * 0.13 + at.Z * 0.29 })
		end
	end
	return glows, parts
end

function FloorProps.new(plotIndex: number, floor: number, parent: Instance): FloorProps
	local model = Instance.new("Model")
	model.Name = "Props"
	local function middle(x: number, z: number, width: number, depth: number): CFrame
		return WorldConfig.cellToWorld(plotIndex, floor, x + (width - 1) / 2, z + (depth - 1) / 2)
	end
	local dress = Visuals.nodeDress[floor]
	local tint = Kit.rock(floor, 0.5)
	-- What the layer adds round a node, on the player's own plot.
	local function dressNode(at: CFrame, random: Random): { { part: BasePart, shown: number } }
		local added: { { part: BasePart, shown: number } } = {}
		if dress == nil then
			return added
		end
		local start = random:NextNumber(0, 2 * math.pi)
		for i = 1, dress.count do
			local angle = start + (i - 1) * 2 * math.pi / dress.count + random:NextNumber(-0.3, 0.3)
			local spot = at
				* CFrame.new(math.cos(angle) * dress.out, dress.up, math.sin(angle) * dress.out)
				* CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0)
			local grow = dress.scale * random:NextNumber(0.85, 1.15)
			local parts = Kit.place(model, dress.model, spot, { scale = Vector3.one * grow, tint = tint })
			if parts.Bob then
				CollectionService:AddTag(parts.Bob, "WorldBob")
			end
			for _, part in parts do
				table.insert(added, { part = part, shown = part.Transparency })
			end
		end
		if dress.vent then
			local pool = Pieces.block(Vector3.new(0.1, 8.4, 8.4), Kit.colors(floor).glow, Enum.Material.Neon)
			pool.Name = "Vent"
			pool.Shape = Enum.PartType.Cylinder
			pool.Transparency = 0.45
			pool.CFrame = at * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, 0, math.pi / 2)
			pool.Parent = model
			table.insert(added, { part = pool :: BasePart, shown = pool.Transparency })
		end
		return added
	end

	local def = Content.floors[floor]
	local nodes: { [number]: Node } = {}
	local size = Content.nodeSize
	local isOwn = Players.LocalPlayer and Players.LocalPlayer:GetAttribute("PlotIndex") == plotIndex
	for index, node in (if def then def.nodes else {}) :: { any } do
		local name = Visuals.nodes[node.item]
		if name then
			-- Turned and sized its own way, the same for everyone.
			local random = Random.new(plotIndex * 1000 + floor * 50 + index)
			local turn = math.floor(random:NextNumber(0, 4)) * math.pi / 2
				+ random:NextNumber(-Visuals.nodeJitter, Visuals.nodeJitter)
			local at = middle(node.x, node.z, size, size) * CFrame.Angles(0, turn, 0)
			local grow = if node.item == "geode"
				then 1
				else random:NextNumber(Visuals.nodeScale[1], Visuals.nodeScale[2])
			-- Root the shell and mushroom stems in the grout, even across the lowest seams.
			local rooted = node.item == "geode" or node.item == "sporeglass_ore"
			local base = if rooted then at * CFrame.new(0, FloorSurface.GROUT, 0) else at
			local glows, parts = place(model, name, base, grow)
			-- The crystal hollow has the same bare outline in every cave.
			local dressed = if isOwn and node.item ~= "geode" then dressNode(base, random) else {}
			local homes = {}
			for _, part in parts do
				table.insert(homes, { part = part, frame = part.CFrame })
			end
			local treasure = if isOwn
					and node.item == "geode"
					and #parts > 0
				then addTreasure(model, at, parts)
				else nil
			-- A Geode rock has its own sparkle.
			local glints = if isOwn and treasure == nil then addGlints(at, node.item, model) else nil
			nodes[index] = {
				at = at,
				parts = homes,
				glows = glows,
				hitAt = 0,
				tip = Vector3.xAxis,
				treasure = treasure,
				x = node.x,
				z = node.z,
				dress = dressed,
				covered = false,
				glints = glints,
			}
		end
	end
	-- Sink the stems to the grout and leave the spotted domes above the moss.
	local mushrooms = {}
	for _, pair in FloorSurface.mushrooms(plotIndex, floor) do
		local at = middle(pair.x, pair.z, 1, 1) * CFrame.new(0, FloorSurface.GROUT, 0) * CFrame.Angles(0, pair.yaw, 0)
		local parts = Kit.place(model, "moss_glowcaps", at, { name = "Mushroom", scale = Vector3.new(1, 1.2, 1) })
		for _, part in parts do
			Surface.pattern(part, plotIndex, floor, 1)
		end
		table.insert(mushrooms, { x = pair.x, z = pair.z, parts = parts })
	end
	local core = Content.core
	local coreAt = middle(core.x, core.z, core.width, core.depth)
	-- The Core takes things in on every side a belt can reach, marked the same way as a machine's ways in, and always
	-- loud, as it is where everything is sold.
	for _, made in Mouths.build(Openings.core(), core.width, core.depth, nil, true) do
		made.part.CFrame = coreAt * made.offset
		made.part.Parent = model
	end
	model.Parent = parent
	return {
		plotIndex = plotIndex,
		floor = floor,
		model = model,
		nodes = nodes,
		mushrooms = mushrooms,
		core = nil,
		coreColor = WHITE,
		mouth = coreAt * Vector3.new(0, 3.2, -4),
		warmth = Warmth.new(),
	}
end

-- Hides what a layer adds round a node while something is built on it, so that it never pokes through a Drill, and
-- shows it again once the node is clear. `isBuilt` says whether a cell of this floor has a building on it.
function FloorProps.cover(self: FloorProps, isBuilt: (x: number, z: number) -> boolean)
	for _, pair in self.mushrooms do
		-- Independent of the grid fade, so leaving Build cannot reveal a pair under a machine.
		local hidden = if isBuilt(pair.x, pair.z) then 1 else 0
		for _, part in pair.parts do
			part.LocalTransparencyModifier = hidden
		end
	end
	local size = Content.nodeSize
	for _, node in self.nodes do
		if #node.dress > 0 or node.glints then
			local covered = false
			for dx = 0, size - 1 do
				for dz = 0, size - 1 do
					covered = covered or isBuilt(node.x + dx, node.z + dz)
				end
			end
			if covered ~= node.covered then
				node.covered = covered
				for _, one in node.dress do
					one.part.Transparency = if covered then 1 else one.shown
				end
				if node.glints then
					node.glints.Enabled = not covered
				end
			end
		end
	end
end

-- Something went into the Core: its glow warms up a little.
function FloorProps.sold(self: FloorProps, size: number?)
	Warmth.kick(self.warmth, size)
end

-- Finds the Core to light up. The server may not have built it yet, so this is tried again now and then.
function FloorProps.findCore(self: FloorProps)
	if self.core and self.core:IsDescendantOf(workspace) then
		return
	end
	local at: Instance? = workspace
	for _, name in { "World", "Plots", `Plot{self.plotIndex}`, `Floor{self.floor}`, "IntakeGlow" } do
		at = at and at:FindFirstChild(name)
	end
	if at and at:IsA("BasePart") then
		self.core = at
		self.coreColor = at.Color
	else
		self.core = nil
	end
end

-- Makes a node's glow breathe towards `color`, or stops it with nil.
function FloorProps.charge(self: FloorProps, index: number, color: Color3?)
	local node = self.nodes[index]
	if node then
		node.charged = color
	end
end

-- How far across a Geode its cracks run, from its middle, in studs, how thick they are, and what colour: the light of
-- the gems inside.
local CRACK_REACH = 3.3
local CRACK_STUDS = 0.22
-- Just above the rock, so the cracks show where its top is uneven.
local CRACK_LIFT = 0.045
local CRACK_COLOR = Color3.fromHex(Visuals.items.geode.color):Lerp(WHITE, 0.35)

-- Lays a Geode's cracks on the top of its rock.
local function makeCracks(self: FloorProps, node: Node, index: number, total: number): { { BasePart } }
	-- The rock's base, from its lowest part.
	local base = math.huge
	for _, home in node.parts do
		base = math.min(base, home.frame.Y - home.part.Size.Y / 2)
	end
	local function onRock(x: number, y: number): Vector3
		local across, along = x * CRACK_REACH, y * CRACK_REACH
		local height = base - node.at.Y + CrackPaths.geodeTop(math.sqrt(across * across + along * along)) + CRACK_LIFT
		return (node.at * CFrame.new(across, height, along)).Position
	end
	local cracks: { { BasePart } } = {}
	local seed = self.plotIndex * 1000 + self.floor * 50 + index
	for _, crack in CrackPaths.make(seed, total, 0.64) do
		local parts: { BasePart } = {}
		for _, line in crack.lines do
			local last = onRock(line[1].x, line[1].y)
			for i = 2, #line do
				local point = onRock(line[i].x, line[i].y)
				local length = (point - last).Magnitude
				local part: BasePart = Pieces.block(
					Vector3.new(CRACK_STUDS, CRACK_STUDS, length + CRACK_STUDS),
					CRACK_COLOR,
					Enum.Material.Neon
				)
				part.Name = "Crack"
				part.CFrame = CFrame.lookAt((last + point) / 2, point)
				part.Transparency = 1
				part.Parent = self.model
				table.insert(parts, part)
				-- It shakes with the rock.
				table.insert(node.parts, { part = part, frame = part.CFrame })
				last = point
			end
		end
		table.insert(cracks, parts)
	end
	return cracks
end

-- Shows `done` of a Geode's `total` cracks. None once it's cracked open, or before its first hit.
function FloorProps.crack(self: FloorProps, index: number, done: number, total: number)
	local node = self.nodes[index]
	if node == nil then
		return
	end
	local shown = if done >= total then 0 else done
	if node.cracks == nil and shown > 0 then
		node.cracks = makeCracks(self, node, index, total)
	end
	local cracks: { { BasePart } } = node.cracks or {}
	for i, parts in cracks do
		for _, part in parts do
			part.Transparency = if i <= shown then 0 else 1
		end
	end
end

-- The top of a node, where hits land.
function FloorProps.nodeTop(self: FloorProps, index: number): Vector3?
	local node = self.nodes[index]
	return node and (node.at * CFrame.new(0, 3, 0)).Position
end

-- Shakes a node that was hit from somewhere.
function FloorProps.hit(self: FloorProps, index: number, from: Vector3)
	local node = self.nodes[index]
	if node then
		local away = node.at:PointToObjectSpace(from) * Vector3.new(-1, 0, -1)
		-- It tips over the side that is furthest from the hit.
		node.tip = if away.Magnitude > 0.1 then Vector3.new(0, 1, 0):Cross(away.Unit) else Vector3.xAxis
		node.hitAt = os.clock()
	end
end

local function shake(node: Node, now: number)
	local t = (now - node.hitAt) / SHAKE_SECONDS
	if node.hitAt == 0 then
		return
	end
	local lean = 0
	if t < 1 then
		lean = SHAKE_RADIANS * math.sin(t * 3 * math.pi) * (1 - t)
	else
		node.hitAt = 0
	end
	local turned = node.at * CFrame.fromAxisAngle(node.tip, lean) * node.at:Inverse()
	for _, home in node.parts do
		home.part.CFrame = turned * home.frame
	end
end

-- Makes the Geode rocks call out, while a quest wants gems.
function FloorProps.setTreasure(isCalling: boolean)
	calling = isCalling
end

-- Twinkles the glints over a Geode rock, and turns its light through the gem colours.
local function twinkle(treasure: Treasure, now: number)
	local still = GuiService.ReducedMotionEnabled
	local look = if calling then CALLING else CALM
	for _, glint in treasure.glints do
		local beat = if still then 0.5 else 0.5 + 0.5 * math.sin(now * 2.4 + glint.phase)
		local bob = if still then 0 else math.sin(now * 1.3 + glint.phase) * 0.35
		local grow = look.glint * (0.75 + 0.5 * beat)
		glint.part.Size = Vector3.one * GLINT_STUDS * grow
		glint.part.CFrame = glint.home
			* CFrame.new(0, bob, 0)
			* CFrame.Angles(0, if still then 0 else now * 1.5 + glint.phase, math.rad(45))
		glint.part.Transparency = 0.35 * (1 - beat)
	end
	local hue = (now / HUE_SECONDS) % 1
	local index = math.floor(hue * #GLINT_GEMS) + 1
	local after = index % #GLINT_GEMS + 1
	local blend = hue * #GLINT_GEMS - (index - 1)
	treasure.light.Color = Colors.of(Visuals.items[GLINT_GEMS[index]].color)
		:Lerp(Colors.of(Visuals.items[GLINT_GEMS[after]].color), blend)
	local pulse = if still then 0.5 else 0.5 + 0.5 * math.sin(now * 2)
	treasure.light.Brightness = look.light * (0.7 + 0.3 * pulse)
	treasure.light.Range = look.range
	treasure.sparkles.Rate = look.rate
end

-- Pulses the nodes and the Core. Only for the floor the player is looking at.
function FloorProps.pulse(self: FloorProps, now: number, dt: number)
	local still = GuiService.ReducedMotionEnabled
	for _, node in self.nodes do
		shake(node, now)
		if node.treasure then
			twinkle(node.treasure, now)
		end
		local heat = if node.hitAt > 0 then math.max(1 - (now - node.hitAt) / SHAKE_SECONDS, 0) else 0
		local charged = node.charged
		local charge = if charged
			then CHARGE_DEPTH * (if still then 0.5 else 0.5 + 0.5 * math.sin(now / CHARGE_SECONDS * 2 * math.pi))
			else 0
		for _, glow in node.glows do
			local wave = math.sin(now / PULSE_SECONDS * 2 * math.pi + glow.phase)
			local level = 1 + PULSE_DEPTH * wave
			local color = glow.color
			local lit =
				Color3.new(math.min(color.R * level, 1), math.min(color.G * level, 1), math.min(color.B * level, 1))
			if charged then
				lit = lit:Lerp(charged, charge)
			end
			glow.part.Color = lit:Lerp(WHITE, heat * 0.8)
		end
	end
	local warmth = self.warmth
	if warmth.heat > 0 or warmth.level > 0 then
		local level = Warmth.step(warmth, dt)
		if self.core then
			self.core.Color = self.coreColor:Lerp(FLASH, WARMEST * level)
		end
	end
end

function FloorProps.destroy(self: FloorProps)
	if self.core then
		self.core.Color = self.coreColor
	end
	self.model:Destroy()
end

return FloorProps
