--!strict
--# selene: allow(mixed_table)
-- How much the Generators add to the factory's speed, against the most they can. Shown once Generators are unlocked.
-- It pops when the power reaches the most.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")

export type Props = {
	compact: boolean,
	[any]: any,
}

local REGULAR = { width = 250, height = 34, icon = 40, text = 18 }
local COMPACT = { width = 150, height = 22, icon = 26, text = 12 }

local function share(): number
	local power = Store.power()
	return if power and power.max > 0 then math.clamp(power.boost / power.max, 0, 1) else 0
end

local function isFull(): boolean
	return share() >= 1
end

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	return New("Frame")(Props.forward(props, {
		Name = "PowerMeter",
		BackgroundTransparency = 1,
		Visible = function()
			return Store.power() ~= nil and Store.cinematic() == nil
		end,
		Size = UDim2.fromOffset(layout.width + layout.icon + 6, layout.icon),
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
				if isFull() then
					return Strings.power.full
				end
				return Text.fill(Strings.power.meter, { percent = power.boost // 10, cap = power.max // 10 })
			end,
			textSize = layout.text,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(layout.width, layout.height),
		}),
		Label({
			Name = "Hint",
			Visible = function()
				local power = Store.power()
				return power ~= nil and power.boost == 0
			end,
			Text = Strings.power.noFuel,
			size = layout.text * 0.8,
			font = "body",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 1, 2),
			Size = UDim2.fromOffset(layout.width, layout.text),
		}),
	}))
end
