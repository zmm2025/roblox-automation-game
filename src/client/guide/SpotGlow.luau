--!strict
-- What the guide means, lit up where it stands: a warm white light over a building, with a gold edge, that breathes. White
-- only lightens a building, so that a Forge stays red and a Drill orange, where gold would change their colours. A place
-- on the floor has the gold bars round it alone (see Pointer), which are lit up the same way when a machine hides them.
-- There is one, moved around.
--   SpotGlow.make(folder)
--   SpotGlow.building(model, 0.5, true)   -- `beat` from 0 (dim) to 1 (bright), and whether to draw it over what is in front
--   SpotGlow.bars(barsModel, 0.5)
--   SpotGlow.hide()

local Theme = require("../ui/Theme")

local SpotGlow = {}

local GOLD = Theme.colors.gold
local WARM_WHITE = Color3.fromHex("#fff6dc")
-- How see-through the light over a building and its edge are at the dim and the bright end of a breath.
local DIM, BRIGHT = 0.92, 0.62
local EDGE_DIM, EDGE_BRIGHT = 0.5, 0
-- And over the bars on the floor, which are gold themselves.
local BARS_DIM, BARS_BRIGHT = 0.4, 0

local over: Highlight? = nil

function SpotGlow.make(parent: Instance)
	local made = Instance.new("Highlight")
	made.Name = "GuideGlow"
	made.OutlineColor = GOLD
	made.Enabled = false
	made.Parent = parent
	over = made
end

local function show(model: Model, color: Color3, fill: number, edge: number, depth: Enum.HighlightDepthMode)
	local made = over
	if made == nil then
		return
	end
	if made.Adornee ~= model then
		made.Adornee = model
	end
	made.FillColor = color
	made.FillTransparency = fill
	made.OutlineTransparency = edge
	made.DepthMode = depth
	made.Enabled = true
end

function SpotGlow.building(model: Model, beat: number, through: boolean)
	show(
		model,
		WARM_WHITE,
		DIM + (BRIGHT - DIM) * beat,
		EDGE_DIM + (EDGE_BRIGHT - EDGE_DIM) * beat,
		if through then Enum.HighlightDepthMode.AlwaysOnTop else Enum.HighlightDepthMode.Occluded
	)
end

function SpotGlow.bars(model: Model, beat: number)
	show(model, GOLD, BARS_DIM + (BARS_BRIGHT - BARS_DIM) * beat, 1, Enum.HighlightDepthMode.AlwaysOnTop)
end

function SpotGlow.hide()
	local made = over
	if made and made.Enabled then
		made.Enabled = false
		made.Adornee = nil
	end
end

return SpotGlow
