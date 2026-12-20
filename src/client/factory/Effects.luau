--!strict
-- Short-lived effects: bursts of sparks, dust, rings that spread out, and soft pools of light on the floor. All of them
-- reuse the same few instances.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Comfort = require("../state/Comfort")
local Eye = require(script.Parent.Eye)
local Pieces = require(script.Parent.Pieces)
local SoftGlow = require(script.Parent.SoftGlow)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Effects = {}

local EMITTERS = 10
local RINGS = 8
local RING_SECONDS = 0.35
-- Further away than this, or on another floor, nothing is shown.
local REACH_STUDS = 160

type Ring = { part: Part, at: CFrame, size: number, startedAt: number, seconds: number }
-- A soft pool of light on the floor (see SoftGlow), spreading a little as it fades.
type Glow = { glow: SoftGlow.Glow, at: CFrame, size: number, startedAt: number, seconds: number }

local host: Part? = nil
local sparks: { ParticleEmitter } = {}
local dusts: { ParticleEmitter } = {}
local rings: { Ring } = {}
local glows: { Glow } = {}
local nextSpark, nextDust, nextRing, nextGlow = 1, 1, 1, 1

local GLOWS = 6
local GLOW_SECONDS = 0.6
-- Over the floor, so that it never flickers into it.
local GLOW_LIFT = 0.08

local perSecond = 8
local allowance = 0

local function emitter(parent: Instance): ParticleEmitter
	local attachment = Instance.new("Attachment")
	attachment.Parent = parent
	local particles = Instance.new("ParticleEmitter")
	particles.Enabled = false
	particles.EmissionDirection = Enum.NormalId.Top
	particles.Rotation = NumberRange.new(0, 360)
	particles.Parent = attachment
	return particles
end

local function newSparks(parent: Instance): ParticleEmitter
	local particles = emitter(parent)
	particles.LightEmission = 1
	particles.LightInfluence = 0
	particles.Brightness = 2
	particles.Lifetime = NumberRange.new(0.35, 0.65)
	particles.Speed = NumberRange.new(9, 18)
	particles.SpreadAngle = Vector2.new(65, 65)
	particles.Acceleration = Vector3.new(0, -32, 0)
	particles.RotSpeed = NumberRange.new(-260, 260)
	particles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	return particles
end

local function newDust(parent: Instance): ParticleEmitter
	local particles = emitter(parent)
	particles.Texture = "rbxasset://textures/particles/smoke_main.dds"
	particles.LightEmission = 0.4
	particles.LightInfluence = 0.2
	particles.Lifetime = NumberRange.new(0.3, 0.55)
	particles.Speed = NumberRange.new(7, 13)
	particles.SpreadAngle = Vector2.new(88, 88)
	particles.Drag = 7
	particles.Color = ColorSequence.new(Color3.fromHex("#e9dcff"))
	particles.Size = NumberSequence.new(1.2, 2.6)
	particles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	return particles
end

local function isSeen(position: Vector3): boolean
	return WorldConfig.layerOfY(position.Y) == Eye.floor and (position - Eye.position).Magnitude < REACH_STUDS
end

-- A burst of sparks. `always` is for the rare ones, which aren't held back when there are a lot.
function Effects.burst(position: Vector3, color: Color3, count: number, always: boolean?)
	if #sparks == 0 or not isSeen(position) then
		return
	end
	if not always then
		if allowance < 1 then
			return
		end
		allowance -= 1
	end
	local particles = sparks[nextSpark]
	nextSpark = nextSpark % #sparks + 1
	local attachment = particles.Parent :: Attachment
	attachment.WorldPosition = position
	particles.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
	-- Fewer at a lower Visual FX level.
	particles:Emit(Comfort.particles(count))
end

function Effects.dust(position: Vector3, count: number)
	if #dusts == 0 or not isSeen(position) then
		return
	end
	local particles = dusts[nextDust]
	nextDust = nextDust % #dusts + 1
	local attachment = particles.Parent :: Attachment
	attachment.WorldPosition = position
	particles:Emit(count)
