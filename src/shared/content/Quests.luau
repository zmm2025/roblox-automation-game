--!strict

export type Unlock =
	{ kind: "building", id: string }
	| { kind: "tier", id: string, tier: number }
	| { kind: "upgrade", id: string, level: number }
	| { kind: "codexLuck" }
	-- Opens the next layer.
	| { kind: "breakthrough", layer: number }

export type Goal = { kind: "sell", item: string, count: number } | { kind: "sellTag", tag: string, count: number }

export type Quest = {
	goal: Goal,
	unlocks: { Unlock },
}

-- Quests[layer] is that layer's, in the order they are done. Any variant counts.
local Quests: { { Quest } } = {
	{
		{
			goal = { kind = "sell", item = "sunstone_ore", count = 5 },
			unlocks = { { kind = "building", id = "drill" }, { kind = "building", id = "belt" } },
		},
		{
			goal = { kind = "sell", item = "sunstone_ore", count = 40 },
			unlocks = { { kind = "building", id = "forge" } },
		},
		{
			goal = { kind = "sell", item = "sunstone_bar", count = 100 },
			unlocks = { { kind = "building", id = "bridge" }, { kind = "upgrade", id = "bigger_bag", level = 2 } },
		},
		{
			goal = { kind = "sell", item = "sunstone_bar", count = 300 },
			unlocks = { { kind = "breakthrough", layer = 2 } },
		},
	},
	{
		{
			goal = { kind = "sell", item = "sporeglass_ore", count = 40 },
			unlocks = { { kind = "building", id = "splitter" } },
		},
		{
			goal = { kind = "sell", item = "glowglass", count = 150 },
			unlocks = { { kind = "building", id = "cracker" } },
		},
		{
			goal = { kind = "sellTag", tag = "gem", count = 20 },
			unlocks = { { kind = "tier", id = "drill", tier = 2 } },
		},
		{
			goal = { kind = "sell", item = "glowglass", count = 950 },
			unlocks = { { kind = "building", id = "cash_portal" }, { kind = "codexLuck" } },
		},
		{
			goal = { kind = "sell", item = "glowglass", count = 900 },
			unlocks = { { kind = "breakthrough", layer = 3 } },
		},
	},
	{
		{
			goal = { kind = "sell", item = "prism_ore", count = 100 },
			unlocks = { { kind = "building", id = "lift" } },
		},
		{
			goal = { kind = "sell", item = "prism_lens", count = 400 },
			unlocks = { { kind = "building", id = "assembler" } },
		},
		{
			goal = { kind = "sell", item = "sun_prism", count = 80 },
			unlocks = { { kind = "tier", id = "forge", tier = 2 } },
		},
		{
			goal = { kind = "sell", item = "glow_lantern", count = 350 },
			unlocks = { { kind = "tier", id = "belt", tier = 2 } },
		},
		{
			goal = { kind = "sell", item = "glow_lantern", count = 700 },
			unlocks = { { kind = "breakthrough", layer = 4 } },
		},
	},
}

return Quests
