--!strict
--# selene: allow(mixed_table)
-- Beside the power meter while no Generator has anything to burn: a pill with the fuels' icons, saying what burns. Where
-- there isn't room it says only that there's no fuel, and then shows only the icons. TopRow places it, as it does the
-- chips around it, so that it never covers them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("../components/Chip")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Measure = require("../Measure")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")
local TopRow = require("../TopRow")
local Wording = require("../Wording")

export type Props = {
	height: number,
	-- 1 for what burns, 2 for "No fuel", 3 for the icons alone.
	form: (() -> number)?,
	[any]: any,
}

local FuelHint = {}

function FuelHint.isShown(): boolean
	local power = Store.power()
	return power ~= nil and power.boost == 0
end

-- What it says in a form, and the icons beside it.
function FuelHint.texts(form: number): (string, { string })
	local words, icons = Wording.fuels(Store.deepestFloor())
	if form == 2 then
		return Strings.power.fuelShort, icons
	end
	return if form >= 3 then "" else words, icons
end

-- How big it is in each form, for TopRow.
function FuelHint.forms(height: number): { TopRow.Form }
	local forms: { TopRow.Form } = {}
	for form = 1, 3 do
		local words, icons = FuelHint.texts(form)
		local widths = {}
		for _ in icons do
			table.insert(widths, height * 0.82)
		end
		if words ~= "" then
			table.insert(widths, math.ceil(Measure.text(words, height * 0.5)) + 1)
		end
		forms[form] = { width = Measure.chip(height, widths), height = height }
	end
	return forms
end

function FuelHint.View(props: Props): any
	local height = props.height
	local form = props.form or function()
		return 1
	end
	local function words(): string
		return (FuelHint.texts(form()))
	end
	return Chip(Props.forward(props, {
		Name = "FuelHint",
		height = height,
		fill = Theme.fills.orange,
		Visible = FuelHint.isShown,
		Active = true,
		Tooltip.attach(function()
			return (Wording.fuels(Store.deepestFloor()))
		end),
		function()
			local _, icons = Wording.fuels(Store.deepestFloor())
			local made = {}
			for index, icon in icons do
				table.insert(made, Icon({ name = icon, size = height * 0.82, LayoutOrder = index }))
			end
			return made
		end,
		Label({
			Text = words,
			size = height * 0.5,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 10,
			Visible = function()
				return words() ~= ""
			end,
		}),
	}))
end

return FuelHint