end

-- A ring of light that spreads out to `size` studs across, over `seconds` if it is a slow one. A `wide` one, such as
-- the finale's shockwave, is shown however far away it is.
function Effects.ring(position: Vector3, color: Color3, size: number, seconds: number?, wide: boolean?)
	if #rings == 0 or not (wide or isSeen(position)) then
		return
	end
	local ring = rings[nextRing]
	nextRing = nextRing % #rings + 1
	ring.at = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	ring.size = size
	ring.startedAt = os.clock()
	ring.seconds = seconds or RING_SECONDS
	ring.part.Color = color
	ring.part.Parent = host
end

-- A soft pool of light on the floor, `size` studs across, in `color`, that spreads a little and fades. Brightest in the
-- middle with no edge to it, unlike a ring: for what is laid on the floor under a rare item.
function Effects.glow(position: Vector3, color: Color3, size: number, seconds: number?)
	if #glows == 0 or not isSeen(position) then
		return
	end
	local glow = glows[nextGlow]
	nextGlow = nextGlow % #glows + 1
	glow.at = CFrame.new(position + Vector3.yAxis * GLOW_LIFT)
	glow.size = size
	glow.startedAt = os.clock()
	glow.seconds = seconds or GLOW_SECONDS
	glow.glow:tint(color)
	glow.glow.part.Parent = host
end

function Effects.setRate(burstsPerSecond: number)
	perSecond = burstsPerSecond
end

function Effects.frame(now: number, dt: number)
	allowance = math.min(allowance + perSecond * dt, perSecond / 2)
	for _, glow in glows do
		local part = glow.glow.part
		if part.Parent then
			local t = (now - glow.startedAt) / glow.seconds
			if t >= 1 then
				part.Parent = nil
			else
				local size = glow.size * (0.7 + 0.3 * (1 - (1 - t) ^ 2))
				part.Size = Vector3.new(size, SoftGlow.THICK, size)
				part.CFrame = glow.at
				glow.glow:fade(t)
			end
		end
	end
	for _, ring in rings do
		local part = ring.part
		if part.Parent then
			local t = (now - ring.startedAt) / ring.seconds
			if t >= 1 then
				part.Parent = nil
			else
				local size = ring.size * (0.45 + 0.55 * (1 - (1 - t) ^ 2))
				part.Size = Vector3.new(0.12, size, size)
				part.CFrame = ring.at
				part.Transparency = 0.35 + 0.65 * t
			end
		end
	end
end

function Effects.start(parent: Instance)
	local part = Pieces.block(Vector3.one, Color3.new(1, 1, 1))
	part.Name = "Effects"
	part.Transparency = 1
	part.CFrame = CFrame.identity
	part.Parent = parent
	host = part
	for i = 1, EMITTERS do
		sparks[i] = newSparks(part)
		dusts[i] = newDust(part)
	end
	for i = 1, RINGS do
		local ring = Pieces.block(Vector3.one, Color3.new(1, 1, 1), Enum.Material.Neon)
		ring.Name = "Ring"
		ring.Shape = Enum.PartType.Cylinder
		rings[i] = { part = ring, at = CFrame.identity, size = 1, startedAt = 0, seconds = RING_SECONDS }
	end
	for i = 1, GLOWS do
		glows[i] = {
			glow = SoftGlow.new(Color3.new(1, 1, 1)),
			at = CFrame.identity,
			size = 1,
			startedAt = 0,
			seconds = GLOW_SECONDS,
		}
	end
end

function Effects.stop()
	for _, ring in rings do
		ring.part:Destroy()
	end
	for _, glow in glows do
		glow.glow.part:Destroy()
	end
	if host then
		host:Destroy()
	end
	host = nil
	table.clear(sparks)
	table.clear(dusts)
	table.clear(rings)
	table.clear(glows)
	nextSpark, nextDust, nextRing, nextGlow = 1, 1, 1, 1
end

return Effects
