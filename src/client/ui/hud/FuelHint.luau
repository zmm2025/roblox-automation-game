--!strict
--# selene: allow(mixed_table)
-- Under the power meter while no Generator has anything to burn: a pill with the first fuel's icon, saying they need
-- fuel. TopRow places it, as it does the chips around it, so that it never covers them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("../components/Chip")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

export type Props = {
	height: number,
	[any]: any,
}

local FuelHint = {}

function FuelHint.isShown(): boolean
	local power = Store.power()
	return power ~= nil and power.boost == 0
end

-- What it says, for TopRow to measure.
function FuelHint.texts(): { string }
	return { Strings.power.noFuel }
end

function FuelHint.View(props: Props): any
	local height = props.height
	return Chip(Props.forward(props, {
		Name = "FuelHint",
		height = height,
		fill = Theme.fills.orange,
		Visible = FuelHint.isShown,
		Icon({ name = Visuals.needsFuel.icon, size = height * 0.82, LayoutOrder = 1 }),
		Label({
			Text = Strings.power.noFuel,
			size = height * 0.5,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	}))
end

return FuelHint
