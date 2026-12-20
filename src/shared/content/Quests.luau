--!strict

export type Unlock =
	{ kind: "building", id: string }
	| { kind: "tier", id: string, tier: number }
	-- Gives a level of an upgrade.
	| { kind: "upgrade", id: string, level: number }
	-- Puts an upgrade's locked levels on sale, up to this one.
	| { kind: "track", id: string, level: number }
	-- Lets machines use a boosted recipe.
	| { kind: "recipe", id: string }
	| { kind: "codexLuck" }
	-- Hyper Veins come this many times as often.
	| { kind: "hyperVein", rate: number }
	-- Opens the next layer. One that needs more Recores than the player has done stays shut.
	| { kind: "breakthrough", layer: number }
	-- Offers a Recore. Only said when the breakthrough beside it stays shut.
	| { kind: "recore" }
	-- Lights the Star Beacon.
	| { kind: "finale" }

-- What a quest asks for:
--   - `sell`: so many of an item sold. With `by = "belt"`, only what reaches a seller on a belt counts, not what the
--     player carries there.
--   - `sellTag`: so many sold of anything with the tag, such as any gem.
--   - `have`: so many of a building on the plot, on any floor, at `tier` or higher. It counts what stands now, so it can
--     go down again until the quest is claimed.
export type Goal =
	{ kind: "sell", item: string, count: number, by: "belt"? }
	| { kind: "sellTag", tag: string, count: number }
	| { kind: "have", id: string, count: number, tier: number? }

-- Something the player has to do to get on with a quest, which the quest card says, and the arrow points at, until the
-- game shows it done. See client/guide/Steps.
--   - `mine`: mine the ore by hand and sell it at the Core Drill.
--   - `drill`: put a Drill on a free rock.
--   - `belt`: join the Drills up to the Core Drill.
--   - `forge`: put a Forge on the line, and join it up.
--   - `watch`: nothing left to do but let it sell.
--   - `upgrade`: raise one of the goal's buildings to the goal's tier.
--   - `cracker`: get gems out of the Geode rocks with a Geode Cracker.
--   - `crafter`: put a Crafter down and feed it both its inputs.
--   - `lift`: put an Item Lift down, to bring something from another floor.
--   - `generator`: put a Generator down and feed it fuel.
--   - `floor`: go to the floor that makes what the goal asks for.
export type Step =
	"mine"
	| "drill"
	| "belt"
	| "forge"
	| "watch"
	| "upgrade"
	| "cracker"
	| "crafter"
	| "lift"
	| "generator"
	| "floor"

export type Quest = {
	goal: Goal,
	-- Nothing, for one that only pays Sparks.
	unlocks: { Unlock },
	-- What to do for it, in order. Left out when it only takes time, or the player has done it all before.
	steps: { Step }?,
	-- It asks for the same as the quest before, on purpose. No quest does that otherwise.
	again: boolean?,
}

-- Builds a quest. `steps` may be left out.
local function quest(goal: Goal, unlocks: { Unlock }, steps: { string }?): Quest
	return { goal = goal, unlocks = unlocks, steps = steps :: any }
end

local function sell(item: string, count: number): Goal
	return { kind = "sell", item = item, count = count }
end

-- Only what a belt brings to a seller counts.
local function byBelt(item: string, count: number): Goal
	return { kind = "sell", item = item, count = count, by = "belt" }
end

local function gems(count: number): Goal
	return { kind = "sellTag", tag = "gem", count = count }
end

local function have(id: string, count: number, tier: number?): Goal
	return { kind = "have", id = id, count = count, tier = tier }
end

local function building(id: string): Unlock
	return { kind = "building", id = id }
end

local function tier(id: string, level: number): Unlock
	return { kind = "tier", id = id, tier = level }
end

local function track(id: string, level: number): Unlock
	return { kind = "track", id = id, level = level }
end

local function recipe(id: string): Unlock
	return { kind = "recipe", id = id }
end

local function down(layer: number): Unlock
	return { kind = "breakthrough", layer = layer }
end

