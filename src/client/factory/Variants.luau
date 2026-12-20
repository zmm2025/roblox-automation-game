--!strict
-- The bubble, beam of light and sparkles that go along with a rare item. Reused from one item to the next.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local Pieces = require(script.Parent.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

export type Aura = {
	variant: string,
	art: Visuals.Variant,
	-- Moved along with the item.
	parts: { BasePart },
	offsets: { CFrame },
	sparkles: ParticleEmitter,
	-- The beam of light over it, and the soft glow round that.
	beams: { Beam },
	light: PointLight?,
	trail: Trail?,
	-- Puts the rainbow ones out of step.
	hue: number,
}

local Variants = {}

-- How high up an item its middle is.
local MIDDLE = 0.75
-- The beam is widest at the item and narrows a little as it fades to nothing at the top, so it reads as light and
-- never ends in a cut. The glow round it is wider and fainter.
-- How much taller than the variant's own beam length, as it fades for most of the way.
local BEAM_STRETCH = 2.4
local BEAM_WIDTH = 0.55
local BEAM_TOP_WIDTH = 0.3
local GLOW_WIDTH = 1.6
local BEAM_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.3),
	NumberSequenceKeypoint.new(0.35, 0.55),
	NumberSequenceKeypoint.new(1, 1),
})
local GLOW_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.75),
	NumberSequenceKeypoint.new(0.5, 0.9),
	NumberSequenceKeypoint.new(1, 1),
})
local RAINBOW_SECONDS = 1.6
local HIDDEN = CFrame.new(0, 10_000, 0)

local spare: { [string]: { Aura } } = {}
local inUse: { [Aura]: boolean } = {}
local host: Instance? = nil
local hues = 0

local function newSparkles(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Enabled = false
	sparkles.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Brightness = 2
	sparkles.Lifetime = NumberRange.new(0.5, 0.9)
	sparkles.Rate = rate
	sparkles.Speed = NumberRange.new(0.5, 2.5)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Rotation = NumberRange.new(0, 360)
	sparkles.RotSpeed = NumberRange.new(-120, 120)
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, 0.8),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Parent = parent
	return sparkles
end

local function newLight(parent: Instance, color: Color3, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 2
	light.Shadows = false
	light.Enabled = false
	light.Parent = parent
	return light
end

local function newTrail(parent: Instance, colors: ColorSequence): Trail
	local function attachment(y: number): Attachment
		local made = Instance.new("Attachment")
		made.Position = Vector3.new(0, y, 0)
		made.Parent = parent
		return made
	end
	local trail = Instance.new("Trail")
	trail.Attachment0 = attachment(0.6)
	trail.Attachment1 = attachment(-0.6)
	trail.Color = colors
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Lifetime = 0.9
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Enabled = false
	trail.Parent = parent
	return trail
end

-- A shaft of light from an item straight up, `height` studs, fading out as it goes.
local function newBeams(parent: Instance, color: Color3, height: number): { Beam }
	local bottom = Instance.new("Attachment")
	bottom.Name = "BeamBottom"
	bottom.Parent = parent
	local top = Instance.new("Attachment")
	top.Name = "BeamTop"
	top.Position = Vector3.new(0, height, 0)
	top.Parent = parent
	local function beam(width0: number, width1: number, fade: NumberSequence): Beam
		local made = Instance.new("Beam")
		made.Attachment0 = bottom
		made.Attachment1 = top
		made.Color = ColorSequence.new(color)
		made.FaceCamera = true
		made.LightEmission = 1
		made.LightInfluence = 0
		made.Brightness = 2
		made.Segments = 16
		made.Transparency = fade
		made.Width0 = width0
		made.Width1 = width1
		made.Parent = parent
		return made
	end
	return { beam(BEAM_WIDTH, BEAM_TOP_WIDTH, BEAM_FADE), beam(GLOW_WIDTH, GLOW_WIDTH * 0.6, GLOW_FADE) }
end

local function rainbowSequence(): ColorSequence
	local keys = {}
	for i = 0, 6 do
		table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6 % 1, 0.85, 1)))
	end
	return ColorSequence.new(keys)
end

local function newAura(variant: string): Aura
	local art = Visuals.variants[variant]
	local color = Colors.of(art.color)

	local bubble = Pieces.block(Vector3.one * art.bubble, color, Enum.Material.ForceField)
	bubble.Name = "Aura"
	bubble.Shape = Enum.PartType.Ball
	bubble.Transparency = 0.1
	bubble.CFrame = HIDDEN

	local trailColors = if art.rainbow then rainbowSequence() else ColorSequence.new(color)
	local aura: Aura = {
		variant = variant,
		art = art,
		parts = { bubble },
		offsets = { CFrame.new(0, MIDDLE, 0) },
		sparkles = newSparkles(bubble, color, art.sparkles),
		beams = newBeams(bubble, color, art.beam * BEAM_STRETCH),
		light = if art.light then newLight(bubble, color, art.light) else nil,
		trail = if art.trail then newTrail(bubble, trailColors) else nil,
		hue = hues,
	}
	hues = (hues + 0.37) % 1
	bubble.Parent = host
	return aura
end

-- An aura for an item of a variant, to be moved with it. `at` is where the item is.
function Variants.take(variant: string, at: CFrame): Aura?
	if Visuals.variants[variant] == nil then
		return nil
	end
	local list = spare[variant]
	local aura = list and table.remove(list) or newAura(variant)
	for i, part in aura.parts do
		part.CFrame = at * aura.offsets[i]
	end
	aura.sparkles.Enabled = true
	if aura.light then
		aura.light.Enabled = true
	end
	if aura.trail then
		-- So that it doesn't stretch from wherever it was last.
		aura.trail:Clear()
		aura.trail.Enabled = true
	end
	inUse[aura] = true
	return aura
end

-- Puts an aura back.
function Variants.give(aura: Aura)
	inUse[aura] = nil
	aura.sparkles.Enabled = false
	if aura.light then
		aura.light.Enabled = false
	end
	if aura.trail then
		aura.trail.Enabled = false
		aura.trail:Clear()
	end
	for _, part in aura.parts do
		part.CFrame = HIDDEN
	end
	local list = spare[aura.variant]
	if list == nil then
		list = {}
		spare[aura.variant] = list
	end
	table.insert(list, aura)
end

-- The colour of a rainbow aura right now.
function Variants.rainbow(aura: Aura, now: number): Color3
	return Color3.fromHSV((now / RAINBOW_SECONDS + aura.hue) % 1, 0.8, 1)
end

function Variants.frame(now: number)
	for aura in inUse do
		if aura.art.rainbow then
			local color = Variants.rainbow(aura, now)
			for _, part in aura.parts do
				part.Color = color
			end
			local sequence = ColorSequence.new(color)
			for _, beam in aura.beams do
				beam.Color = sequence
			end
		end
	end
end

function Variants.start(parent: Instance)
	host = parent
end

function Variants.stop()
	local function destroy(aura: Aura)
		for _, part in aura.parts do
			part:Destroy()
		end
	end
	for aura in inUse do
		destroy(aura)
	end
	for _, list in spare do
		for _, aura in list do
			destroy(aura)
		end
	end
	table.clear(inUse)
	table.clear(spare)
	host = nil
end

return Variants
