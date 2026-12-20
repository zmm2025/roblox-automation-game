--!strict
-- What Studio's developer panel shows: its words, and every shortcut button, by group. A new shortcut is one more entry
-- in DevButtons.list, for a command that shared/dev/DevCommands accepts. These words are for developers, not players,
-- so they stay here rather than in content/Strings. Pure, so it can be tested.
--   DevButtons.list({ floors = 3, factories = { "starter" } })

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DevCommands = require(ReplicatedStorage.Shared.dev.DevCommands)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)

export type Button = {
	group: string,
	label: string,
	-- A DevCommands command, and its arguments.
	command: string,
	args: { any },
	-- Needs a second press.
	confirm: boolean?,
}

-- What the list depends on: how many floors are open, and the DebugLayouts factories the server has.
export type Context = { floors: number, factories: { string } }

local DevButtons = {}

DevButtons.TEXT = table.freeze({
	tab = "Dev",
	title = "Dev shortcuts",
	close = "Close",
	hideTab = "Hide tab",
	ready = "Press a shortcut. Studio only.",
	working = "{label}...",
	done = "{label}: done",
	failed = "{label}: not done, {why}",
	confirm = "Press {label} again to confirm",
	noRemote = "the server has no panel remote",
	-- When the game says no without saying why.
	refused = "the game said no",
})

-- The groups, in the order they are shown.
DevButtons.GROUPS = table.freeze({
	"Cash and Sparks",
	"Progress",
	"Events",
	"Rare finds",
	"Time away",
	"Factory",
})

-- Why a command may not have worked, when the game doesn't say.
local WHY: { [string]: string } = {
	quest = "no quest to meet or claim",
	layer = "a quest on the way could not be finished",
	recore = "a Recore needs layer 4 finished",
	hyper = "a Hyper Vein is already running",
	rush = "a Rush Quest can't be offered now",
	variant = "the player isn't loaded yet",
	clear = "the player has no plot",
	event = "the server would not start it",
}

-- The reasons the server gives, in plain words.
local REASONS: { [string]: string } = {
	NoBlueprint = "that floor has no blueprint; do a Recore first",
	Nothing = "that floor is already built",
	CannotAfford = "not enough cash",
	RateLimited = "too fast; try again",
}

local CASH = { 10_000, 1_000_000, 100_000_000 }
local SPARKS = { 50, 500, 5_000 }
local AWAY = {
	{ minutes = 10, label = "Away 10 min" },
	{ minutes = 60, label = "Away 1 hour" },
	{ minutes = 8 * 60, label = "Away 8 hours" },
}

-- "goldRush" -> "Gold Rush"
local function words(id: string): string
	local spaced = string.gsub(id, "(%u)", " %1")
	return (string.gsub(spaced, "^%l", string.upper))
end

function DevButtons.list(context: Context): { Button }
	local list: { Button } = {}
	local function add(group: string, label: string, command: string, args: { any }?, confirm: boolean?)
		table.insert(list, { group = group, label = label, command = command, args = args or {}, confirm = confirm })
	end

	for _, amount in CASH do
		add("Cash and Sparks", `+{NumberFormat.cash(amount)}`, "cash", { amount })
	end
	for _, amount in SPARKS do
		add("Cash and Sparks", `+{NumberFormat.commas(amount)} Sparks`, "sparks", { amount })
	end

	add("Progress", "Meet quest (or claim it)", "quest")
	for _, layer in DevCommands.layers() do
		add("Progress", `Open layer {layer}`, "layer", { layer })
	end
	add("Progress", "Recore", "recore")

	for _, id in DevCommands.serverEvents() do
		add("Events", `Start {words(id)}`, "event", { id })
	end
	add("Events", "End event", "event", { DevCommands.END_EVENT })
	add("Events", "Start Hyper Vein", "hyper")
	add("Events", "Offer Rush Quest", "rush")

	for _, id in DevCommands.variants() do
		-- By the name players see, such as Shiny and Cosmic, not the id.
		local named = (Strings.variants :: any)[id]
		add("Rare finds", `Next item {if named then named.name else words(id)}`, "variant", { id })
	end

	for _, away in AWAY do
		add("Time away", away.label, "away", { away.minutes })
	end

	for floor = 1, context.floors do
		add("Factory", `Rebuild floor {floor}`, "rebuild", { floor })
	end
	for _, name in context.factories do
		add("Factory", `Place {name}`, "place", { name })
	end
	add("Factory", "Clear plot", "clear", nil, true)

	return list
end

-- The line at the bottom of the panel after a button has been pressed: what was done, or why it wasn't.
function DevButtons.describe(button: Button, ok: boolean, reason: string?): string
	if ok then
		return Text.fill(DevButtons.TEXT.done, { label = button.label })
	end
	local ending = button.command == "event" and button.args[1] == DevCommands.END_EVENT
	local why = if reason
		then REASONS[reason] or reason
		elseif ending then "no event is running"
		else WHY[button.command] or DevButtons.TEXT.refused
	return Text.fill(DevButtons.TEXT.failed, { label = button.label, why = why })
end

-- The factories' names, from the remote's attribute.
function DevButtons.factories(attribute: any): { string }
	if type(attribute) ~= "string" or attribute == "" then
		return {}
	end
	return string.split(attribute, ",")
end

return DevButtons