-- Quests[layer] is that layer's, in the order they are done. Any variant counts. Each asks for one thing, never the same
-- thing as the quest before, and each machine comes just after the player has met the problem it solves. From layer 2,
-- every layer sends the player back once to grow a floor above: a goal for something only that floor makes, sized so
-- that the factory they left there has to be upgraded to make it in good time.
local Quests: { { Quest } } = {
	{
		quest(sell("sunstone_ore", 5), { building("drill"), building("belt") }, { "mine" }),
		quest(byBelt("sunstone_ore", 20), { building("forge") }, { "drill", "belt", "watch" }),
		quest(sell("sunstone_bar", 10), { track("pickaxe_power", 5) }, { "forge", "watch" }),
		-- The one place the same thing is asked for twice in a row: the new Forge line, five times over, to settle the money
		-- loop before the factory grows.
		{ goal = sell("sunstone_bar", 80), unlocks = { track("core_boost", 21) }, again = true },
		-- Four Drills are more than one Forge can take: the Splitter comes next.
		quest(have("drill", 4), { building("splitter") }),
		quest(have("forge", 2), { { kind = "upgrade", id = "bigger_bag", level = 2 } }, { "forge" }),
		quest(sell("sunstone_bar", 500), { tier("forge", 2) }),
		quest(have("forge", 2, 2), { tier("drill", 2) }, { "upgrade" }),
		quest(sell("sunstone_bar", 1_800), { down(2) }),
	},
	{
		-- Belts from the Glowspore rocks have to cross here: the Bridge comes next.
		quest(sell("sporeglass_ore", 40), { building("bridge") }),
		quest(sell("glowglass", 200), { building("cracker") }),
		-- Geodes and Glowspore share the belts: the Sorter comes next.
		quest(gems(10), { building("sorter") }, { "cracker" }),
		quest(sell("sunstone_bar", 2_000), { building("cash_portal") }, { "floor" }),
		quest(sell("glowglass", 1_500), { { kind = "codexLuck" }, track("belt_speed", 2) }),
		quest(gems(80), { tier("cracker", 2) }),
		quest(sell("glowglass", 3_500), { down(3) }),
	},
	{
		quest(sell("prism_ore", 60), { track("belt_speed", 3) }),
		quest(sell("prism_lens", 150), { building("assembler") }),
		-- Prism Lanterns need Glowglass from the floor above: the Item Lift comes next.
		quest(sell("sun_prism", 100), { building("lift") }, { "crafter" }),
		quest(sell("glow_lantern", 120), { tier("assembler", 2) }, { "lift" }),
		quest(sell("sunstone_bar", 2_000), { tier("drill", 3) }, { "floor" }),
		quest(sell("sun_prism", 500), { tier("forge", 3), recipe("crack_geode_rare") }),
		quest(gems(150), {}),
		quest(sell("glow_lantern", 1_700), { down(4) }),
	},
	{
		quest(sell("ember_ore", 150), { track("pickaxe_power", 6), track("bigger_bag", 8) }),
		quest(sell("ember_ingot", 1_700), { building("generator") }),
		quest(have("generator", 1), { tier("assembler", 3) }, { "generator" }),
		quest(sell("heat_engine", 700), { tier("cracker", 3) }),
		quest(sell("glowglass", 5_000), { track("core_boost", 41) }, { "floor" }),
		quest(sell("ember_ingot", 7_000), { tier("generator", 2) }),
		quest(gems(600), {}),
		quest(sell("heat_engine", 2_000), { { kind = "recore" }, down(5) }),
	},
	{
		quest(sell("voltite_ore", 140), { track("core_boost", 51) }),
		quest(sell("bolt_crystal", 510), { recipe("boost_volt_coil") }),
		quest(sell("volt_coil", 2_310), { track("core_boost", 121) }),
		quest(gems(750), { recipe("boost_magma_cell") }),
		quest(sell("storm_battery", 585), { track("pickaxe_power", 7) }),
		quest(sell("bolt_crystal", 1_290), { track("offline_vault", 4) }),
		quest(sell("volt_coil", 5_400), {}),
		quest(sell("glow_lantern", 1_500), {}, { "floor" }),
		quest(sell("storm_battery", 1_540), {}),
		quest(sell("volt_coil", 3_600), { down(6) }),
	},
	{
		quest(sell("stardust", 210), { building("tube_in"), building("tube_out") }),
		quest(sell("starsteel", 2_370), { track("pickaxe_power", 8) }),
		quest(sell("pocket_star", 225), { track("core_boost", 251) }),
		quest(gems(1_250), { { kind = "hyperVein", rate = 2 } }),
		quest(sell("starsteel", 3_350), {}),
		quest(sell("pocket_star", 1_400), { tier("generator", 3) }),
		quest(sell("sunstone_bar", 4_000), {}, { "floor" }),
		quest(sell("starsteel", 6_900), { track("offline_vault", 5) }),
		quest(gems(1_600), {}),
		quest(sell("pocket_star", 1_980), {}),
		quest(sell("starsteel", 9_800), {}),
		quest(sell("pocket_star", 1_580), { { kind = "finale" } }),
	},
}

return Quests
