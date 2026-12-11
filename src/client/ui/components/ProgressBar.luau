--!strict
--# selene: allow(mixed_table)
-- A bar that fills from left to right.
--   ProgressBar { progress = function() return 0.5 end, text = fn, fill = Theme.fills.gold, Size = ... }

local Label = require("./Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")

export type Props = {
	-- 0 to 1.
	progress: () -> number,
	fill: (Theme.Fill | () -> Theme.Fill)?,
	text: (string | () -> string)?,
	textSize: number?,
	[any]: any,
}

local INSET = 3

return function(props: Props): any
	return New("Frame")(Props.forward(props, {
		Name = "ProgressBar",
		BackgroundColor3 = Theme.colors.track,
		Shape.corner(Theme.radius.round),
		Shape.outline(Theme.stroke.medium),

		New("Frame")({
			Name = "Inset",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(INSET, INSET),
			Size = UDim2.new(1, -2 * INSET, 1, -2 * INSET),
			New("Frame")({
				Name = "Fill",
				BackgroundColor3 = Theme.colors.white,
				Visible = function()
					return props.progress() > 0
				end,
				Motion.animate({
					Size = function()
						return UDim2.fromScale(math.clamp(props.progress(), 0, 1), 1)
					end,
				}, Theme.motion.bar),
				-- Keeps a nearly empty bar round.
				New("UISizeConstraint")({ MinSize = Vector2.new(10, 0) }),
				Shape.corner(Theme.radius.round),
				Shape.fill(props.fill or Theme.fills.progress),
				New("Frame")({
					Name = "Shine",
					BackgroundColor3 = Theme.colors.white,
					BackgroundTransparency = 0.55,
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 2),
					Size = UDim2.new(1, -8, 0.28, 0),
					Shape.corner(Theme.radius.round),
				}),
			}),
		}),

		if props.text
			then Label({
				Text = props.text,
				size = props.textSize or Theme.text.small,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 3,
			})
			else nil,
	}))
end
