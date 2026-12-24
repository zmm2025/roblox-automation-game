--!strict
-- Badges at the edge of the screen pointing the way to things while they're out of sight: the player's Hyper Vein,
-- and whatever else adds one, such as where a stuck line breaks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local EdgeAim = require("../ui/EdgeAim")
local Placed = require("../ui/hud/Placed")
local Store = require("../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Theme = require("../ui/Theme")
local Veins = require("./Veins")
local Viewport = require("../ui/Viewport")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local FrameProbe = require("../FrameProbe")

local EdgePointer = {}

-- How big it is, and how far it keeps from the HUD, in design pixels: far enough that, as it pulses, it never touches a
-- button beside it.
local BADGE = 58
local GAP = 18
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
	-- No outline ring: a plain disc in its colour.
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

-- `taken` has where the badges placed before it this frame went: it moves along its edge, off any of them.
local function place(pointer: Pointer, taken: { EdgeAim.Point })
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
	-- Along the edges of the screen, clear of the HUD, as the guide's arrow goes: see EdgeAim.
	local scale = Viewport.scale()
	local building = Store.buildActive()
	local hud = Vide.untrack(Placed.now)
	-- A phone's panel of layers counts while it is open.
	local panel = if Vide.untrack(Store.layersOpen) then hud.layers else nil
	local box = EdgeAim.clearOf(hud, { x = size.X / scale, y = size.Y / scale }, building, GAP, BADGE / 2, panel)
	local relative = camera.CFrame:PointToObjectSpace(target)
	local way = EdgeAim.way(
		{ x = relative.X, y = relative.Y, z = relative.Z },
		if point.Z > 0 then { x = point.X, y = point.Y } else nil,
		{ x = size.X / 2, y = size.Y / 2 }
	)
	local placed = EdgeAim.place({
		width = size.X,
		height = size.Y,
		way = way,
		box = {
			left = box.left * scale,
			top = box.top * scale,
			right = box.right * scale,
			bottom = box.bottom * scale,
		},
	})
	local px = BADGE * scale
	local room = px + GAP * scale
	local at = EdgeAim.apart(
		{ x = placed.x, y = placed.y },
		taken,
		placed.side == "top",
		room,
		room,
		if panel
			then {
				left = panel.left * scale,
				top = panel.top * scale,
				right = panel.right * scale,
				bottom = panel.bottom * scale,
			}
			else nil
	)
	table.insert(taken, at)
	badge.Size = UDim2.fromOffset(px, px)
	badge.Position = UDim2.fromOffset(at.x, at.y)
	pointer.turn.Rotation = math.deg(math.atan2(way.y, way.x))
	pointer.pulse.Scale = 1 + 0.08 * math.sin(os.clock() * 8)
	badge.Visible = true
end

local function frame()
	local taken: { EdgeAim.Point } = {}
	-- The guide's arrow, if it is on the edge now, goes first.
	local guide = EdgeAim.guide
	if guide and os.clock() - guide.at < 0.1 then
		table.insert(taken, { x = guide.x, y = guide.y })
	end
	for _, pointer in pointers do
		place(pointer, taken)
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
	RunService.RenderStepped:Connect(FrameProbe.wrap("play.EdgePointer", frame))
end

return EdgePointer
