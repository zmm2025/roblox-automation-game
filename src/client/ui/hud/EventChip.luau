--!strict
--# selene: allow(mixed_table)
-- Top centre: the server event that's running, or how long until the next one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("../components/Chip")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")

export type Props = {
	height: number,
	[any]: any,
}

local ICONS: { [string]: string } = {
	meteorShower = "meteor",
	goldRush = "coin",
	overdrive = "bolt",
	giantGeode = "geode",
}

local function kind(): string?
	local event = Store.event()
	return if event then event.kind else nil
end

return function(props: Props): any
	local height = props.height
	return Chip(Props.forward(props, {
		Name = "Event",
		height = height,
		fill = function()
			return if kind() then Theme.fills.pink else Theme.fills.panel
		end,
		Visible = function()
			return Store.event() ~= nil
		end,

		New("UIScale")({ Motion.popWhen(kind, 1.25) }),
		Icon({
			name = function()
				local current = kind()
				return if current then ICONS[current] or "star" else "clock"
			end,
			size = height * 0.82,
			LayoutOrder = 1,
		}),
		Label({
			size = height * 0.5,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			Text = function()
				local current = kind()
				return if current then (Strings.events :: any)[current].name else ""
			end,
			Visible = function()
				return kind() ~= nil
			end,
		}),
		Label({
			size = height * 0.5,
			color = Theme.colors.gold,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 3,
			Text = function()
				local event = Store.event()
				if event == nil then
					return ""
				end
				local template = if event.kind then Strings.events.active else Strings.events.nextIn
				return Text.fill(template, { time = NumberFormat.time(event.secondsLeft) })
			end,
		}),
	}))
end
