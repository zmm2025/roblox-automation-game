--!strict
--# selene: allow(mixed_table)
-- A red notification dot for the top right corner of something, with "!" or how many things are waiting.

local Label = require("./Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")

export type Props = {
	shown: () -> boolean,
	-- Shows this number instead of "!" when it's more than 0.
	count: (() -> number)?,
	[any]: any,
}

-- More than this shows as "99+".
local MOST = 99

return function(props: Props): any
	return New("Frame")(Props.forward(props, {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(24, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 6,
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(Theme.radius.round),
		Shape.fill(Theme.fills.red),
		Shape.outline(3),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if props.shown() then 1 else 0
				end,
			}, Theme.motion.panelIn),
		}),
		New("UIPadding")({ PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }),
		New("UISizeConstraint")({ MinSize = Vector2.new(24, 24) }),
		Label({
			Text = function()
				local count = if props.count then props.count() else 0
				return if count > MOST then `{MOST}+` elseif count > 0 then tostring(count) else "!"
			end,
			size = 18,
			stroke = 0,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	}))
end
