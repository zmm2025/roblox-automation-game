--!strict
--# selene: allow(mixed_table)
-- A red notification dot for the top right corner of something.

local Label = require("./Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")

export type Props = {
	shown: () -> boolean,
	[any]: any,
}

return function(props: Props): any
	return New("Frame")(Props.forward(props, {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(24, 24),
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
		Label({ Text = "!", size = 18, stroke = 0, Size = UDim2.fromScale(1, 1) }),
	}))
end
