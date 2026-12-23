--!strict
--# selene: allow(mixed_table)
-- A small tag beside the mouse pointer while a build tool is on, in the tool's colour with its icon: red with a bin for
-- Remove, pink for Upgrade, blue for Move. So what a click will do is plain wherever the player is looking, not only on
-- the bar. Goes in a ScalingRoot.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BuildBar = require("./BuildBar")
local Icon = require("../components/Icon")
local New = require("../New")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local FrameProbe = require("../../FrameProbe")

local SIZE = 34
-- Down and to the right of the pointer's tip.
local OFFSET = Vector2.new(20, 22)

return function(): any
	local function shown(): boolean
		return Store.buildActive()
			and Store.inputMode() == "mouse"
			and Store.screen() == nil
			and Store.cinematic() == nil
			and BuildBar.mode() ~= nil
	end
	local tag: Frame = New("Frame")({
		Name = "BuildCursor",
		Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundColor3 = Theme.colors.white,
		Visible = shown,
		ZIndex = 20,
		Shape.corner(Theme.radius.round),
		Shape.fill(function()
			local mode = BuildBar.mode()
			return if mode then mode.fill else Theme.fills.panel
		end),
		Shape.outline(Theme.stroke.thin),
		Icon({
			name = function()
				local mode = BuildBar.mode()
				return if mode then mode.icon else "hammer"
			end,
			size = SIZE * 0.72,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		}),
	})
	Vide.cleanup(RunService.PreRender:Connect(FrameProbe.wrap("ui.hud.BuildCursor", function()
		if not tag.Visible then
			return
		end
		local parent = tag.Parent
		if parent == nil or not parent:IsA("GuiObject") then
			return
		end
		-- The mouse's place counts Roblox's top bar, and AbsolutePosition doesn't.
		local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local at = (mouse - parent.AbsolutePosition) / Viewport.scale() + OFFSET
		tag.Position = UDim2.fromOffset(at.X, at.Y)
	end)))
	return tag
end
