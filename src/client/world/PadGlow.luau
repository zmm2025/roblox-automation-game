--!strict
-- Light and motes rise from the two inset rings of each active pad on this layer. From the pad home on the Top Level only
-- the motes do: on a pad that wide the light was a pale wall in front of its button and whoever stood on it.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Viewer = require(script.Parent.Parent.camera.Viewer)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")
local Store = require("../state/Store")

local PadGlow = {}

local FIND_SECONDS = 1
local COLUMN_STUDS = 13
-- How long one breath of the ring takes. Slow: nothing here should flash.
local BREATH_SECONDS = 2
-- The pad on the Top Level, as WorldBuilder makes it.
local RIM_PAD = "RimSpawn"

type Pad = {
	-- What was put on it, to take off again.
	column: { Instance },
	beam: Beam?,
	motes: ParticleEmitter,
	layer: number,
	lit: boolean,
	isRim: boolean,
}

local pads: { [BasePart]: Pad } = {}
-- The column of light over a Lift pad's rings: the beam, and the two attachments that hold it.
local function columnOver(ring: BasePart): (Beam, { Instance })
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
	beam.Color = ColorSequence.new(ring.Color)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Enabled = false
	beam.Parent = ring
	return beam, { base, top, beam }
end

-- `ring` is a Lift pad's glowing rings, or for the pad on the Top Level the unseen part that holds it.
local function dress(ring: BasePart, isRim: boolean): Pad
	local color = ring.Color
	local beam: Beam?, column: { Instance } = nil, {}
	if not isRim then
		beam, column = columnOver(ring)
	end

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
	motes.Shape = if isRim then Enum.ParticleEmitterShape.Cylinder else Enum.ParticleEmitterShape.Box
	motes.Rate = 7
	motes.Parent = ring

	return {
		column = column,
		beam = beam,
		motes = motes,
		layer = WorldConfig.layerOfY(ring.Position.Y) or 0,
		lit = false,
		isRim = isRim,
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
			pads[ring] = dress(ring, false)
		end
	end
	local shaft = world and world:FindFirstChild("Shaft")
	local rim = shaft and shaft:FindFirstChild(RIM_PAD)
	if rim and rim:IsA("BasePart") and pads[rim] == nil then
		pads[rim] = dress(rim, true)
	end
	for ring, pad in pads do
		if not ring:IsDescendantOf(world :: Instance) then
			for _, thing in pad.column do
				thing:Destroy()
			end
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
		if pad.isRim then
			-- Not in a camera scene. How the pad itself looks is left alone.
			local lit = pad.layer == layer and Store.cinematic() == nil
			if lit ~= pad.lit then
				pad.lit = lit
				pad.motes.Enabled = lit
			end
			continue
		end
		local lit = ring.Transparency < 1 and pad.layer == layer
		if lit ~= pad.lit then
			pad.lit = lit
			ring.LocalTransparencyModifier = 0
			if pad.beam then
				pad.beam.Enabled = lit
			end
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
