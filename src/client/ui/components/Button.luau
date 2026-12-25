--!strict
--# selene: allow(mixed_table)
-- A button with a label, and optionally an icon.
--   Button { label = Strings.recore.confirm, kind = "primary", icon = "coin", onActivated = fn, Size = ... }

local Icon = require("./Icon")
local Label = require("./Label")
local New = require("../New")
local Pressable = require("./Pressable")
local Props = require("../Props")
local Theme = require("../Theme")

export type Kind = "primary" | "secondary" | "danger"

export type Props = {
	label: string | () -> string,
	onActivated: () -> (),
	kind: Kind?,
	icon: string?,
	textSize: number?,
	disabled: (() -> boolean)?,
	-- Called when it's pressed while disabled, to say why it is.
	onRefused: (() -> ())?,
	breathe: (() -> boolean)?,
	tooltip: (string | () -> string?)?,
	modifier: any,
	[any]: any,
}

local FILLS: { [string]: Theme.Fill } = {
	primary = Theme.fills.green,
	secondary = Theme.fills.blue,
	danger = Theme.fills.red,
}

return function(props: Props): any
	local textSize = props.textSize or Theme.text.title
	return Pressable(Props.forward(props, {
		onActivated = props.onActivated,
		fill = FILLS[props.kind or "primary"],
		disabled = props.disabled,
		onRefused = props.onRefused,
		breathe = props.breathe,
		tooltip = props.tooltip,
		modifier = props.modifier,

		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, Theme.space.sm),
		}),
		if props.icon then Icon({ name = props.icon, size = textSize * 1.5 }) else nil,
		Label({
			Text = props.label,
			size = textSize,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 1,
		}),
		Props.children(props),
	}))
end
