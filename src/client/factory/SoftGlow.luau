--!strict
-- A soft pool of light on the floor: circles, one inside the next, each faint, so that it is brightest in the middle
-- and fades out with no edge. Never a ring with a line round it. Lies on a flat part that is itself unseen:
--   local glow = SoftGlow.new(color)          -- glow.part is 1 stud across: size it, place it and parent it
--   SoftGlow.new(color, SoftGlow.SQUARE)      -- a soft square instead
--   SoftGlow.new(color, nil, 0.74, 0.95)      -- stronger: how see-through the middle and outer circles are
--   glow:fade(0.5)                            -- from 0 (as bright as it gets) to 1 (gone)

local Pieces = require(script.Parent.Pieces)

export type Glow = {
	part: Part,
	circles: { Frame },
	strong: number,
	faint: number,
	fade: (self: Glow, t: number) -> (),
	tint: (self: Glow, color: Color3) -> (),
}

local SoftGlow = {}

-- How many circles make one, and how see-through each is at its brightest: the middle one the least, the outer the most.
SoftGlow.CIRCLES = 16
SoftGlow.STRONG = 0.84
SoftGlow.FAINT = 0.975
-- How thin the part it lies on is, in studs.
SoftGlow.THICK = 0.05
-- How round the corners of each circle are, as a share of its size: a circle, and a square with soft corners.
SoftGlow.ROUND = 0.5
SoftGlow.SQUARE = 0.2

-- How see-through circle `circle` (1 is the middle, CIRCLES the outside) is, `t` of the way through fading out, with
-- the middle and outer circles as see-through as `strong` and `faint` at their brightest.
function SoftGlow.seen(circle: number, t: number, strong: number?, faint: number?): number
	local middle, outer = strong or SoftGlow.STRONG, faint or SoftGlow.FAINT
	local share = (circle - 1) / math.max(SoftGlow.CIRCLES - 1, 1)
	local base = middle + (outer - middle) * share
	return base + (1 - base) * math.clamp(t, 0, 1) ^ 2
end

local function fade(self: Glow, t: number)
	for circle, disc in self.circles do
		disc.BackgroundTransparency = SoftGlow.seen(circle, t, self.strong, self.faint)
	end
end

local function tint(self: Glow, color: Color3)
	for _, disc in self.circles do
		disc.BackgroundColor3 = color
	end
end

-- Never drawn always on top: a SurfaceGui like this one set so isn't drawn at all, as seen in Studio.
function SoftGlow.new(color: Color3, corner: number?, strong: number?, faint: number?): Glow
	local part = Pieces.block(Vector3.new(1, SoftGlow.THICK, 1), Color3.new(1, 1, 1))
	part.Name = "Glow"
	part.Transparency = 1
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Top
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(100, 100)
	surface.LightInfluence = 0
	surface.Brightness = 2
	surface.Parent = part
	local circles = {}
	for circle = 1, SoftGlow.CIRCLES do
		-- The middle one is smallest, and drawn over the ones round it.
		local across = circle / SoftGlow.CIRCLES
		local disc = Instance.new("Frame")
		disc.AnchorPoint = Vector2.new(0.5, 0.5)
		disc.Position = UDim2.fromScale(0.5, 0.5)
		disc.Size = UDim2.fromScale(across, across)
		disc.BorderSizePixel = 0
		disc.BackgroundColor3 = color
		disc.ZIndex = SoftGlow.CIRCLES - circle + 1
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(corner or SoftGlow.ROUND, 0)
		round.Parent = disc
		disc.Parent = surface
		circles[circle] = disc
	end
	local glow = {
		part = part,
		circles = circles,
		strong = strong or SoftGlow.STRONG,
		faint = faint or SoftGlow.FAINT,
		fade = fade,
		tint = tint,
	}
	fade(glow :: any, 0)
	return glow :: any
end

return SoftGlow
