--!strict
-- What goes with the factory on a plot's open floor: the ore nodes, and the flash of the Core when it sells something. The
-- Core itself is part of the world, see src/server/world/FloorBuilder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Pieces = require(script.Parent.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Glow = { part: BasePart, color: Color3, phase: number }

export type FloorProps = {
	plotIndex: number,
	floor: number,
	model: Model,
	nodes: { Glow },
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
local WHITE = Color3.new(1, 1, 1)
-- What the Core flashes to when it sells something, no brighter than other glowing parts.
local FLASH = Color3.new():Lerp(WHITE, Visuals.glowBrightness)

local FloorProps = {}

-- Adds a model and returns its glowing parts.
local function place(parent: Instance, name: string, at: CFrame): { Glow }
	local glows: { Glow } = {}
	for _, piece in Pieces.of(name) do
		local part = piece.part:Clone()
		part.Name = name
		part.CFrame = at * piece.offset
		part.Parent = parent
		if piece.role == "Glow" then
			table.insert(glows, { part = part, color = part.Color, phase = at.X * 0.13 + at.Z * 0.29 })
		end
	end
	return glows
end

function FloorProps.new(plotIndex: number, floor: number, parent: Instance): FloorProps
	local model = Instance.new("Model")
	model.Name = "Props"
	local function middle(x: number, z: number, width: number, depth: number): CFrame
		return WorldConfig.cellToWorld(plotIndex, floor, x + (width - 1) / 2, z + (depth - 1) / 2)
	end

	local def = Content.floors[floor]
	local nodes: { Glow } = {}
	local size = Content.nodeSize
	for _, node in (if def then def.nodes else {}) :: { any } do
		local name = Visuals.nodes[node.item]
		if name then
			for _, glow in place(model, name, middle(node.x, node.z, size, size)) do
				table.insert(nodes, glow)
			end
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

-- Pulses the nodes and the Core. Only for the floor the player is looking at.
function FloorProps.pulse(self: FloorProps, now: number, dt: number)
	for _, glow in self.nodes do
		local wave = math.sin(now / PULSE_SECONDS * 2 * math.pi + glow.phase)
		local level = 1 + PULSE_DEPTH * wave
		local color = glow.color
		glow.part.Color =
			Color3.new(math.min(color.R * level, 1), math.min(color.G * level, 1), math.min(color.B * level, 1))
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
