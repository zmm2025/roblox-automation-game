--!strict
--# selene: allow(mixed_table)
-- A pill as wide as its contents, which sit in a row. Give children a LayoutOrder.
--   Chip { height = 36, fill = Theme.fills.panel, children... }

local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")

export type Props = {
	height: number,
	fill: (Theme.Fill | () -> Theme.Fill)?,
	stroke: number?,
	[any]: any,
}

return function(props: Props): any
	local height = props.height
	return New("Frame")(Props.forward(props, {
		Name = "Chip",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(Theme.radius.round),
		Shape.fill(props.fill or Theme.fills.panel),
		Shape.outline(props.stroke or Theme.stroke.medium),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, height * 0.22),
			PaddingRight = UDim.new(0, height * 0.42),
		}),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, height * 0.18),
		}),
		Props.children(props),
	}))
end
