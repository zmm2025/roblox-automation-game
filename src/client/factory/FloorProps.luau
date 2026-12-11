--!strict
-- What goes with the factory on a plot's open floor: the ore nodes, and the flash of the Core when it sells something. The
-- Core itself is part of the world, see src/server/world/FloorBuilder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Pieces = require(script.Parent.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Glow = { part: BasePart, color: Color3, phase: number }

type Node = {
	-- The middle of it, on the floor.
	at: CFrame,
	parts: { { part: BasePart, frame: CFrame } },
	glows: { Glow },
	-- When it was last hit, and which way that tips it.
	hitAt: number,
	tip: Vector3,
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
-- How far a node's colour goes towards its tint.
local TINT = 0.7

local FloorProps = {}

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

-- The rarest thing that a mixed vein gives: the one that comes up least.
local function rarestOf(cycle: { string }): string
	local counts: { [string]: number } = {}
	for _, item in cycle do
		counts[item] = (counts[item] or 0) + 1
	end
	local rarest = cycle[1]
	for item, count in counts do
		if count < counts[rarest] then
			rarest = item
		end
	end
	return rarest
end

-- Colours a node that borrows another layer's model, and a mixed vein's glow.
local function tint(node: any, glows: { Glow }, parts: { BasePart })
	local tintHex = Visuals.nodeTints[node.item]
	if tintHex then
		local color = Color3.fromHex(tintHex)
		for _, part in parts do
			part.Color = part.Color:Lerp(color, TINT)
		end
	end
	local rare = node.cycle and Visuals.items[rarestOf(node.cycle)]
	local glowColor = if rare then Color3.fromHex(rare.color) elseif tintHex then Color3.fromHex(tintHex) else nil
	if glowColor then
		for _, glow in glows do
			glow.part.Color = glowColor
			glow.color = glowColor
		end
	end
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
	for index, node in (if def then def.nodes else {}) :: { any } do
		local name = Visuals.nodes[node.item]
		if name then
			local at = middle(node.x, node.z, size, size)
			local glows, parts = place(model, name, at)
			tint(node, glows, parts)
			local homes = {}
			for _, part in parts do
				table.insert(homes, { part = part, frame = part.CFrame })
			end
			nodes[index] = { at = at, parts = homes, glows = glows, hitAt = 0, tip = Vector3.xAxis }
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
	for _, name in { "World", "Plots", `Plot{self.plotIndex}`, `Floor{self.floor}`, "Cave", "Core", "IntakeGlow" } do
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

-- Pulses the nodes and the Core. Only for the floor the player is looking at.
function FloorProps.pulse(self: FloorProps, now: number, dt: number)
	for _, node in self.nodes do
		shake(node, now)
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
