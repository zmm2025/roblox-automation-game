--!strict
--# selene: allow(mixed_table)
-- A line with numbers in it that keep changing, such as a timer: every digit sits in a cell of the same width, so the
-- line stays where it is as it counts. Measure.fixed says how wide it comes out.
--   FixedDigits { text = function() return "1:05 left" end, size = 20, color = Theme.colors.gold }

local Label = require("./Label")
local Measure = require("../Measure")
local New = require("../New")
local Props = require("../Props")

export type Props = {
	text: () -> string,
	size: number,
	color: (Color3 | () -> Color3)?,
	-- The most parts the line ever has: digits, spaces and runs of other letters. 12 if not given.
	most: number?,
	[any]: any,
}

return function(props: Props): any
	local size = props.size
	local function parts(): { Measure.Part }
		return Measure.parts(props.text(), size)
	end
	local cells = {}
	for index = 1, props.most or 12 do
		table.insert(
			cells,
			Label({
				size = size,
				color = props.color,
				LayoutOrder = index,
				Text = function()
					local part = parts()[index]
					return if part then part.text else ""
				end,
				Size = function()
					local part = parts()[index]
					return UDim2.new(0, if part then part.width else 0, 1, 0)
				end,
				Visible = function()
					return parts()[index] ~= nil
				end,
			})
		)
	end
	return New("Frame")(Props.forward(props, {
		Name = "Digits",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		cells,
	}))
end
