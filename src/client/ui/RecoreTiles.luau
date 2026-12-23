--!strict
-- What a Recore keeps and what starts over, as the pictures on the Recore screen: what rules/Recore and RecoreService
-- do, one tile for each thing. The words under them are Strings.recore.tiles, by id. Plain data, so it can be tested.

export type Tile = {
	id: string,
	-- An icon the game already uses for the thing.
	icon: string,
	-- The fill of Theme's that an icon drawn from shapes takes its colour from, instead of its own.
	tint: string?,
}

local keeps: { Tile } = {
	-- The icon of the button that rebuilds a floor, in a blueprint's blue.
	{ id = "blueprints", icon = "copy", tint = "blue" },
	-- What can be built: the Build button's icon.
	{ id = "unlocks", icon = "hammer" },
	{ id = "collection", icon = "codex" },
	{ id = "sparks", icon = "sparks" },
	-- The Offline Vault's icon in the Shop: it is all that Sparks buy.
	{ id = "sparkUpgrades", icon = "clock" },
}

local resets: { Tile } = {
	{ id = "cash", icon = "coin" },
	{ id = "buildings", icon = "forge" },
	{ id = "quests", icon = "list" },
	-- Core Boost's icon in the Shop, a coin with an arrow up, for all four that cash buys.
	{ id = "cashUpgrades", icon = "core_boost" },
	-- The way down is shut again, below the first layer.
	{ id = "layer", icon = "layer_1" },
}

return { keeps = keeps, resets = resets }
