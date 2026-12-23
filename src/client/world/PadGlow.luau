--!strict
-- Light and motes rise from the two inset rings of each active pad on this layer.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Viewer = require(script.Parent.Parent.camera.Viewer)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local PadGlow = {}

local FIND_SECONDS = 1
local COLUMN_STUDS = 13
-- How long one breath of the ring takes. Slow: nothing here should flash.
local BREATH_SECONDS = 2

type Pad = {
	base: Attachment,
	top: Attachment,
	beam: Beam,
	motes: ParticleEmitter,
	layer: number,
	lit: boolean,
}

local pads: { [BasePart]: Pad } = {}
local function dress(ring: BasePart): Pad
	local color = ring.Color
	local base = Instance.new("Attachment")
	base.Parent = ring
	base.Position = Vector3.yAxis * (ring.Size.Y / 2)
	local top = Instance.new("Attachment")
	top.Parent = ring
	top.Position = base.Position + Vector3.yAxis * COLUMN_STUDS
	local beam = Instance.new("Beam")
	beam.Attachment0 = base
	beam.Attachment1 = top
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = ring.Size.X
	beam.Width1 = ring.Size.X * 0.65
	beam.Segments = 1
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Enabled = false
	beam.Parent = ring

	local motes = Instance.new("ParticleEmitter")
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	motes.Lifetime = NumberRange.new(1.6, 2.4)
	motes.Speed = NumberRange.new(3, 5)
	motes.SpreadAngle = Vector2.new(0, 0)
	motes.Enabled = false
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.Rate = 7
	motes.Parent = ring

	return {
		base = base,
		top = top,
		beam = beam,
		motes = motes,
		layer = WorldConfig.layerOfY(ring.Position.Y) or 0,
		lit = false,
	}
end

local function find()
	local world = workspace:FindFirstChild("World")
	local plots = world and world:FindFirstChild("Plots")
	if plots == nil then
		return
	end
	for _, ring in plots:GetDescendants() do
		if ring.Name == "PadGlow" and ring:IsA("BasePart") and pads[ring] == nil then
			pads[ring] = dress(ring)
		end
	end
	for ring, pad in pads do
		if not ring:IsDescendantOf(plots) then
			pad.base:Destroy()
			pad.top:Destroy()
			pad.beam:Destroy()
			pad.motes:Destroy()
			pads[ring] = nil
		end
	end
end

local function frame()
	local clock = os.clock()
	local still = GuiService.ReducedMotionEnabled
	local layer = Viewer.layer()
	local breath = if still then 0.5 else 0.5 + 0.5 * math.sin(clock / BREATH_SECONDS * 2 * math.pi)
	for ring, pad in pads do
		local lit = ring.Transparency < 1 and pad.layer == layer
		if lit ~= pad.lit then
			pad.lit = lit
			ring.LocalTransparencyModifier = 0
			pad.beam.Enabled = lit
			pad.motes.Enabled = lit
		end
		if lit then
			ring.LocalTransparencyModifier = 0.25 - 0.2 * breath
		end
	end
end

function PadGlow.start()
	task.spawn(function()
		while true do
			find()
			task.wait(FIND_SECONDS)
		end
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.PadGlow", frame))
end

return PadGlow
