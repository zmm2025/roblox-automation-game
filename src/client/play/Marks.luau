--!strict
-- Marks on things in the world worth walking over to, drawn on the thing itself rather than on a model over it: a ring
-- of light on the ground round it, a beam of light rising out of it that shows from across the shaft, sparks spitting
-- off it, a light, and a word over it all that shows through walls. The word comes up big, as news, and after a few
-- seconds shrinks to a small tag that stays on the thing, so that it never sits large in the middle of the view. Their
-- colour breathes between the mark's own and the colour it's tinted, slowly enough never to flash. Each kind keeps its
-- own few and moves them around.
--   local marks = Marks.pool("HyperVein", color, text, 6)
--   local mark = marks:take()   mark:tint(oreColor)   mark:place(foot, clock)   marks:give(mark)
-- `mark.since` is when its word came up, by os.clock: set it back to one that has been up a while, so it is small.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Comfort = require("../state/Comfort")
local Icons = require(ReplicatedStorage.Shared.Icons)
local Theme = require("../ui/Theme")
local WorldLabels = require("../ui/WorldLabels")

export type Mark = {
	folder: Folder,
	ring: BasePart,
	-- The bottom and top of the beam.
	base: Attachment,
	tip: Attachment,
	-- Where the sparks fly from: the top of the node.
	spout: Attachment,
	beam: Beam,
	light: PointLight,
	label: TextLabel,
	icon: Frame?,
	billboard: BillboardGui,
	-- When its word came up, by os.clock.
	since: number,
	sparks: ParticleEmitter,
	color: Color3,
	tinted: Color3,
	-- How much wider than usual its word is drawn: more than 1 for one with an icon and a few words.
	wide: number,
	-- How much taller than usual its word is drawn, for the lines it has.
	tall: number,
	tint: (self: Mark, color: Color3) -> (),
	place: (self: Mark, foot: Vector3, clock: number) -> (),
	-- Changes its word.
	say: (self: Mark, text: string) -> (),
}

export type Pool = {
	take: (self: Pool) -> Mark,
	give: (self: Pool, mark: Mark) -> (),
	-- How many have been made, for the counts of parts.
	made: number,
}

-- The word shows within this many studs.
local LABEL_STUDS = 260
-- How wide the ring on the ground is, how tall the beam is, and how far over the foot the word is, in studs.
local RING_STUDS = 11
local BEAM_STUDS = 30
local LABEL_HEIGHT = 9
-- The word's size in pixels: big as it comes up, and small once it has been up a while.
local LABEL_BIG = Vector2.new(250, 48)
local LABEL_SMALL = Vector2.new(128, 26)
-- How long it stays big, and how long it takes to shrink.
local BIG_SECONDS = 3
local SHRINK_SECONDS = 0.6
-- A small pop as it comes up.
local POP_SECONDS = 0.35
local POP = 1.2
local SPOUT_HEIGHT = 5
-- How long one breath of colour takes. Well under three a second, so it never reads as a flash.
local BREATH_SECONDS = 1.4

local Marks = {}

local root: Folder? = nil

local function parentOf(): Folder
	if root == nil then
		local folder = Instance.new("Folder")
		folder.Name = "Marks"
		folder.Parent = workspace
		root = folder
	end
	return root :: Folder
end

-- How far through its breath a mark is, from 0 to 1. Held halfway for players who asked for a still screen.
function Marks.breath(clock: number, still: boolean): number
	if still then
		return 0.5
	end
	return 0.5 + 0.5 * math.sin(clock / BREATH_SECONDS * 2 * math.pi)
end

-- How big the word is drawn, in pixels, `age` seconds after it came up.
function Marks.labelSize(age: number): Vector2
	if age < POP_SECONDS then
		local through = math.max(age, 0) / POP_SECONDS
		-- Out past its size and back.
		return LABEL_BIG * (1 + (POP - 1) * math.sin(through * math.pi))
	end
	local shrink = math.clamp((age - BIG_SECONDS) / SHRINK_SECONDS, 0, 1)
	local eased = shrink * shrink * (3 - 2 * shrink)
	return LABEL_BIG:Lerp(LABEL_SMALL, eased)
end

-- How much of the word's height the icon takes on a word of one line.
local ICON_SHARE = 0.9
-- How much taller the word is drawn for each line after the first.
local LINE_TALL = 0.75

-- How much taller than usual a word is drawn, for the lines it has: one line is drawn as usual.
function Marks.tallFor(text: string): number
	local _, breaks = string.gsub(text, "\n", "")
	return 1 + LINE_TALL * breaks
end

local function place(self: Mark, foot: Vector3, clock: number)
	local beat = Marks.breath(clock, Comfort.still())
	local size = Marks.labelSize(os.clock() - self.since) * Vector2.new(self.wide, self.tall)
	local wanted = UDim2.fromOffset(math.round(size.X), math.round(size.Y))
	if self.billboard.Size ~= wanted then
		self.billboard.Size = wanted
		WorldLabels.setFixed(self.billboard, wanted)
	end
	local color = self.color:Lerp(self.tinted, beat)
	self.ring.CFrame = CFrame.new(foot + Vector3.yAxis * 0.08) * CFrame.Angles(0, 0, math.pi / 2)
	self.ring.Color = color
	self.ring.Transparency = 0.55 - 0.25 * beat
	self.base.WorldPosition = foot
	self.tip.WorldPosition = foot + Vector3.yAxis * BEAM_STUDS
	self.spout.WorldPosition = foot + Vector3.yAxis * SPOUT_HEIGHT
	self.beam.Color = ColorSequence.new(color, self.color)
	self.light.Color = color
	self.light.Brightness = 2 + 2 * beat
	self.sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
