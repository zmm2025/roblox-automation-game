--!strict
--# selene: allow(mixed_table)
-- First in the row of chips along the top: the server event that's running, or how long until the next one. Where there
-- isn't room it shows only its time, and then only its icon (see TopRow). While an event on the Top Level is on and the
-- player isn't up there, it has a Go button that rides there. While the player is away from their own mine, up there or
-- anywhere else, the same button says Home and rides them back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Calm = require(ReplicatedStorage.Shared.rules.Calm)
local Chip = require("../components/Chip")
local FixedDigits = require("../components/FixedDigits")
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Props = require("../Props")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TopRow = require("../TopRow")
local Tooltip = require("../components/Tooltip")
local TouchArea = require("../components/TouchArea")
local Travel = require(script.Parent.Parent.Parent.play.Travel)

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

-- The events that happen on the Top Level.
local ON_RIM: { [string]: boolean } = { giantGeode = true }
-- The size of the button's word and of the tally's, as a share of the chip's height, and the smallest they are.
local GO_TEXT = 0.45
local LEAST_TEXT = 13

local function kind(): string?
	local event = Store.event()
	return if event then event.kind else nil
end

-- Whether the chip is up. A new player isn't told of events until their first line runs (see rules/Calm), so they
-- aren't counted down to one either.
function EventChip.isShown(): boolean
	local event = Store.event()
	if event == nil then
		return false
	end
	local progress =
		{ deepest = Store.deepestFloor(), recores = Store.recore().count, layers = { { quest = Store.quest() } } }
	return event.kind ~= nil or not Calm.isNew(progress)
end

-- Whether its button rides up to an event: one on the Top Level is on, and the player isn't there.
local function goesToEvent(): boolean
	local current = kind()
	return current ~= nil and ON_RIM[current] == true and not Travel.onRim()
end

-- Whether the chip has its button: Go, for an event on the Top Level, or Home, for a player away from their own mine.
-- Read in a Vide scope, it isn't worked out again as the player moves, so the chip looks again every second with the
-- event's time.
function EventChip.hasGo(): boolean
	return goesToEvent() or Travel.isAway()
end

local function goText(height: number): number
	return math.max(height * GO_TEXT, LEAST_TEXT)
end

-- Whether that is bigger than the chip's height makes it, as on a phone.
local function raised(height: number): boolean
	return height * GO_TEXT < LEAST_TEXT
end

-- How wide the button's word is: room for the longer of Go and Home, so that the chip is the same width for both.
local function goWord(height: number): number
	local size = goText(height)
	return math.ceil(math.max(Measure.text(Strings.events.go, size), Measure.text(Strings.travel.home, size)))
end

-- Whether that button is there and says Home, for the guide to point at.
function EventChip.goesHome(): boolean
	return EventChip.isShown() and Travel.isAway() and not goesToEvent()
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
	-- An event that changes how things run says how on its chip, for as long as it runs.
	local words = if event.kind then (Strings.events :: any)[event.kind] else nil
	local name = if words then words.chip or words.name else nil
	local template = if event.kind then Strings.events.active else Strings.events.nextIn
	return name, Text.fill(template, { time = time })
end

-- What the running event has earned the player so far, while it has earned anything, in forms 1 and 2: "+$12.4K".
function EventChip.tally(form: number): string?
	local tally = Store.eventTally()
	local event = Store.event()
	if tally == nil or event == nil or event.kind ~= tally.event or form >= 3 then
		return nil
	end
	return Text.fill(Strings.hud.earned.eventTally, { cash = NumberFormat.cash(tally.total) })
end

-- How wide the tally's pill is, as text and padding, at a chip's height.
local function tallyWidth(text: string, height: number): number
	return math.ceil(Measure.text(text, goText(height))) + height * 0.5
end

-- How big it is in each form, for TopRow.
function EventChip.forms(height: number): { TopRow.Form }
	local go = EventChip.hasGo()
	local forms: { TopRow.Form } = {}
	for form = 1, 3 do
		local name, time = EventChip.texts(form)
		local widths = { height * 0.82 }
		if name then
			table.insert(widths, math.ceil(Measure.text(name, height * 0.5)) + 1)
		end
		if time then
			table.insert(widths, Measure.fixed(time, height * 0.5))
		end
		local tally = EventChip.tally(form)
		if tally then
			table.insert(widths, tallyWidth(tally, height))
		end
		forms[form] =
			{ width = HudLayout.chipWidth(height, widths, if go then goWord(height) else nil), height = height }
	end
	return forms
end

-- Rides up to the event, or home.
local function go()
	if goesToEvent() then
		Travel.go(Travel.RIM, true)
	else
		Travel.home()
	end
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
		Visible = EventChip.isShown,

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
		-- The button, at the right end, with a little more room before it than between the rest, so that its outline
		-- keeps off the time.
		New("Frame")({
			Name = "GoRoom",
			BackgroundTransparency = 1,
			LayoutOrder = 5,
			Size = UDim2.fromOffset(
				height * HudLayout.CHIP.buttonGap + HudLayout.chipButton(height, goWord(height)),
				height * 0.8
			),
			Visible = function()
				Store.event()
				return EventChip.hasGo()
			end,
			New("TextButton")({
				Name = "Go",
				Text = "",
				AutoButtonColor = false,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(HudLayout.chipButton(height, goWord(height)), height * 0.8),
				BackgroundColor3 = Theme.colors.white,
				Activated = go,
				TouchArea.attach({ onActivated = go }),
				Anchors.set("eventGo"),
				Tooltip.attach(function()
					Store.event()
					return if goesToEvent() then nil else Strings.travel.homeTip
				end),
				Shape.corner(Theme.radius.round),
				Shape.fill(function()
					Store.event()
					return if goesToEvent() then Theme.fills.green else Theme.fills.blue
				end),
				Shape.outline(Theme.stroke.thin),
				Label({
					Text = function()
						Store.event()
						return if goesToEvent() then Strings.events.go else Strings.travel.home
					end,
					size = goText(height),
					-- The button is as wide as the word. Fitted to it, a phone's would come out a size smaller.
					fit = not raised(height),
					-- Inset, so that a long word such as "Go to Top Level" keeps clear of the button's edge.
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.new(1, -height * 0.4, if raised(height) then 1 else 0.8, 0),
					New("UITextSizeConstraint")({ MaxTextSize = goText(height) }),
				}),
			}),
		}),
		-- What the event has earned the player so far: theirs, apart from what the factory earns.
		New("Frame")({
			Name = "Tally",
			LayoutOrder = 4,
			BackgroundColor3 = Theme.colors.white,
			Size = function()
				local tally = EventChip.tally(form())
				return UDim2.fromOffset(if tally then tallyWidth(tally, height) else 0, height * 0.72)
			end,
			Visible = function()
				return EventChip.tally(form()) ~= nil
			end,
			Shape.corner(Theme.radius.round),
			Shape.fill(Theme.fills.gold),
			Shape.outline(Theme.stroke.thin),
			New("UIScale")({ Motion.popWhen(Store.eventTally, 1.25) }),
			Label({
				Text = function()
					return EventChip.tally(form()) or ""
				end,
				size = goText(height),
				Size = UDim2.fromScale(1, 1),
			}),
		}),
		FixedDigits({
			size = height * 0.5,
			color = Theme.colors.gold,
			LayoutOrder = 3,
			text = function()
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
