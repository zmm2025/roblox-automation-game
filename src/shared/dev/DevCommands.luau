--!strict
-- The testing shortcuts Studio's developer panel may ask the server for, and what each may be given. The server checks
-- every request against this before it runs PlayDebug's command of the same name, which is what the chat commands run.
-- None of it exists outside Studio: see DevCommands.enabled. Pure, so it can be tested.
--   local ok, reason = DevCommands.check("layer", { 3 }, { factories = { "starter" } })

local Content = require("../content/Content")

-- What the server knows that the checks need.
export type Context = {
	-- The names of the DebugLayouts factories.
	factories: { string },
}

-- One argument: a whole number from `low` to `high`, or one of `choices`.
export type Arg = {
	name: string,
	low: number?,
	high: number?,
	choices: ((context: Context) -> { string })?,
}

local DevCommands = {}

-- The RemoteFunction in ReplicatedStorage, made only in Studio.
DevCommands.REMOTE = "DevPanel"
-- An attribute on that remote: the DebugLayouts factories' names, joined by commas.
DevCommands.FACTORIES = "Factories"
-- An attribute on workspace that hides the panel's tab while true, for clean screenshots.
DevCommands.HIDDEN = "DevPanelHidden"
-- What `event` takes to end the event running now.
DevCommands.END_EVENT = "end"

-- The most a single press may give or skip.
local MOST_CASH = 1_000_000_000_000
local MOST_SPARKS = 1_000_000
local MOST_MINUTES = 7 * 24 * 60

-- The layers that can be opened: all but the first, which always is.
function DevCommands.layers(): { number }
	local list = {}
	for layer = 2, #Content.floors do
		table.insert(list, layer)
	end
	return list
end

-- The server events, by id, in the order Events lists them.
function DevCommands.serverEvents(): { string }
	local list = {}
	for _, kind in Content.events.server.kinds do
		table.insert(list, kind.id)
	end
	return list
end

-- The rare variants, by id: every one but the plain one, which comes first.
function DevCommands.variants(): { string }
	local list = {}
	for index, variant in Content.variants do
		if index > 1 then
			table.insert(list, variant.id)
		end
	end
	return list
end

local function whole(name: string, low: number, high: number): Arg
	return { name = name, low = low, high = high }
end

local function oneOf(name: string, choices: (context: Context) -> { string }): Arg
	return { name = name, choices = choices }
end

local function eventChoices(): { string }
	local list = DevCommands.serverEvents()
	table.insert(list, DevCommands.END_EVENT)
	return list
end

-- Every command the panel may send, with its arguments in order. Each is a command of PlayDebug's.
DevCommands.commands = table.freeze({
	cash = { whole("amount", 1, MOST_CASH) },
	sparks = { whole("amount", 1, MOST_SPARKS) },
	quest = {},
	layer = { whole("layer", 2, #Content.floors) },
	recore = {},
	event = { oneOf("event", eventChoices) },
	hyper = {},
	rush = {},
	variant = { oneOf("variant", DevCommands.variants) },
	away = { whole("minutes", 1, MOST_MINUTES) },
	rebuild = { whole("floor", 1, #Content.floors) },
	place = {
		oneOf("factory", function(context: Context)
			return context.factories
		end),
	},
	clear = {},
} :: { [string]: { Arg } })

local function checkArg(arg: Arg, value: any, context: Context): string?
	if arg.choices then
		local choices = arg.choices(context)
		if type(value) ~= "string" or table.find(choices, value) == nil then
			return `{arg.name} must be one of: {table.concat(choices, ", ")}`
		end
		return nil
	end
	local low, high = arg.low :: number, arg.high :: number
	if type(value) ~= "number" or value ~= value or value % 1 ~= 0 or value < low or value > high then
		return `{arg.name} must be a whole number from {low} to {high}`
	end
	return nil
end

-- Whether the server may run `command` with `args`, and if not, why. `args` is a list.
function DevCommands.check(command: any, args: any, context: Context): (boolean, string?)
	if type(command) ~= "string" then
		return false, "no such shortcut"
	end
	local spec = DevCommands.commands[command]
	if spec == nil then
		return false, `no shortcut called {command}`
	end
	if type(args) ~= "table" then
		return false, "its arguments must be a list"
	end
	local count = 0
	for key in args do
		if type(key) ~= "number" or key < 1 or key > #spec or key % 1 ~= 0 then
			return false, `{command} takes {#spec} argument{if #spec == 1 then "" else "s"}`
		end
		count += 1
	end
	if count ~= #spec then
		return false, `{command} takes {#spec} argument{if #spec == 1 then "" else "s"}`
	end
	for index, arg in spec do
		local problem = checkArg(arg, args[index], context)
		if problem then
			return false, problem
		end
	end
	return true, nil
end

-- Whether what a PlayDebug command returned means it worked, and if it says why not, that. Most return true or false;
-- `rebuild` returns a reason, which is "Ok" when it worked; `place` returns how many buildings it could not place; `recore`
-- returns the Shards it paid, or nil.
function DevCommands.outcome(command: string, result: any): (boolean, string?)
	if result == nil or result == false then
		return false, nil
	elseif type(result) == "string" then
		return result == "Ok", if result == "Ok" then nil else result
	elseif command == "place" and type(result) == "number" and result > 0 then
		return false, `{result} did not fit: clear the plot first`
	end
	return true, nil
end

-- Whether the panel, its key and its remote should exist: only in Studio, never in a live server.
function DevCommands.enabled(runService: { IsStudio: (self: any) -> boolean }): boolean
	return runService:IsStudio() == true
end

return DevCommands
