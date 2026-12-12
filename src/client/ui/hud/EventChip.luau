--!strict
--# selene: allow(mixed_table)
-- Top centre: the server event that's running, or how long until the next one. Where there isn't room it shows only its
-- time, and then only its icon (see TopRow).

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
	-- 1 for everything, 2 for its icon and time, 3 for its icon alone.
	form: (() -> number)?,
	[any]: any,
}

local EventChip = {}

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

-- What it says, in each part, in a form.
function EventChip.texts(form: number): (string?, string?)
	local event = Store.event()
	if event == nil or form >= 3 then
		return nil, nil
	end
	local time = NumberFormat.time(event.secondsLeft)
	if form == 2 then
		return nil, time
	end
	local name = if event.kind then (Strings.events :: any)[event.kind].name else nil
	local template = if event.kind then Strings.events.active else Strings.events.nextIn
	return name, Text.fill(template, { time = time })
end

function EventChip.View(props: Props): any
	local height = props.height
	local form = props.form or function()
		return 1
	end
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
				local name = EventChip.texts(form())
				return name or ""
			end,
			Visible = function()
				local name = EventChip.texts(form())
				return name ~= nil
			end,
		}),
		Label({
			size = height * 0.5,
			color = Theme.colors.gold,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 3,
			Text = function()
				local _, time = EventChip.texts(form())
				return time or ""
			end,
			Visible = function()
				local _, time = EventChip.texts(form())
				return time ~= nil
			end,
		}),
	}))
end

return EventChip
