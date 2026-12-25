--!strict
-- Every input action and what triggers it. Input turns these into Roblox input actions; KeyHint shows them to players.
-- On-screen buttons do the same things by calling the Store.

export type Binding = {
	key: Enum.KeyCode,
	-- Has to be held too.
	modifier: Enum.KeyCode?,
}

export type Action = {
	name: string,
	-- The first binding in each list that works as things stand is the one shown to players: see Actions.shown.
	keyboard: { Binding },
	gamepad: { Binding },
	-- Its gamepad buttons work while a gamepad's selection is on a screen or the HUD, too. See `padApart`.
	menus: boolean?,
}

export type Context = {
	name: string,
	-- Higher runs first.
	priority: number,
	-- Stops the keys it uses reaching lower priorities, including Roblox's own controls.
	sink: boolean,
	-- Only made in Studio, for developers: never in a live game.
	studio: boolean?,
	-- Its gamepad buttons, but for the actions with `menus`, go in a context of their own (its name and "Pad"), which
	-- is off while a gamepad's selection is on a screen or the HUD: the d-pad moves the selection then, and nothing in
	-- the world.
	padApart: boolean?,
	actions: { Action },
}

-- What is on the screen, for which contexts are on.
export type State = {
	-- The title on joining.
	opening: boolean,
	-- A screen is open.
	screen: boolean,
	-- A gamepad's selection is on the HUD, with no screen open.
	focus: boolean,
	building: boolean,
	finale: boolean,
	-- The screen that is open is the build menu, where the slots' keys still pick.
	parts: boolean?,
}

local Key = Enum.KeyCode

local function action(name: string, keyboard: { Binding }, gamepad: { Binding }?): Action
	return { name = name, keyboard = keyboard, gamepad = gamepad or {} }
end

local function on(key: Enum.KeyCode, modifier: Enum.KeyCode?): { Binding }
	return { { key = key, modifier = modifier } }
end

local SLOT_KEYS = { Key.One, Key.Two, Key.Three, Key.Four, Key.Five, Key.Six, Key.Seven, Key.Eight }

local build = {
	action("PreviousSlot", {}, on(Key.ButtonL1)),
	action("NextSlot", {}, on(Key.ButtonR1)),
	action("Place", on(Key.MouseLeftButton), on(Key.ButtonR2)),
	action("Rotate", on(Key.R), on(Key.ButtonX)),
	-- No key of its own: a tool's own key again, a right-click tap, Esc (see Input) or B put a tool away.
	action("Cancel", {}, on(Key.ButtonB)),
	-- L2 is the gamepad's hand for taking things away: with R2 it removes, with X it clears.
	action("Remove", on(Key.X), on(Key.ButtonR2, Key.ButtonL2)),
	action("Upgrade", on(Key.F), on(Key.ButtonY)),
	action("Move", on(Key.G), on(Key.DPadRight)),
	-- Ctrl+Z is Undo.
	action("Clear", on(Key.Z), on(Key.ButtonX, Key.ButtonL2)),
	action("Copy", { { key = Key.C }, { key = Key.MouseMiddleButton } }, on(Key.DPadDown)),
	action("Undo", {
		{ key = Key.Z, modifier = Key.LeftControl },
		{ key = Key.Z, modifier = Key.RightControl },
	}, on(Key.DPadLeft)),
}

local function inMenus(entry: Action): Action
	entry.menus = true
	return entry
end

