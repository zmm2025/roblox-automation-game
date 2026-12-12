--!strict
-- Badges at the edge of the screen pointing the way to things while they're out of sight: the player's Hyper Vein,
-- and whatever else adds one, such as where a stuck line breaks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Store = require("../state/Store")
local Theme = require("../ui/Theme")
local Veins = require("./Veins")
local Viewport = require("../ui/Viewport")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local EdgePointer = {}

local BADGE = 58
-- Where on the screen it may go, as shares of it: clear of the buttons, cards and meters in the HUD's corners.
local SAFE_FROM = Vector2.new(0.16, 0.32)
local SAFE_TO = Vector2.new(0.84, 0.8)
-- In build mode the build bar takes more of the bottom.
local SAFE_TO_BUILDING = Vector2.new(0.84, 0.56)
-- The chevron, as shares of the badge: its tip, how long each arm is, and how far each turns from pointing straight.
local CHEVRON_TIP = Vector2.new(0.7, 0.5)
local CHEVRON_ARM = 0.42
local CHEVRON_DEGREES = 40

type Pointer = { badge: Frame, turn: Frame, pulse: UIScale, target: () -> Vector3? }

local gui: ScreenGui? = nil
local pointers: { Pointer } = {}

local function newBadge(name: string, color: Color3): Pointer
	local badge = Instance.new("Frame")
	badge.Name = name
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.BackgroundColor3 = color
	badge.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = badge
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 3
	stroke.Parent = badge
	local pulse = Instance.new("UIScale")
	pulse.Parent = badge

	-- A chevron that turns to point the way: two bars meeting at its tip, on the right.
	local turn = Instance.new("Frame")
	turn.Name = "Turn"
	turn.BackgroundTransparency = 1
	turn.AnchorPoint = Vector2.new(0.5, 0.5)
	turn.Position = UDim2.fromScale(0.5, 0.5)
	turn.Size = UDim2.fromScale(1, 1)
	turn.Parent = badge
	-- A bar turns about its own middle, so each one's middle sits half its length back from the tip along its arm.
	for _, side in { -1, 1 } do
		local angle = math.rad(180 + side * CHEVRON_DEGREES)
		local middle = CHEVRON_TIP + Vector2.new(math.cos(angle), math.sin(angle)) * (CHEVRON_ARM / 2)
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Theme.colors.white
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(middle.X, middle.Y)
		bar.Size = UDim2.fromScale(CHEVRON_ARM, 0.13)
		bar.Rotation = side * CHEVRON_DEGREES
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = bar
		bar.Parent = turn
	end
	return {
		badge = badge,
		turn = turn,
		pulse = pulse,
		target = function()
			return nil
		end,
	}
end

local function place(pointer: Pointer)
	local badge = pointer.badge
	local camera = workspace.CurrentCamera
	local target = pointer.target()
	if camera == nil or target == nil or Store.cinematic() ~= nil or Store.screen() ~= nil then
		badge.Visible = false
		return
	end
	local point, onScreen = camera:WorldToViewportPoint(target)
	local size = camera.ViewportSize
	if onScreen and point.Z > 0 then
		badge.Visible = false
		return
	end
	-- From the middle of the space it may use towards it; behind the camera, the other way.
	local from, to = size * SAFE_FROM, size * (if Store.buildActive() then SAFE_TO_BUILDING else SAFE_TO)
	local middle = (from + to) / 2
	local toward = Vector2.new(point.X, point.Y) - middle
	if point.Z < 0 then
		toward = -toward
	end
	if toward.Magnitude < 1 then
		toward = Vector2.new(0, 1)
	end
	local half = (to - from) / 2
	local stretch = math.min(half.X / math.max(math.abs(toward.X), 1e-3), half.Y / math.max(math.abs(toward.Y), 1e-3))
	local at = middle + toward * stretch
	local px = BADGE * Viewport.scale()
	badge.Size = UDim2.fromOffset(px, px)
	badge.Position = UDim2.fromOffset(at.X, at.Y)
	pointer.turn.Rotation = math.deg(math.atan2(toward.Y, toward.X))
	pointer.pulse.Scale = 1 + 0.08 * math.sin(os.clock() * 8)
	badge.Visible = true
end

local function frame()
	for _, pointer in pointers do
		place(pointer)
	end
end

-- Another badge, in a colour, pointing the way to whatever `target` gives while it's out of sight.
function EdgePointer.add(name: string, color: Color3, target: () -> Vector3?)
	local pointer = newBadge(name, color)
	pointer.target = target
	table.insert(pointers, pointer)
	if gui then
		pointer.badge.Parent = gui
	end
end

function EdgePointer.start()
	local made = Instance.new("ScreenGui")
	made.Name = "EdgePointers"
	made.IgnoreGuiInset = true
	made.ResetOnSpawn = false
	made.DisplayOrder = Theme.zIndex.hud
	gui = made
	EdgePointer.add("Badge", Colors.of(Visuals.hyperVein), Veins.own)
	for _, pointer in pointers do
		pointer.badge.Parent = made
	end
	made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	RunService.RenderStepped:Connect(frame)
end

return EdgePointer
