--!strict
-- The hits still to go over a Geode being cracked by hand, on a dark pill. How far it has gone shows on the rock
-- itself, as its cracks spread (see factory/FloorProps), so this is the one number about it. It's drawn over
-- everything and never too small to read. It goes once the hits stop for a moment.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldLabels = require("../ui/WorldLabels")

local GeodePips = {}

local SHOW_SECONDS = 4
-- How tall the pill is, in studs, and how many times as wide.
local PILL_STUDS = 1.4
local WORDS_SHARE = 3.4
local MIN_PIXELS = 34
local LIT = Color3.fromHex(Visuals.items.geode.color)
local DARK = Color3.fromHex("#2a1440")

local anchor: Attachment? = nil
local gui: BillboardGui? = nil
local words: TextLabel? = nil
local shownAt = 0

local function build(): BillboardGui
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
	local wide = WORDS_SHARE * PILL_STUDS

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
	padding.PaddingLeft = UDim.new(0.08, 0)
	padding.PaddingRight = UDim.new(0.08, 0)
	padding.PaddingTop = UDim.new(0.14, 0)
	padding.PaddingBottom = UDim.new(0.14, 0)
	padding.Parent = pill
	local label = Instance.new("TextLabel")
	label.Name = "Left"
	label.BackgroundTransparency = 1
	label.FontFace = Theme.fonts.display
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Size = UDim2.fromScale(1, 1)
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
	local shown = gui or build();
	(anchor :: Attachment).WorldPosition = at
	if words then
		words.Text = if left == 0
			then Strings.pickaxe.geodeCracked
			elseif left == 1 then Strings.geode.oneHitLeft
			else Text.fill(Strings.geode.hitsLeft, { count = left })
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
