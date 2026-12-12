--!strict
-- A row of pips over a Geode being cracked by hand: one lights up for each hit, so the player can see how many are
-- left. It goes once the hits stop for a moment.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local GeodePips = {}

local SHOW_SECONDS = 4
local PIP_STUDS = 1.1
local LIT = Color3.fromHex(Visuals.items.geode.color)
local DARK = Color3.fromHex("#2a1440")

local anchor: Attachment? = nil
local gui: BillboardGui? = nil
local pips: { Frame } = {}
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
	made.Size = UDim2.fromScale(total * PIP_STUDS * 1.3, PIP_STUDS)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0.3 / total, 0)
	layout.Parent = made
	for i = 1, total do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.LayoutOrder = i
		pip.Size = UDim2.fromScale(1 / (total * 1.3), 1)
		pip.BackgroundColor3 = DARK
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = pip
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = 2
		stroke.Parent = pip
		pip.Parent = made
		pips[i] = pip
	end
	made.Parent = workspace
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
