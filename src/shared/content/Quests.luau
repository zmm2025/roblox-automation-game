--!strict

export type Unlock =
	{ kind: "building", id: string }
	| { kind: "tier", id: string, tier: number }
	-- Gives a level of an upgrade.
	| { kind: "upgrade", id: string, level: number }
	-- Puts an upgrade on sale, up to this level or all of them. Until then its first level is all there is.
	| { kind: "track", id: string, level: number? }
	| { kind: "codexLuck" }
	-- Opens the next layer.
	| { kind: "breakthrough", layer: number }

export type Goal = { kind: "sell", item: string, count: number } | { kind: "sellTag", tag: string, count: number }

export type Quest = {
	goal: Goal,
	unlocks: { Unlock },
}

local function sell(item: string, count: number, ...: Unlock): Quest
	return { goal = { kind = "sell", item = item, count = count }, unlocks = { ... } }
end

local function sellTag(tag: string, count: number, ...: Unlock): Quest
	return { goal = { kind = "sellTag", tag = tag, count = count }, unlocks = { ... } }
end

-- Quests[layer] is that layer's, in the order they are done. Any variant counts.
local Quests: { { Quest } } = {
	{
		sell("sunstone_ore", 5, { kind = "building", id = "drill" }, { kind = "building", id = "belt" }),
		sell("sunstone_ore", 20, { kind = "building", id = "forge" }),
		sell("sunstone_bar", 30, { kind = "track", id = "pickaxe_power" }),
		sell("sunstone_bar", 60, { kind = "track", id = "core_boost" }),
		sell(
			"sunstone_bar",
			120,
			{ kind = "building", id = "bridge" },
			{ kind = "upgrade", id = "bigger_bag", level = 2 }
		),
		sell("sunstone_bar", 200, { kind = "tier", id = "drill", tier = 2 }),
		sell("sunstone_bar", 300, { kind = "breakthrough", layer = 2 }),
	},
	{
		sell("sporeglass_ore", 40, { kind = "building", id = "splitter" }),
		sell("glowglass", 100, { kind = "building", id = "cracker" }),
		sellTag("gem", 12, { kind = "tier", id = "forge", tier = 2 }),
		sell("glowglass", 300, { kind = "building", id = "cash_portal" }),
		sellTag("gem", 40, { kind = "codexLuck" }, { kind = "track", id = "belt_speed", level = 2 }),
		sell("glowglass", 1_000, { kind = "tier", id = "cracker", tier = 2 }),
		sell("glowglass", 1_300, { kind = "breakthrough", layer = 3 }),
	},
	{
		sell("prism_ore", 60, { kind = "building", id = "lift" }),
		sell("prism_lens", 200, { kind = "building", id = "assembler" }),
		sell("sun_prism", 45, { kind = "tier", id = "assembler", tier = 2 }),
		sell("glow_lantern", 140, { kind = "tier", id = "drill", tier = 3 }),
		sell("sun_prism", 180, { kind = "tier", id = "forge", tier = 3 }),
		sell("glow_lantern", 500, { kind = "track", id = "belt_speed", level = 3 }),
		sell("glow_lantern", 1_200, { kind = "breakthrough", layer = 4 }),
	},
}

return Quests