end

local function tint(self: Mark, color: Color3)
	self.tinted = color
end

local function say(self: Mark, text: string)
	if self.label.Text ~= text then
		self.label.Text = text
		self.tall = Marks.tallFor(text)
		if self.icon then
			-- As big as on a word of one line, however many lines this one has.
			self.icon.Size = UDim2.fromScale(ICON_SHARE / self.tall, ICON_SHARE / self.tall)
		end
	end
end

-- `icon` goes at the start of its word, and `wide` makes room for more words.
local function newMark(name: string, color: Color3, text: string, icon: string?, wide: number?): Mark
	local folder = Instance.new("Folder")
	folder.Name = name

	local ring = Instance.new("Part")
	ring.Name = "Ring"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.1, RING_STUDS, RING_STUDS)
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Parent = folder

	local host = workspace.Terrain
	local base = Instance.new("Attachment")
	base.Name = `{name}Base`
	base.Parent = host
	local tip = Instance.new("Attachment")
	tip.Name = `{name}Tip`
	tip.Parent = host
	local beam = Instance.new("Beam")
	beam.Attachment0 = base
	beam.Attachment1 = tip
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = 3.2
	beam.Width1 = 0.8
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Segments = 1
	beam.Enabled = false
	beam.Parent = base

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 18
	light.Shadows = false
	light.Parent = base

	local sparks = Instance.new("ParticleEmitter")
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.5, 0.9)
	sparks.Speed = NumberRange.new(6, 12)
	sparks.SpreadAngle = Vector2.new(55, 55)
	sparks.Acceleration = Vector3.new(0, -14, 0)
	sparks.Drag = 1
	sparks.Rate = 16
	sparks.Enabled = false
	local spout = Instance.new("Attachment")
	spout.Name = `{name}Spout`
	spout.Parent = host
	sparks.Parent = spout

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(LABEL_SMALL.X, LABEL_SMALL.Y)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, LABEL_HEIGHT, 0)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = LABEL_STUDS
	-- On the beam's foot, which isn't turned: the ring is turned on its side, which would turn this offset with it and
	-- leave the word lying beside the node.
	billboard.Adornee = base
	billboard.Parent = folder
	-- On a dark pill with a ring in its colour, so that it reads on any layer's floor.
	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.Size = UDim2.fromScale(1, 1)
	pill.BackgroundColor3 = Theme.colors.ink
	pill.BackgroundTransparency = 0.15
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = pill
	local edge = Instance.new("UIStroke")
	edge.Color = color
	edge.Thickness = 2
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = pill
	pill.Parent = billboard
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.86, 0.74)
	label.FontFace = Theme.fonts.display
	label.TextScaled = true
	label.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.55)
	label.Text = text
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 2
	stroke.Parent = label
	label.Parent = pill
	if icon then
		local picture = Icons.get(icon)
		-- A square for it, with what the picture draws centred there.
		local square = Instance.new("Frame")
		square.Name = "Icon"
		square.BackgroundTransparency = 1
		square.AnchorPoint = Vector2.new(0, 0.5)
		square.Position = UDim2.fromScale(0.03, 0.5)
		square.Size = UDim2.fromScale(ICON_SHARE, ICON_SHARE)
		square.SizeConstraint = Enum.SizeConstraint.RelativeYY
		local art = Instance.new("ImageLabel")
		art.Name = "Picture"
		art.BackgroundTransparency = 1
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.Position = Icons.centred(icon, 1)
		art.Size = UDim2.fromScale(1, 1)
		art.Image = picture.Image
		art.ImageRectOffset = picture.ImageRectOffset
		art.ImageRectSize = picture.ImageRectSize
		art.ScaleType = Enum.ScaleType.Fit
		art.Parent = square
		square.Parent = pill
		label.AnchorPoint = Vector2.new(1, 0.5)
		label.Position = UDim2.fromScale(0.96, 0.5)
		label.Size = UDim2.fromScale(0.78, 0.74)
	end
	-- Not drawn under the cash or the HUD's top strip.
	WorldLabels.keepClear(billboard)

	local mark = {
		folder = folder,
		ring = ring,
		base = base,
		tip = tip,
		spout = spout,
		beam = beam,
		light = light,
		label = label,
		icon = pill:FindFirstChild("Icon") :: Frame?,
		billboard = billboard,
		since = os.clock(),
		sparks = sparks,
		color = color,
		tinted = color,
		wide = wide or 1,
		tall = Marks.tallFor(text),
		tint = tint,
		place = place,
		say = say,
	}
	return (mark :: any) :: Mark
end

local function show(mark: Mark, shown: boolean)
	mark.folder.Parent = if shown then parentOf() else nil
	mark.sparks.Enabled = shown
	mark.beam.Enabled = shown
	mark.light.Enabled = shown
end

-- A pool of marks of one colour, with the same word on each, which makes no more than `most`.
function Marks.pool(name: string, color: Color3, text: string, most: number, icon: string?, wide: number?): Pool
	local spare: { Mark } = {}
	local pool = { made = 0 }
	function pool.take(self: Pool): Mark
		local mark = table.remove(spare)
		if mark == nil then
			assert(self.made < most, `Too many {name} marks`)
			self.made += 1
			mark = newMark(name, color, text, icon, wide)
		end
		local taken = mark :: Mark
		taken.since = os.clock()
		show(taken, true)
		return taken
	end
	function pool.give(_self: Pool, mark: Mark)
		show(mark, false)
		table.insert(spare, mark)
	end
	return pool :: any
end

return Marks
