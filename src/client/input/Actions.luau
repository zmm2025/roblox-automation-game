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
	-- The first binding in each list is the one shown to players.
	keyboard: { Binding },
	gamepad: { Binding },
}

export type Context = {
	name: string,
	-- Higher runs first.
	priority: number,
	-- Stops the keys it uses reaching lower priorities, including Roblox's own controls.
	sink: boolean,
	-- Only made in Studio, for developers: never in a live game.
	studio: boolean?,
	actions: { Action },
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

local play = {
	action("ToggleBuild", on(Key.B), on(Key.DPadUp)),
	-- The mouse and touch do this too, where they point.
	action("Mine", on(Key.E), on(Key.ButtonX)),
	-- The last menu used: a gamepad's way into the menus. The keyboard has a key for each.
	action("OpenMenu", {}, on(Key.ButtonSelect)),
	-- Only on a gamepad, as the d-pad moves around inside screens. With a mouse, the gear button.
	action("OpenSettings", {}, on(Key.DPadDown)),
	-- In build mode, C copies and Y upgrades instead.
	action("OpenCodex", on(Key.C), on(Key.ButtonY)),
	action("OpenShop", on(Key.V)),
	-- Outside build mode: the Upgrade button on the card that is up, else into build mode with the Upgrade tool on.
	action("UpgradeHere", on(Key.F), on(Key.DPadRight)),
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
	-- Always on.
	{ name = "Play", priority = 1000, sink = false, actions = play },
	-- On in build mode.
	{ name = "Build", priority = 2000, sink = true, actions = build },
	-- On while a screen is open.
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

return Actions
