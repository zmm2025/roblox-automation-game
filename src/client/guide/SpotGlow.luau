--!strict
-- The guide's soft gold glow in the world: over a building itself, and as a pool of light on the floor round whatever it is
-- on. A building keeps its own colours: only a little gold lies over it, and its edge is what shines. No ring on the floor.
-- There is one, moved around.
--   SpotGlow.make(folder)
--   SpotGlow.show({ model = model, frame = frame, width = 8, depth = 8, up = 0.3 }, 0.5, true)
--   SpotGlow.show(nil, 0, false)

local SoftGlow = require(script.Parent.Parent.factory.SoftGlow)
local Theme = require("../ui/Theme")

export type On = {
	-- The building's own model, if it is one.
	model: Model?,
	-- The middle of it on the floor, its size in studs, and how high over the floor the pool of light lies.
	frame: CFrame,
	width: number,
	depth: number,
	up: number,
}

local SpotGlow = {}

local GOLD = Theme.colors.gold
-- How see-through the gold over a building and the light along its edge are at the faint and the bright end of a beat. Much
-- more of it over the building washes out its colours: a red Forge turns salmon, and its dark parts brown.
local FAINT, BRIGHT = 0.92, 0.78
local EDGE_FAINT, EDGE_BRIGHT = 0.55, 0.05
-- How see-through the middle and the outside of the pool of light are at its brightest, and how much of it goes at the faint
-- end of a beat.
local MIDDLE, OUTSIDE = 0.8, 0.95
local DIM = 0.45
-- How far past the thing's edges it reaches, in studs.
local REACH = 3.5

local over: Highlight? = nil
local pool: SoftGlow.Glow? = nil

function SpotGlow.make(parent: Instance)
	local made = Instance.new("Highlight")
	made.Name = "GuideGlow"
	made.FillColor = GOLD
	made.OutlineColor = GOLD
	made.Enabled = false
	made.Parent = parent
	over = made
	local light = SoftGlow.new(GOLD, SoftGlow.SQUARE, MIDDLE, OUTSIDE)
	light.part.Name = "GuidePool"
	pool = light
end

-- Shows it on something, or not at all with nil. `beat` goes from 0 (faint) to 1 (bright), and `through` draws it over what
-- stands in front.
function SpotGlow.show(on: On?, beat: number, through: boolean)
	local made, light = over, pool
	if made == nil or light == nil then
		return
	end
	local model = if on then on.model else nil
	if made.Adornee ~= model then
		made.Adornee = model
	end
	made.Enabled = model ~= nil
	light.part.Parent = if on then made.Parent else nil
	if on == nil then
		return
	end
	made.FillTransparency = FAINT + (BRIGHT - FAINT) * beat
	made.OutlineTransparency = EDGE_FAINT + (EDGE_BRIGHT - EDGE_FAINT) * beat
	made.DepthMode = if through then Enum.HighlightDepthMode.AlwaysOnTop else Enum.HighlightDepthMode.Occluded
	light.part.Size = Vector3.new(on.width + 2 * REACH, SoftGlow.THICK, on.depth + 2 * REACH)
	light.part.CFrame = on.frame * CFrame.new(0, on.up, 0)
	light:fade(DIM * (1 - beat))
end

return SpotGlow
