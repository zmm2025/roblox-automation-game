--!strict
-- Which key or button to name to the player: the one that does the thing as things stand, so that what a line, a tip or
-- a keycap says is always what pressing it does. Every one on screen comes from here. Read inside a Vide effect, it is
-- worked out again when the player goes in or out of build mode, opens a screen, or takes up another input.

local Actions = require("./Actions")
local Store = require("../state/Store")

local Hints = {}

-- Words for each input. `prompt` names no key, for when there is no other or no key does it now.
export type Line = { prompt: string, keyboard: string?, touch: string?, gamepad: string? }

-- Where the key goes in a line.
local KEY = "{key}"

-- The action whose key goes in place of {key}, by the line's name. Those that depend on more are in guide/Pick.
Hints.tutorial = {
	mine_ore = "Mine",
	place_drill = "Place",
	draw_belt = "Place",
	leave_build = "ToggleBuild",
	leave_build_geode = "ToggleBuild",
	upgrade_part = "Upgrade",
} :: { [string]: string }
Hints.tips = {
	belt_backed_up = "Clear",
} :: { [string]: string }

-- The actions with a round button of their own by touch, while a part is in hand: see ui/TouchButtons.
Hints.ROUND = { Place = true, Cancel = true, Rotate = true } :: { [string]: boolean }

-- How things stand, for which keys work.
function Hints.state(): Actions.State
	local screen = Store.screen()
	return {
		opening = Store.opening(),
		screen = screen ~= nil,
		focus = screen == nil and Store.hudSelected(),
		building = Store.buildActive(),
		finale = Store.finale() ~= nil,
		parts = screen == "build",
	}
end

-- The key or button that does an action now, or nil when none does, and by touch.
function Hints.binding(action: string): Actions.Binding?
	return Actions.shown(action, Hints.state(), Store.inputMode())
end

-- Whether the round buttons for a part in hand are up: only by touch, with something to put down or put away.
function Hints.isHolding(): boolean
	return Store.inputMode() == "touch"
		and Store.buildActive()
		and (Store.buildPart() ~= nil or Store.buildCarry() ~= nil)
end

-- Whether there is a button to show for an action now: a key, a gamepad's, or by touch one of the round ones.
function Hints.shows(action: string): boolean
	return Hints.binding(action) ~= nil or (Hints.ROUND[action] == true and Hints.isHolding())
end

local function forInput(line: Line): string?
	local mode = Store.inputMode()
	return if mode == "touch" then line.touch elseif mode == "gamepad" then line.gamepad else line.keyboard
end

-- Whether a line has words of its own for the input the player is using.
function Hints.isOwn(line: Line): boolean
	return forInput(line) ~= nil
end

-- A line for the input the player is using. With {key} still in it when there is a button to show for `action` now, and
-- never otherwise.
function Hints.words(line: Line, action: string?): string
	local text = forInput(line)
	if text == nil or (Hints.hasKey(text) and (action == nil or not Hints.shows(action))) then
		return line.prompt
	end
	return text
end

function Hints.hasKey(text: string): boolean
	return string.find(text, KEY, 1, true) ~= nil
end

-- The words before the key, and after it.
function Hints.around(text: string): (string, string)
	local from, to = string.find(text, KEY, 1, true)
	if from == nil or to == nil then
		return text, ""
	end
	return (string.gsub(string.sub(text, 1, from - 1), "%s+$", "")), (string.gsub(string.sub(text, to + 1), "^%s+", ""))
end

return Hints
