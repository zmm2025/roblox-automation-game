--!strict
-- What goes with the factory on a plot's open floor: the ore nodes, and the flash of the Core when it sells something. The
-- Core itself is part of the world, see src/server/world/FloorBuilder.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Pieces = require(script.Parent.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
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
}

export type FloorProps = {
	plotIndex: number,
	floor: number,
	model: Model,
	-- By their place in the content.
	nodes: { [number]: Node },
	-- The glowing part of the Core's intake, once the server has built it, and its colour.
	core: BasePart?,
	coreColor: Color3,
	-- Where sold items go in.
	mouth: Vector3,
	-- How brightly the Core is flashing, from 0 to 1.
	flash: number,
}

local PULSE_SECONDS = 2.2
local PULSE_DEPTH = 0.3
local SHAKE_SECONDS = 0.22
local SHAKE_RADIANS = 0.16
local WHITE = Color3.new(1, 1, 1)
-- What the Core flashes to when it sells something, no brighter than other glowing parts.
local FLASH = Color3.new():Lerp(WHITE, Visuals.glowBrightness)

-- The gems a Geode rock's glints show, and how they sit over it: a few studs up, around its middle.
local GLINT_GEMS = { "gem_rare", "gem_legendary", "gem_epic", "gem_uncommon" }
local GLINT_STUDS = 0.7
local GLINT_RING = 1.6
local GLINT_HEIGHT = 3.4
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

-- Adds a model and returns its glowing parts, and all of them.
local function place(parent: Instance, name: string, at: CFrame): ({ Glow }, { BasePart })
	local glows: { Glow } = {}
	local parts: { BasePart } = {}
	for _, piece in Pieces.of(name) do
		local part = piece.part:Clone()
		part.Name = name
		part.CFrame = at * piece.offset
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

	local def = Content.floors[floor]
	local nodes: { [number]: Node } = {}
	local size = Content.nodeSize
	local isOwn = Players.LocalPlayer and Players.LocalPlayer:GetAttribute("PlotIndex") == plotIndex
	for index, node in (if def then def.nodes else {}) :: { any } do
		local name = Visuals.nodes[node.item]
		if name then
			local at = middle(node.x, node.z, size, size)
			local glows, parts = place(model, name, at)
			local homes = {}
			for _, part in parts do
				table.insert(homes, { part = part, frame = part.CFrame })
			end
			local treasure = if isOwn
					and node.item == "geode"
					and #parts > 0
				then addTreasure(model, at, parts)
				else nil
			nodes[index] =
				{ at = at, parts = homes, glows = glows, hitAt = 0, tip = Vector3.xAxis, treasure = treasure }
		end
	end
	local core = Content.core
	local coreAt = middle(core.x, core.z, core.width, core.depth)
	model.Parent = parent
	return {
		plotIndex = plotIndex,
		floor = floor,
		model = model,
		nodes = nodes,
		core = nil,
		coreColor = WHITE,
		mouth = coreAt * Vector3.new(0, 3.2, -4),
		flash = 0,
	}
end

-- Finds the Core to flash. The server may not have built it yet, so this is tried again now and then.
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
	for _, node in self.nodes do
		shake(node, now)
		if node.treasure then
			twinkle(node.treasure, now)
		end
		local heat = if node.hitAt > 0 then math.max(1 - (now - node.hitAt) / SHAKE_SECONDS, 0) else 0
		for _, glow in node.glows do
			local wave = math.sin(now / PULSE_SECONDS * 2 * math.pi + glow.phase)
			local level = 1 + PULSE_DEPTH * wave
			local color = glow.color
			local lit =
				Color3.new(math.min(color.R * level, 1), math.min(color.G * level, 1), math.min(color.B * level, 1))
			glow.part.Color = lit:Lerp(WHITE, heat * 0.8)
		end
	end
	if self.flash > 0 then
		self.flash = math.max(self.flash - dt * 5, 0)
		if self.core then
			self.core.Color = self.coreColor:Lerp(FLASH, self.flash)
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
