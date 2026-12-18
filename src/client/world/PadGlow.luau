--!strict
-- Dresses the lift pads the server builds, on the floor the player is on: a ring of light on the floor round each one,
-- a soft column of light over it that fades as it rises, and motes drifting up through it. All in the pad's own colour,
-- the layer's accent. The server's solid tube of light is hidden here, as it read as a glass tube rather than light, and
-- so is its chevron: the pad's buttons (see Signs) sit where it was and say where it goes. A pad with nowhere to go is dark, as the server leaves it. Only for show, so each
-- client has its own.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Viewer = require(script.Parent.Parent.camera.Viewer)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local PadGlow = {}

local FIND_SECONDS = 1
-- How wide the ring is and how tall the column of light is, in studs.
local RING_STUDS = 13.5
local COLUMN_STUDS = 13
-- How long one breath of the ring takes. Slow: nothing here should flash.
local BREATH_SECONDS = 2

type Pad = {
	shine: BasePart,
	-- The server's chevron, which says whether the pad is lit.
	chevrons: { BasePart },
	folder: Folder,
	ring: BasePart,
	beam: Beam,
	motes: ParticleEmitter,
	layer: number,
	lit: boolean,
}

local pads: { [BasePart]: Pad } = {}
local holder: Folder? = nil

local function holderOf(): Folder
	if holder == nil then
		local folder = Instance.new("Folder")
		folder.Name = "PadGlow"
		folder.Parent = workspace
		holder = folder
	end
	return holder :: Folder
end

local function dress(shine: BasePart): Pad
	local color = shine.Color
	-- The tube is centred halfway up, so its foot is half its height down.
	local foot = shine.CFrame * CFrame.new(0, -shine.Size.Y / 2, 0)
	local floor = CFrame.new(foot.Position)

	local folder = Instance.new("Folder")
	folder.Name = "Pad"

	local ring = Instance.new("Part")
	ring.Name = "Ring"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.12, RING_STUDS, RING_STUDS)
	ring.CFrame = floor * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Parent = folder

	local base = Instance.new("Attachment")
	base.Parent = ring
	base.WorldPosition = floor.Position
	local top = Instance.new("Attachment")
	top.Parent = ring
	top.WorldPosition = floor.Position + Vector3.yAxis * COLUMN_STUDS
	local beam = Instance.new("Beam")
	beam.Attachment0 = base
	beam.Attachment1 = top
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = 10
	beam.Width1 = 7
	beam.Segments = 1
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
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
	-- The ring's own X runs up, as a cylinder's does: the motes rise from all over it.
	motes.EmissionDirection = Enum.NormalId.Right
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.Rate = 7
	motes.Parent = ring

	local chevrons = {}
	local model = shine.Parent
	if model then
		for _, part in model:GetChildren() do
			if part.Name == "PadChevron" and part:IsA("BasePart") then
				table.insert(chevrons, part)
				part.LocalTransparencyModifier = 1
			end
		end
	end
	shine.LocalTransparencyModifier = 1
	return {
		shine = shine,
		chevrons = chevrons,
		folder = folder,
		ring = ring,
		beam = beam,
		motes = motes,
		layer = WorldConfig.layerOfY(floor.Position.Y) or 0,
		lit = false,
	}
end

local function forget(shine: BasePart)
	local pad = pads[shine]
	pads[shine] = nil
	if pad then
		pad.folder:Destroy()
	end
end

local function find()
	local world = workspace:FindFirstChild("World")
	local plots = world and world:FindFirstChild("Plots")
	if plots == nil then
		return
	end
	for _, shine in plots:GetDescendants() do
		if shine.Name == "PadShine" and shine:IsA("BasePart") and pads[shine] == nil then
			pads[shine] = dress(shine)
		end
	end
	for shine in pads do
		if not shine:IsDescendantOf(plots) then
			forget(shine)
		end
	end
end

local function frame()
	local clock = os.clock()
	local still = GuiService.ReducedMotionEnabled
	local layer = Viewer.layer()
	local breath = if still then 0.5 else 0.5 + 0.5 * math.sin(clock / BREATH_SECONDS * 2 * math.pi)
	for _, pad in pads do
		-- The server lights a pad up by showing its parts.
		local active = #pad.chevrons > 0 and pad.chevrons[1].Transparency < 1
		local lit = active and pad.layer == layer
		if lit ~= pad.lit then
			pad.lit = lit
			pad.folder.Parent = if lit then holderOf() else nil
			pad.motes.Enabled = lit
		end
		if lit then
			pad.ring.Transparency = 0.45 - 0.2 * breath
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
	RunService.Heartbeat:Connect(frame)
end

return PadGlow
