--!strict
-- What a Recore keeps and what starts over, as the pictures on the Recore screen: what rules/Recore and RecoreService
-- do, one tile for each thing. The words under them are Strings.recore.tiles, by id. Plain data, so it can be tested.

export type Tile = {
	id: string,
	-- An icon the game already uses for the thing.
	icon: string,
	-- The fill of Theme's that an icon drawn from shapes takes its colour from, instead of its own.
	tint: string?,
	-- With a green arrow up over its top right, as Core Boost's picture has.
	boosted: boolean?,
}

local keeps: { Tile } = {
	-- The icon of the button that rebuilds a floor, in a blueprint's blue.
	{ id = "blueprints", icon = "copy", tint = "blue" },
	-- What can be built: the Build button's icon.
	{ id = "unlocks", icon = "hammer" },
	{ id = "collection", icon = "codex" },
	{ id = "sparks", icon = "sparks" },
	-- The pair of the picture for Cash upgrades.
	{ id = "sparkUpgrades", icon = "sparks", boosted = true },
}

local resets: { Tile } = {
	{ id = "cash", icon = "coin" },
	-- What is in it, which is lost, and the Bigger Bag with it (see MiningService).
	{ id = "bag", icon = "backpack" },
	{ id = "buildings", icon = "forge" },
	{ id = "quests", icon = "list" },
	-- Core Boost's icon in the Shop, a coin with an arrow up, for all four that cash buys.
	{ id = "cashUpgrades", icon = "core_boost" },
	-- The way down is shut again, below the first layer.
	{ id = "layer", icon = "layer_1" },
}

local RecoreTiles = { keeps = keeps, resets = resets }

-- Shares `room` between the two boxes, by what each holds: the gap between tiles, the same in both, and each box's
-- width. `first` and `second` are how wide their tiles are, and `pad` is kept clear at both ends of a box.
function RecoreTiles.share(first: { number }, second: { number }, room: number, pad: number): (number, number, number)
	local function sum(widths: { number }): number
		local total = 0
		for _, width in widths do
			total += width
		end
		return total
	end
	local gap = (room - pad * 4 - sum(first) - sum(second)) // (#first + #second - 2)
	local function box(widths: { number }): number
		return sum(widths) + gap * (#widths - 1) + pad * 2
	end
	return gap, box(first), box(second)
end

return RecoreTiles
