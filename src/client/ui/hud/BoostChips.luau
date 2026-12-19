--!strict
--# selene: allow(mixed_table)
-- In the row of chips along the top: the player's Hyper Vein while it's up, with its hits and time, and their
-- overcharged floor. Each is its own chip, so they sit side by side with the rest, and each drops its words where there
-- isn't room for them (see TopRow).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("../components/Chip")
local FixedDigits = require("../components/FixedDigits")
local Icon = require("../components/Icon")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TopRow = require("../TopRow")

export type Props = {
	height: number,
	-- 1 for all of it, 2 for its shortest.
	form: (() -> number)?,
	[any]: any,
}

local BoostChips = {}

-- What the Hyper Vein's chip says in a form: its words, and its time.
function BoostChips.veinTexts(form: number): (string, string)
	local vein = Store.vein()
	if vein == nil then
		return "", ""
	end
	local words = Strings.pickaxe.richVein
	local template = if form == 1 then words.chip else words.chipShort
	return Text.fill(template, { count = vein.hits, target = vein.needed }), NumberFormat.time(vein.secondsLeft)
end

-- The same for the overcharged floor. Its shortest has no words.
function BoostChips.chargeTexts(form: number): (string, string)
	local overcharge = Store.overcharge()
	if overcharge == nil then
		return "", ""
	end
	local words = if form == 1
		then Text.fill(Strings.pickaxe.richVein.overchargeChip, { floor = overcharge.floor })
		else ""
	return words, NumberFormat.time(overcharge.secondsLeft)
end

local function formsOf(height: number, texts: (form: number) -> (string, string)): { TopRow.Form }
	local forms: { TopRow.Form } = {}
	for form = 1, 2 do
		local words, time = texts(form)
		local widths = { height * 0.82 }
		if words ~= "" then
			table.insert(widths, Measure.fixed(words, height * 0.5))
		end
		table.insert(widths, Measure.fixed(time, height * 0.5))
		forms[form] = { width = Measure.chip(height, widths), height = height }
	end
	return forms
end

-- How big each chip is in each form, for TopRow.
function BoostChips.veinForms(height: number): { TopRow.Form }
	return formsOf(height, BoostChips.veinTexts)
end

function BoostChips.chargeForms(height: number): { TopRow.Form }
	return formsOf(height, BoostChips.chargeTexts)
end

local function hits(): number
	local vein = Store.vein()
	return if vein then vein.hits else 0
end

local function isCharged(): boolean
	return Store.overcharge() ~= nil
end

type Look = {
	name: string,
	icon: string,
	fill: Theme.Fill,
	shown: () -> boolean,
	pop: any,
	texts: (form: number) -> (string, string),
}

local function view(props: Props, look: Look): any
	local height = props.height
	local form = props.form or function()
		return 1
	end
	local function words(): string
		return (look.texts(form()))
	end
	return Chip(Props.forward(props, {
		Name = look.name,
		height = height,
		fill = look.fill,
		Visible = look.shown,
		New("UIScale")({ look.pop }),
		Icon({ name = look.icon, size = height * 0.82, LayoutOrder = 1 }),
		FixedDigits({
			size = height * 0.5,
			LayoutOrder = 2,
			text = words,
			Visible = function()
				return words() ~= ""
			end,
		}),
		FixedDigits({
			size = height * 0.5,
			color = Theme.colors.gold,
			LayoutOrder = 3,
			text = function()
				local _, time = look.texts(form())
				return time
			end,
		}),
	}))
end

function BoostChips.Vein(props: Props): any
	return view(props, {
		name = "Vein",
		icon = "pickaxe",
		fill = Theme.fills.pink,
		shown = function()
			return Store.vein() ~= nil
		end,
		pop = Motion.popWhen(hits, 1.2),
		texts = BoostChips.veinTexts,
	})
end

function BoostChips.Overcharge(props: Props): any
	return view(props, {
		name = "Overcharge",
		icon = "bolt",
		fill = Theme.fills.blue,
		shown = isCharged,
		pop = Motion.popWhen(isCharged, 1.3),
		texts = BoostChips.chargeTexts,
	})
end

return BoostChips
