--!strict
-- A row of pips over a Geode being cracked by hand, on a dark pill with the hits still to go beside it: one lights up
-- for each hit. It's drawn over everything and never too small to read. It goes once the hits stop for a moment.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldLabels = require("../ui/WorldLabels")

local GeodePips = {}

local SHOW_SECONDS = 4
-- How tall the pill is, in studs, and how wide for each pip and for the words.
local PILL_STUDS = 1.4
local PIP_SHARE = 1.25
local WORDS_SHARE = 3.6
local MIN_PIXELS = 34
local LIT = Color3.fromHex(Visuals.items.geode.color)
local DARK = Color3.fromHex("#2a1440")

local anchor: Attachment? = nil
local gui: BillboardGui? = nil
local pips: { Frame } = {}
local words: TextLabel? = nil
local shownAt = 0

local function build(total: number): BillboardGui
	local point = Instance.new("Attachment")
	point.Name = "GeodePips"
	point.Parent = workspace.Terrain
	anchor = point
	local made = Instance.new("BillboardGui")
	made.Name = "GeodePips"
	made.LightInfluence = 0
	made.AlwaysOnTop = true
	made.ResetOnSpawn = false
	made.Adornee = point
	local wide = (total * PIP_SHARE + WORDS_SHARE) * PILL_STUDS

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.Size = UDim2.fromScale(1, 1)
	pill.BackgroundColor3 = DARK
	pill.BackgroundTransparency = 0.05
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = pill
	local ring = Instance.new("UIStroke")
	ring.Color = LIT
	ring.Thickness = 3
	ring.Parent = pill
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.04, 0)
	padding.PaddingRight = UDim.new(0.04, 0)
	padding.PaddingTop = UDim.new(0.18, 0)
	padding.PaddingBottom = UDim.new(0.18, 0)
	padding.Parent = pill
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.25 / (total * PIP_SHARE + WORDS_SHARE), 0)
	layout.Parent = pill
	for i = 1, total do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.LayoutOrder = i
		pip.SizeConstraint = Enum.SizeConstraint.RelativeYY
		pip.Size = UDim2.fromScale(1, 1)
		pip.BackgroundColor3 = DARK
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = pip
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = 2
		stroke.Parent = pip
		pip.Parent = pill
		pips[i] = pip
	end
	local label = Instance.new("TextLabel")
	label.Name = "Left"
	label.LayoutOrder = total + 1
	label.BackgroundTransparency = 1
	label.FontFace = Theme.fonts.display
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Size = UDim2.fromScale(WORDS_SHARE / (total * PIP_SHARE + WORDS_SHARE), 1.2)
	label.Parent = pill
	words = label
	pill.Parent = made
	made.Parent = workspace
	WorldLabels.add(made, wide, PILL_STUDS, WorldLabels.BADGE, MIN_PIXELS)
	gui = made
	return made
end

-- Shows `left` hits still to go over a geode at `at`. 0 means it just cracked.
function GeodePips.show(at: Vector3, left: number)
	local total = Content.handTools.geode.hitsToCrack
	local shown = gui or build(total);
	(anchor :: Attachment).WorldPosition = at
	for i, pip in pips do
		pip.BackgroundColor3 = if i <= total - left then LIT else DARK
	end
	if words then
		words.Text = if left == 0
			then Strings.pickaxe.geodeCracked
			else Text.fill(Strings.pickaxe.geodeLeft, { count = left })
	end
	shown.Enabled = true
	shownAt = os.clock()
	local mine = shownAt
	task.delay(if left == 0 then 1 else SHOW_SECONDS, function()
		if shownAt == mine then
			shown.Enabled = false
		end
	end)
end

return GeodePips
