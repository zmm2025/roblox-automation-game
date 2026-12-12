--!strict
--# selene: allow(mixed_table)
-- A small label beside whatever the mouse is over or the gamepad has selected. Pressable attaches it to buttons, and
-- one Tooltip.View shows it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Label = require("./Label")
local New = require("../New")
local Shape = require("./Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

-- The text is kept as given, so one worked out from the game stays up to date while it shows.
type Target = { text: string | () -> string?, instance: GuiObject }

local GAP = 12

local Tooltip = {}

local current = Vide.source(nil :: Target?)

-- A Vide action that gives an instance a tooltip. Does nothing without any text.
function Tooltip.attach(text: (string | () -> string?)?): any
	return Vide.action(function(object)
		if text == nil then
			return
		end
		local instance = object :: GuiObject

		local function show()
			local value = if type(text) == "function" then text() else text
			if value and Store.inputMode() ~= "touch" then
				current({ text = text, instance = instance })
			end
		end
		local function hide()
			local target = current()
			if target and target.instance == instance then
				current(nil)
			end
		end

		instance.MouseEnter:Connect(show)
		instance.MouseLeave:Connect(hide)
		instance.SelectionGained:Connect(show)
		instance.SelectionLost:Connect(hide)
		Vide.cleanup(hide)
	end)
end

-- Shows the tooltip, beside its target on the side with more room. Goes in a ScalingRoot.
function Tooltip.View(): any
	local root: GuiObject

	local function place(): (number, number, number)
		local target = current()
		if target == nil then
			return 0, 0, 0
		end
		local scale = Viewport.scale()
		local origin = (root.Parent :: any).AbsolutePosition :: Vector2
		local position = (target.instance.AbsolutePosition - origin) / scale
		local size = target.instance.AbsoluteSize / scale
		local onLeft = position.X + size.X / 2 < Viewport.size().X / 2
		local x = if onLeft then position.X + size.X + GAP else position.X - GAP
		return x, position.Y + size.Y / 2, if onLeft then 0 else 1
	end

	root = New("Frame")({
		Name = "Tooltip",
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.colors.ink,
		BackgroundTransparency = 0.08,
		Size = UDim2.fromOffset(0, 34),
		Visible = function()
			return current() ~= nil
		end,
		AnchorPoint = function()
			local _, _, anchor = place()
			return Vector2.new(anchor, 0.5)
		end,
		Position = function()
			local x, y = place()
			return UDim2.fromOffset(x, y)
		end,
		Shape.corner(Theme.radius.small),
		New("UIPadding")({ PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
		Label({
			size = Theme.text.small,
			font = "body",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Text = function()
				local target = current()
				local text = if target then target.text else ""
				return (if type(text) == "function" then text() else text) or ""
			end,
		}),
	})
	return root
end

return Tooltip
