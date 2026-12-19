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

export type Goal = { kind: "sell", item: string, count: number } | { kind: "sellTag", tag: string, count: number }

export type Quest = {
	goal: Goal,
	-- What to do after that, one after another.
	more: { Goal }?,
	unlocks: { Unlock },
}

local function sell(item: string, count: number, ...: Unlock): Quest
	return { goal = { kind = "sell", item = item, count = count }, unlocks = { ... } }
end

local function sellTag(tag: string, count: number, ...: Unlock): Quest
	return { goal = { kind = "sellTag", tag = tag, count = count }, unlocks = { ... } }
end

local GEM: string = "gem"

-- One with several goals, as an item and a count each. The item "gem" is any gem.
local function chain(goals: { { any } }, ...: Unlock): Quest
	local list: { Goal } = {}
	for _, entry in goals do
		local id: string, count: number = entry[1], entry[2]
		if id == GEM then
			table.insert(list, { kind = "sellTag", tag = id, count = count })
		else
			table.insert(list, { kind = "sell", item = id, count = count })
		end
	end
	local first = table.remove(list, 1) :: Goal
	return { goal = first, more = list, unlocks = { ... } }
end

-- Quests[layer] is that layer's, in the order they are done. Any variant counts. The deeper layers take longer, so
-- their quests have several goals, to keep each one short.
local Quests: { { Quest } } = {
	{
		sell("sunstone_ore", 5, { kind = "building", id = "drill" }, { kind = "building", id = "belt" }),
		sell("sunstone_ore", 7, { kind = "building", id = "forge" }),
		sell("sunstone_bar", 8, { kind = "track", id = "pickaxe_power", level = 5 }),
		sell(
			"sunstone_bar",
			40,
			{ kind = "track", id = "core_boost", level = 21 },
			{ kind = "building", id = "splitter" }
		),
		sell(
			"sunstone_bar",
			80,
			{ kind = "building", id = "bridge" },
			{ kind = "upgrade", id = "bigger_bag", level = 2 }
		),
		sell("sunstone_bar", 130, { kind = "tier", id = "forge", tier = 2 }),
		sell("sunstone_bar", 200, { kind = "breakthrough", layer = 2 }),
	},
	{
		sell("sporeglass_ore", 40, { kind = "building", id = "sorter" }),
		sell("glowglass", 80, { kind = "building", id = "cracker" }),
		sellTag("gem", 8, { kind = "tier", id = "drill", tier = 2 }),
		sell("glowglass", 420, { kind = "building", id = "cash_portal" }),
		sellTag("gem", 50, { kind = "codexLuck" }, { kind = "track", id = "belt_speed", level = 2 }),
		sell("glowglass", 950, { kind = "tier", id = "cracker", tier = 2 }),
		-- Starts with a different job to the one before: it puts the Geode Crackers it just raised to Mk 2 to work.
		chain({ { GEM, 70 }, { "glowglass", 900 } }, { kind = "breakthrough", layer = 3 }),
	},
	{
		sell("prism_ore", 60, { kind = "building", id = "lift" }),
		sell("prism_lens", 140, { kind = "building", id = "assembler" }),
		sell("sun_prism", 40, { kind = "tier", id = "assembler", tier = 2 }),
		chain({ { "glow_lantern", 100 }, { "glow_lantern", 190 } }, { kind = "tier", id = "drill", tier = 3 }),
		sell("sun_prism", 100, { kind = "tier", id = "forge", tier = 3 }, { kind = "recipe", id = "crack_geode_rare" }),
		chain({ { "glow_lantern", 300 }, { "glow_lantern", 300 } }, { kind = "track", id = "belt_speed", level = 3 }),
		chain({ { "glow_lantern", 420 }, { "glow_lantern", 420 } }, { kind = "breakthrough", layer = 4 }),
	},
	{
		sell("ember_ore", 100, { kind = "building", id = "generator" }),
		chain(
			{ { "ember_ingot", 260 }, { "ember_ingot", 330 } },
			{ kind = "track", id = "pickaxe_power", level = 6 },
			{ kind = "track", id = "bigger_bag", level = 8 }
		),
		chain({ { "ember_ingot", 520 }, { "ember_ingot", 650 } }, { kind = "tier", id = "assembler", tier = 3 }),
		chain(
			{ { "gem", 300 }, { "heat_engine", 60 }, { "heat_engine", 150 } },
			{ kind = "tier", id = "cracker", tier = 3 }
		),
		chain({ { "ember_ingot", 1_250 }, { "heat_engine", 300 } }, { kind = "track", id = "core_boost", level = 41 }),
		chain({ { "heat_engine", 350 }, { "ember_ingot", 2_300 } }, { kind = "tier", id = "generator", tier = 2 }),
		chain(
			{ { "heat_engine", 350 }, { "ember_ingot", 2_800 }, { "heat_engine", 350 } },
			{ kind = "recore" },
			{ kind = "breakthrough", layer = 5 }
		),
	},
	{
		chain({ { "voltite_ore", 140 }, { "bolt_crystal", 170 } }, { kind = "track", id = "core_boost", level = 51 }),
		chain({ { "volt_coil", 460 }, { "bolt_crystal", 340 } }, { kind = "recipe", id = "boost_volt_coil" }),
		chain(
			{ { "volt_coil", 750 }, { "volt_coil", 1_100 }, { "bolt_crystal", 430 } },
			{ kind = "track", id = "core_boost", level = 121 }
		),
		chain(
			{ { "gem", 750 }, { "storm_battery", 65 }, { "storm_battery", 220 } },
			{ kind = "recipe", id = "boost_magma_cell" }
		),
		chain(
			{ { "volt_coil", 2_400 }, { "storm_battery", 300 }, { "bolt_crystal", 860 } },
			{ kind = "track", id = "pickaxe_power", level = 7 }
		),
		chain(
			{ { "storm_battery", 340 }, { "volt_coil", 3_000 }, { "storm_battery", 340 } },
			{ kind = "track", id = "offline_vault", level = 4 }
		),
		chain(
			{ { "storm_battery", 430 }, { "volt_coil", 3_600 }, { "storm_battery", 430 } },
			{ kind = "breakthrough", layer = 6 }
		),
	},
	{
		chain(
			{ { "stardust", 210 }, { "starsteel", 370 }, { "starsteel", 950 } },
			{ kind = "building", id = "tube_in" },
			{ kind = "building", id = "tube_out" }
		),
		chain(
			{ { "starsteel", 1_050 }, { "pocket_star", 65 }, { "starsteel", 1_050 }, { "pocket_star", 160 } },
			{ kind = "track", id = "pickaxe_power", level = 8 }
		),
		chain(
			{ { "pocket_star", 420 }, { "gem", 1_250 }, { "starsteel", 2_300 } },
			{ kind = "track", id = "core_boost", level = 251 }
		),
		chain(
			{ { "pocket_star", 490 }, { "starsteel", 3_200 }, { "pocket_star", 490 } },
			{ kind = "hyperVein", rate = 2 }
		),
		chain(
			{ { "pocket_star", 490 }, { "starsteel", 3_700 }, { "pocket_star", 490 } },
			{ kind = "tier", id = "generator", tier = 3 }
		),
		chain(
			{ { "pocket_star", 490 }, { "starsteel", 4_800 }, { "pocket_star", 490 }, { "gem", 1_600 } },
			{ kind = "track", id = "offline_vault", level = 5 }
		),
		chain(
			{ { "pocket_star", 540 }, { "starsteel", 5_000 }, { "pocket_star", 540 }, { "pocket_star", 520 } },
			{ kind = "finale" }
		),
	},
}

return Quests
