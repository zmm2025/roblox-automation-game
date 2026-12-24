--!strict
--# selene: allow(mixed_table)
-- Text. Display text gets a dark outline, so it reads over anything.
--   Label { Text = "Shop", size = 24, font = "display", gradient = Theme.fills.gold, Size = ... }

local Measure = require("../Measure")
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
	-- Sizes the text to fit its box, whatever its size.
	fit: boolean?,
	-- Draws the text smaller where it would be wider than this, in design pixels, at a size worked out from the words
	-- rather than by TextScaled: so that it grows and shrinks smoothly with a UIScale, such as a button that breathes.
	shrink: (number | () -> number)?,
	[any]: any,
}

-- Any thinner, and small white text can't be told from a bright button behind it.
local LEAST_OUTLINE = 2

return function(props: Props): any
	local font = props.font or "display"
	local stroke = props.stroke or (if font == "display" then math.clamp(props.size / 11, LEAST_OUTLINE, 4.5) else 0)
	local textSize: any = props.size
	local room = props.shrink
	if room then
		textSize = function()
			local text = props.Text
			local said: string = if type(text) == "function" then text() else text or ""
			local wide = Measure.text(said, props.size)
			local most = if type(room) == "function" then room() else room
			return if wide <= most then props.size else math.max(math.floor(props.size * most / wide), 6)
		end
	end
	return New("TextLabel")(Props.forward(props, {
		Name = "Label",
		BackgroundTransparency = 1,
		FontFace = Theme.fonts[font],
		TextSize = textSize,
		TextColor3 = props.color or Theme.colors.white,
		TextScaled = props.fit == true,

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
