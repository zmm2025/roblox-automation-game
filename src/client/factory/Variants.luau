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
	light: PointLight?,
	trail: Trail?,
	-- Puts the rainbow ones out of step.
	hue: number,
}

local Variants = {}

-- How high up an item its middle is.
local MIDDLE = 0.75
local BEAM_WIDTH = 0.5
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

	local beam = Pieces.block(Vector3.new(art.beam, BEAM_WIDTH, BEAM_WIDTH), color, Enum.Material.Neon)
	beam.Name = "Beam"
	beam.Shape = Enum.PartType.Cylinder
	beam.Transparency = 0.55
	beam.CFrame = HIDDEN

	local trailColors = if art.rainbow then rainbowSequence() else ColorSequence.new(color)
	local aura: Aura = {
		variant = variant,
		art = art,
		parts = { bubble, beam },
		offsets = {
			CFrame.new(0, MIDDLE, 0),
			CFrame.new(0, MIDDLE + art.beam / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		},
		sparkles = newSparkles(bubble, color, art.sparkles),
		light = if art.light then newLight(bubble, color, art.light) else nil,
		trail = if art.trail then newTrail(bubble, trailColors) else nil,
		hue = hues,
	}
	hues = (hues + 0.37) % 1
	bubble.Parent = host
	beam.Parent = host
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
