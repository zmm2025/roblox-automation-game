--!strict
--# selene: allow(mixed_table)
-- A raised, outlined panel.
--   Panel { fill = Theme.fills.panel, radius = 20, padding = 12, Size = ..., children... }

local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")

export type Props = {
	fill: (Theme.Fill | () -> Theme.Fill)?,
	radius: number?,
	stroke: number?,
	padding: number?,
	-- For the panel itself rather than its contents, such as a UIScale.
	modifier: any,
	[any]: any,
}

return function(props: Props): any
	local radius = props.radius or Theme.radius.large
	local padding = UDim.new(0, props.padding or Theme.space.md)
	return New("Frame")(Props.forward(props, {
		Name = "Panel",
		BackgroundColor3 = Theme.colors.white,

		Shape.corner(radius),
		Shape.fill(props.fill or Theme.fills.panel),
		Shape.outline(props.stroke or Theme.stroke.thick),
		-- Under the contents, so that nothing in the panel that reaches its edge is crossed by the bevel's line.
		Shape.bevel(radius, 0.35, 1),
		props.modifier,

		New("Frame")({
			Name = "Content",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			New("UIPadding")({
				PaddingTop = padding,
				PaddingBottom = padding,
				PaddingLeft = padding,
				PaddingRight = padding,
			}),
			Props.children(props),
		}),
	}))
end
