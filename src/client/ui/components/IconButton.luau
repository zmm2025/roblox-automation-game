--!strict
--# selene: allow(mixed_table)
-- A square button with an icon, and optionally a caption along the bottom and a notification dot.
--   IconButton { icon = "shop", size = 72, label = Strings.hud.shop, fill = Theme.fills.pink, onActivated = fn }

local Badge = require("./Badge")
local Icon = require("./Icon")
local Label = require("./Label")
local Pressable = require("./Pressable")
local Props = require("../Props")
local Theme = require("../Theme")

export type Props = {
	icon: string | () -> string,
	size: number,
	onActivated: () -> (),
	fill: (Theme.Fill | () -> Theme.Fill)?,
	label: (string | () -> string)?,
	labelSize: number?,
	-- Whether to show the notification dot, and the number on it.
	dot: (() -> boolean)?,
	count: (() -> number)?,
	-- Where its middle goes, instead of on the top right corner.
	dotAt: UDim2?,
	tooltip: (string | () -> string?)?,
	disabled: (() -> boolean)?,
	breathe: (() -> boolean)?,
	-- See Pressable.
	still: boolean?,
	radius: number?,
	strokeColor: (Color3 | () -> Color3)?,
	modifier: any,
	[any]: any,
}

return function(props: Props): any
	local size = props.size
	-- Whether the caption has words now: a caption that is empty, such as a tool's on a phone, leaves the icon centred.
	local function captioned(): boolean
		local label = props.label
		local said = if type(label) == "function" then label() else label
		return said ~= nil and said ~= ""
	end
	local lip = math.floor(size * 0.09 + 0.5)
	local labelSize = props.labelSize or size * 0.25
	return Pressable(Props.forward(props, {
		Name = "IconButton",
		Size = UDim2.fromOffset(size, size),
		onActivated = props.onActivated,
		fill = props.fill,
		radius = props.radius or size * 0.27,
		strokeColor = props.strokeColor,
		lip = lip,
		disabled = props.disabled,
		breathe = props.breathe,
		still = props.still,
		tooltip = props.tooltip,
		modifier = props.modifier,

		Icon({
			name = props.icon,
			size = size * 0.64,
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- offset: centred in the room above the caption, while there is one.
			Position = function()
				return UDim2.fromScale(0.5, if captioned() then 0.43 else 0.5)
			end,
		}),
		if props.label
			then Label({
				Text = props.label,
				size = labelSize,
				stroke = math.max(2, labelSize / 6),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, lip * 0.5),
				Size = UDim2.new(1, 10, 0, labelSize + 2),
				ZIndex = 4,
			})
			else nil,
		if props.dot then Badge({ shown = props.dot, count = props.count, Position = props.dotAt }) else nil,
		Props.children(props),
	}))
end
