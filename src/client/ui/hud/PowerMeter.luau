--!strict
--# selene: allow(mixed_table)
-- In the row of chips along the top: how much the Generators add to the factory's speed, against the most they can.
-- Shown once Generators are unlocked. It pops when the power reaches the most. Where there isn't room it is a shorter
-- bar with only what the power adds now (see TopRow). FuelHint goes beside it while they have nothing to burn.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Motion = require("../Motion")
local New = require("../New")
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TopRow = require("../TopRow")

export type Props = {
	compact: boolean,
	-- 1 for the whole meter, 2 for the short one.
	form: (() -> number)?,
	[any]: any,
}

local PowerMeter = {}

-- `widths` are the bar's, in each form.
local REGULAR = { widths = { 196, 84 }, height = 30, icon = 40, text = 17, gap = 4 }
local COMPACT = { widths = { 124, 52 }, height = 20, icon = 26, text = 13, gap = 3 }

local function share(): number
	local power = Store.power()
	return if power and power.max > 0 then math.clamp(power.boost / power.max, 0, 1) else 0
end

local function isFull(): boolean
	return share() >= 1
end

-- How big it is in each form, for TopRow.
function PowerMeter.forms(compact: boolean): { TopRow.Form }
	local layout = if compact then COMPACT else REGULAR
	local forms: { TopRow.Form } = {}
	local widths: { number } = layout.widths
	for form, width in widths do
		forms[form] = { width = layout.icon + layout.gap + width, height = layout.icon }
	end
	return forms
end

function PowerMeter.View(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	local form = props.form or function()
		return 1
	end
	local function barWidth(): number
		return layout.widths[form()] or layout.widths[1]
	end
	return New("Frame")(Props.forward(props, {
		Name = "PowerMeter",
		BackgroundTransparency = 1,
		Visible = function()
			return Store.power() ~= nil and Store.cinematic() == nil
		end,
		Size = function()
			return UDim2.fromOffset(layout.icon + layout.gap + barWidth(), layout.icon)
		end,
		New("UIScale")({ Motion.popWhen(Store.surges, 1.3) }),

		Icon({
			name = "power",
			size = layout.icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
		}),
		ProgressBar({
			progress = share,
			fill = function()
				return if isFull() then Theme.fills.gold else Theme.fills.blue
			end,
			text = function()
				local power = Store.power()
				if power == nil then
					return ""
				end
				local short = form() > 1
				if isFull() then
					return if short then Strings.power.fullShort else Strings.power.full
				end
				local template = if short then Strings.power.short else Strings.power.meter
				return Text.fill(template, { percent = power.boost // 10, cap = power.max // 10 })
			end,
			textSize = layout.text,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = function()
				return UDim2.fromOffset(barWidth(), layout.height)
			end,
		}),
	}))
end

return PowerMeter
