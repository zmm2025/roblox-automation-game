--!strict
--# selene: allow(mixed_table)
-- Store.stuck: a chip in the notices' lane saying that a line on the floor in sight is stuck. Pressing it points at
-- where the line breaks. A rare find's Look chip has the lane first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Lane = require("./Lane")
local Motion = require("../Motion")
local New = require("../New")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local StuckLine = require(script.Parent.Parent.Parent.play.StuckLine)
local Theme = require("../Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local RED = Color3.fromHex(Visuals.lineBreak)

return function(): any
	local function present(): boolean
		return Store.stuck() ~= nil
			and Store.look() == nil
			and Store.cinematic() == nil
			and Store.screen() == nil
			and not Lane.current().hidden
	end
	return New("TextButton")({
		Name = "Stuck",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = function()
			return UDim2.new(0.5, Lane.layout().centreShift, 0, Lane.current().chipTop)
		end,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 60),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		Activated = StuckLine.show,
		Shape.corner(Theme.radius.round),
		Shape.fill(Theme.fills.panel),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = 4,
			Color = RED,
		}),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if not present() then 0 else Lane.layout().chipScale * Lane.current().scale
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		New("UIPadding")({ PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 18) }),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Icon({ name = "belt", size = 40, LayoutOrder = 1 }),
		Label({
			Text = function()
				local words = Strings.hud.stuckLine
				return if Store.inputMode() == "touch" then words.touch else words.other
			end,
			size = 26,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	})
end