local play = {
	action("ToggleBuild", on(Key.B), on(Key.DPadUp)),
	-- The mouse and touch do this too, where they point.
	action("Mine", on(Key.E), on(Key.ButtonX)),
	-- A gamepad's way to the HUD's buttons: puts its selection on the one the guide points at, or else on the menu, at the
	-- button of the last menu used (on the build bar's More in build mode), and takes it off again. In a screen, closes it. The keyboard has a key for each.
	inMenus(action("OpenMenu", {}, on(Key.ButtonSelect))),
	-- Only on a gamepad. With a mouse, the gear button.
	action("OpenSettings", {}, on(Key.DPadDown)),
	-- In build mode, C copies and Y upgrades instead.
	inMenus(action("OpenCodex", on(Key.C), on(Key.ButtonY))),
	action("OpenShop", on(Key.V)),
	-- Outside build mode: the Upgrade button on the card that is up, else into build mode with the Upgrade tool on.
	action("UpgradeHere", on(Key.F), on(Key.DPadRight)),
	-- Outside build mode: the Pause button on the card that is up. A mouse or a finger presses the button itself.
	action("PauseHere", {}, on(Key.DPadLeft)),
	-- Outside build mode: into build mode with that tool on. The same key again goes back out (see BuildMode).
	action("RemoveHere", on(Key.X)),
	action("MoveHere", on(Key.G)),
	action("ClearHere", on(Key.Z)),
}
-- Picking a part starts build mode.
for index, key in SLOT_KEYS do
	table.insert(play, action(`Slot{index}`, on(key)))
end

local Actions = {}

Actions.contexts = {
	-- On but for the title.
	{ name = "Play", priority = 1000, sink = false, padApart = true, actions = play },
	-- On in build mode, while the gamepad's selection is not on the HUD.
	{ name = "Build", priority = 2000, sink = true, actions = build },
	-- On while a screen is open, or a gamepad's selection is on the HUD: B closes the screen, or takes the selection
	-- off the HUD.
	{
		name = "Menu",
		priority = 3000,
		sink = true,
		actions = {
			action("CloseMenu", { { key = Key.Q }, { key = Key.Escape } }, on(Key.ButtonB)),
		},
	},
	-- On while the finale plays, so that its keys don't move the character.
	{
		name = "Cinematic",
		priority = 4000,
		sink = true,
		actions = {
			action(
				"Skip",
				{ { key = Key.Space }, { key = Key.Return } },
				{ { key = Key.ButtonA }, { key = Key.ButtonB } }
			),
		},
	},
	-- On while the title shows on joining: Play, and skipping the arrival. Above everything, so that nothing else
	-- happens, nor does the character jump.
	{
		name = "Title",
		priority = 5000,
		sink = true,
		actions = {
			action("Start", { { key = Key.Return }, { key = Key.Space }, { key = Key.KeypadEnter } }, on(Key.ButtonA)),
		},
	},
	-- Studio's developer panel (ui/dev/DevPanel). Nothing else in the game uses K, and nor do Roblox's own controls.
	{
		name = "Dev",
		priority = 500,
		sink = false,
		studio = true,
		actions = { action("ToggleDevPanel", on(Key.K)) },
	},
} :: { Context }

Actions.slotCount = #SLOT_KEYS

local byName: { [string]: Action } = {}
for _, context in Actions.contexts do
	for _, entry in context.actions do
		byName[entry.name] = entry
	end
end

function Actions.find(name: string): Action
	return byName[name] or error(`No input action called "{name}"`)
end

-- The contexts as Input makes them, with the gamepad buttons of a `padApart` context in one of their own.
function Actions.made(): { Context }
	local made = {}
	for _, context in Actions.contexts do
		if not context.padApart then
			table.insert(made, context)
			continue
		end
		local main, pad = {}, {}
		for _, entry in context.actions do
			if entry.menus then
				table.insert(main, entry)
			else
				table.insert(main, { name = entry.name, keyboard = entry.keyboard, gamepad = {} })
				if #entry.gamepad > 0 then
					table.insert(pad, { name = entry.name, keyboard = {}, gamepad = entry.gamepad })
				end
			end
		end
		table.insert(
			made,
			table.freeze({
				name = context.name,
				priority = context.priority,
				sink = context.sink,
				studio = context.studio,
				actions = main,
			}) :: any
		)
		table.insert(
			made,
			table.freeze({
				name = `{context.name}Pad`,
				priority = context.priority,
				sink = context.sink,
				actions = pad,
			}) :: any
		)
	end
	return made
end

-- Which of the contexts Input makes are on.
function Actions.enabled(state: State): { [string]: boolean }
	local selecting = state.screen or state.focus
	return {
		Play = not state.opening,
		PlayPad = not state.opening and not selecting,
		Title = state.opening,
		Build = state.building and not selecting,
		Menu = selecting,
		Cinematic = state.finale,
		Dev = true,
	}
end

local sorted = Actions.made()
table.sort(sorted, function(a, b)
	return a.priority > b.priority
end)

-- The actions a key or a gamepad button (held with `modifier`, if any) sets off, highest priority first, as Roblox's
-- input actions would. Empty when nothing takes it, such as the d-pad while it moves a selection.
function Actions.resolve(state: State, key: Enum.KeyCode, modifier: Enum.KeyCode?): { string }
	local live = Actions.enabled(state)
	local fired = {}
	for _, context in sorted do
		if not live[context.name] then
			continue
		end
		local took = false
		for _, entry in context.actions do
			for _, list in { entry.keyboard, entry.gamepad } do
				for _, binding in list do
					if binding.key == key and binding.modifier == modifier then
						table.insert(fired, entry.name)
						took = true
					end
				end
			end
		end
		if took and context.sink then
			break
		end
	end
	return fired
end

-- Actions that do the same thing, one in build mode and one outside it, often by another button.
local TWINS: { [string]: string } = {
	Upgrade = "UpgradeHere",
	Remove = "RemoveHere",
	Move = "MoveHere",
	Clear = "ClearHere",
}
for inBuild, outside in table.clone(TWINS) do
	TWINS[outside] = inBuild
end

local function inPlay(state: State): boolean
	return not state.building and not state.screen
end

-- When an action whose key gets through still does nothing, or something else: what the code that listens to it checks
-- first. An action without one always does its thing.
local DOES: { [string]: (State) -> boolean } = {
	ToggleBuild = function(state)
		return state.building or not state.screen
	end,
	Mine = inPlay,
	UpgradeHere = inPlay,
	PauseHere = inPlay,
	RemoveHere = inPlay,
	MoveHere = inPlay,
	ClearHere = inPlay,
	OpenSettings = function(state)
		return not state.screen
	end,
	-- With a screen open or the selection on the HUD, it takes the player back out.
	OpenMenu = function(state)
		return not state.screen and not state.focus
	end,
}
for index in SLOT_KEYS do
	DOES[`Slot{index}`] = function(state)
		return not state.screen or state.parts == true
	end
end

-- The key or button that does an action as things stand, for showing to the player: "Upgrade" is Y in build mode and
-- the d-pad's right outside it. Nil when nothing does it now, and by touch.
--   Actions.shown("Upgrade", state, "gamepad")
function Actions.shown(name: string, state: State, mode: string): Binding?
	if mode == "touch" then
		return nil
	end
	for _, one in { Actions.find(name).name, TWINS[name] } do
		local does = DOES[one]
		if does and not does(state) then
			continue
		end
		local entry = byName[one]
		local bindings: { Binding } = if mode == "gamepad" then entry.gamepad else entry.keyboard
		for _, binding in bindings do
			if Actions.resolve(state, binding.key, binding.modifier)[1] == one then
				return binding
			end
		end
	end
	return nil
end

return Actions
