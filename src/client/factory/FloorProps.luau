--!strict
-- What is always on a plot's open floor: the ore nodes, the Core's intake and the lift pad.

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
	core: { Glow },
	-- Where sold items go in.
	mouth: Vector3,
	-- How brightly the Core is flashing, from 0 to 1.
	flash: number,
	-- The server's parts that the intake takes the place of.
	hidden: { BasePart },
}

-- The world's own plainer intake, in workspace.World.Plots.Plot1.Floor1.Cave.Core.
local REPLACED = { "Base", "Trim", "Intake" }
-- The turntable on the intake, which would be inside the Core's column.
local LEFT_OUT = "Spin"

local PULSE_SECONDS = 2.2
local PULSE_DEPTH = 0.3
local WHITE = Color3.new(1, 1, 1)

local FloorProps = {}

-- Adds a model and returns its glowing parts.
local function place(parent: Instance, name: string, at: CFrame, leaveOut: string?): { Glow }
	local glows: { Glow } = {}
	for _, piece in Pieces.of(name) do
		if piece.role ~= leaveOut then
			local part = piece.part:Clone()
			part.Name = name
			part.CFrame = at * piece.offset
			part.Parent = parent
			if piece.role == "Glow" then
				table.insert(glows, { part = part, color = part.Color, phase = at.X * 0.13 + at.Z * 0.29 })
			end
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
	local coreGlows = place(model, Visuals.core, coreAt, LEFT_OUT)
	local pad = WorldConfig.LIFT_PAD
	place(model, Visuals.liftPad, middle(pad.x0, pad.z0, pad.x1 - pad.x0 + 1, pad.z1 - pad.z0 + 1))
	model.Parent = parent
	return {
		plotIndex = plotIndex,
		floor = floor,
		model = model,
		nodes = nodes,
		core = coreGlows,
		mouth = coreAt * Vector3.new(0, 3.2, -4),
		flash = 0,
		hidden = {},
	}
end

-- Hides what the intake stands in for. The server may not have built it yet, so this is tried again now and then.
function FloorProps.hideOriginal(self: FloorProps)
	if #self.hidden > 0 and self.hidden[1]:IsDescendantOf(workspace) then
		return
	end
	table.clear(self.hidden)
	local at: Instance? = workspace
	for _, name in { "World", "Plots", `Plot{self.plotIndex}`, `Floor{self.floor}`, "Cave", "Core" } do
		at = at and at:FindFirstChild(name)
	end
	for _, name in (if at then REPLACED else {}) :: { string } do
		local part = (at :: Instance):FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
			table.insert(self.hidden, part)
		end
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
		for _, glow in self.core do
			glow.part.Color = glow.color:Lerp(WHITE, self.flash)
		end
	end
end

function FloorProps.destroy(self: FloorProps)
	for _, part in self.hidden do
		part.LocalTransparencyModifier = 0
	end
	self.model:Destroy()
end

return FloorProps
