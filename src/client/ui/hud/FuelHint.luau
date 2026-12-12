--!strict
--# selene: allow(mixed_table)
-- Under the power meter while no Generator has anything to burn: a pill with the fuels' icons, saying what burns.
-- TopRow places it, as it does the chips around it, so that it never covers them.

local Chip = require("../components/Chip")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Props = require("../Props")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Wording = require("../Wording")

export type Props = {
	height: number,
	[any]: any,
}

local FuelHint = {}

function FuelHint.isShown(): boolean
	local power = Store.power()
	return power ~= nil and power.boost == 0
end

-- What it says, for TopRow to measure: what burns, from the layers reached.
function FuelHint.texts(): { string }
	return { (Wording.fuels(Store.deepestFloor())) }
end

-- How much wider than a chip with one icon it is, for TopRow to measure, at a height.
function FuelHint.extraWidth(height: number): number
	local _, icons = Wording.fuels(Store.deepestFloor())
	return math.max(#icons - 1, 0) * height * 0.9
end

function FuelHint.View(props: Props): any
	local height = props.height
	local function icons(): { string }
		local _, list = Wording.fuels(Store.deepestFloor())
		return list
	end
	return Chip(Props.forward(props, {
		Name = "FuelHint",
		height = height,
		fill = Theme.fills.orange,
		Visible = FuelHint.isShown,
		function()
			local made = {}
			for index, icon in icons() do
				table.insert(made, Icon({ name = icon, size = height * 0.82, LayoutOrder = index }))
			end
			return made
		end,
		Label({
			Text = function()
				return (Wording.fuels(Store.deepestFloor()))
			end,
			size = height * 0.5,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 10,
		}),
	}))
end

return FuelHint
