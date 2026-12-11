--!strict
--# selene: allow(mixed_table)
-- Text. Display text gets a dark outline, so it reads over anything.
--   Label { Text = "Shop", size = 24, font = "display", gradient = Theme.fills.gold, Size = ... }

local New = require("../New")
local Props = require("../Props")
local Theme = require("../Theme")

export type Props = {
	size: number,
	font: ("display" | "body" | "bodyHeavy")?,
	color: (Color3 | () -> Color3)?,
	-- Outline width. 0 for none.
	stroke: number?,
	gradient: { top: Color3, bottom: Color3 }?,
	-- Shrinks the text to fit its box instead of spilling out.
	fit: boolean?,
	[any]: any,
}

return function(props: Props): any
	local font = props.font or "display"
	local stroke = props.stroke or (if font == "display" then math.clamp(props.size / 11, 1.5, 4.5) else 0)
	return New("TextLabel")(Props.forward(props, {
		Name = "Label",
		BackgroundTransparency = 1,
		FontFace = Theme.fonts[font],
		TextSize = props.size,
		TextColor3 = props.color or Theme.colors.white,
		TextScaled = props.fit == true,

		if props.fit then New("UITextSizeConstraint")({ MaxTextSize = props.size }) else nil,
		if stroke > 0
			then New("UIStroke")({
				Color = Theme.colors.ink,
				Thickness = stroke,
				LineJoinMode = Enum.LineJoinMode.Round,
			})
			else nil,
		if props.gradient
			then New("UIGradient")({
				Rotation = 90,
				Color = ColorSequence.new(props.gradient.top, props.gradient.bottom),
			})
			else nil,

		Props.children(props),
	}))
end
