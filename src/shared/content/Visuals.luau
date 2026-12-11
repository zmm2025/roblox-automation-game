--!strict
-- What the factory looks like: which model stands for each id in the content, and the colours added in code. Plain data,
-- with colours as "#rrggbb".

export type Building = {
	model: string,
	-- How fast its moving part turns, in radians per second.
	spin: number?,
	-- Belts that turn: to the left or right as seen going along the belt.
	left: string?,
	right: string?,
	-- Lifts: the pieces between the two ends, and the end that items come up out of.
	segment: string?,
	top: string?,
}

export type Item = {
	model: string,
	-- The colour of its sparks.
	color: string,
	-- For a model that comes in many colours.
	tint: string?,
	-- Fades between `tint` and this.
	tint2: string?,
	-- How bright its glowing parts are, out of 1. Left out, glowBrightness, as the models have them.
	glow: number?,
	-- A light it gives off, this many studs across.
	light: number?,
}

export type Variant = {
	color: string,
	-- Colours for the item's parts. Left out, they keep their own.
	body: string?,
	glow: string?,
	-- Cycles through every hue instead.
	rainbow: boolean?,
	-- The bubble around the item, and the beam of light over it, in studs.
	bubble: number,
	beam: number,
	sparkles: number,
	light: number?,
	trail: boolean?,
	-- Sparks when it sells.
	burst: number,
}

export type Quality = {
	-- The most items drawn at once.
	items: number,
	-- The most belts that run. The rest stand still.
	belts: number,
	-- Bursts of sparks per second.
	bursts: number,
}

local Visuals = {
	-- Neon looks brighter than its colour. The same as GLOW_BRIGHTNESS in scripts/assets/generate.mjs.
	glowBrightness = 0.6,

	buildings = {
		-- belt_corner_left is the one that turns right. Its name is the side of the cell that isn't in use.
		belt = { model = "belt_straight", left = "belt_corner", right = "belt_corner_left" },
		bridge = { model = "bridge" },
		splitter = { model = "splitter" },
		drill = { model = "drill", spin = 7 },
		forge = { model = "forge", spin = 9 },
		cracker = { model = "cracker" },
		assembler = { model = "crafter", spin = 2.6 },
		cash_portal = { model = "cash_portal", spin = 1.4 },
		lift = { model = "lift_base", segment = "lift_segment", top = "lift_top" },
		-- Its lens takes the colour of the item it picks out. See sorterNone and sorterAnyVariant.
		sorter = { model = "sorter" },
		-- Its flywheel turns and its core glows while it has fuel.
		generator = { model = "generator", spin = 5 },
		-- Their rings take the colour of their channel. See channels.
		tube_in = { model = "tube_in" },
		tube_out = { model = "tube_out" },
	} :: { [string]: Building },

	-- A sorter's lens: dim when it picks out nothing, and a clear white light, this see-through, when it picks out
	-- anything rare. It glows in an item's colour when it picks out that item.
	sorterNone = "#3a3550",
	sorterAnyVariant = "#f4fbff",
	sorterClear = 0.15,
	-- The cargo tubes' channels, numbered from 1, in the order of Strings.channels.
	channels = { "#ff3b4e", "#ff8a1f", "#ffe14d", "#43e56b", "#4de8ff", "#3d6bff", "#a259ff", "#ff4df0" },

	core = "core_intake",
	liftPad = "player_pad",

	-- By the ore that comes out. The Storm Vault's veins give Bolt Crystals too, and show both.
	nodes = {
		sunstone_ore = "node_sunstone",
		sporeglass_ore = "node_glowspore",
		geode = "node_geode",
		prism_ore = "node_prism",
		ember_ore = "node_emberstone",
		voltite_ore = "node_storm_vein",
		stardust = "node_stardust",
	} :: { [string]: string },

	-- The ring that runs across a floor when its power reaches the most.
	surge = "#ffe14d",
	-- Hyper Veins, and the floors they overcharge.
	hyperVein = "#ff3df2",
	overcharge = "#3dfaff",
	-- The server's events.
	events = {
		goldRush = "#ffd23d",
		overdrive = "#4dfff0",
		meteorShower = "#ff7a2e",
		giantGeode = "#ff6fc8",
		-- A meteor's rock, and the glow in its cracks.
		meteorRock = "#4a3350",
		meteorGlow = "#ff9a2e",
	},

	items = {
		sunstone_ore = { model = "item_sunstone_ore", color = "#ffb02e" },
		sunstone_bar = { model = "item_sunstone_bar", color = "#ffd23d" },
		sporeglass_ore = { model = "item_glowspore_ore", color = "#24dc8d" },
		glowglass = { model = "item_glowglass", color = "#5bffb0" },
		geode = { model = "item_geode", color = "#5bffb0" },
		prism_ore = { model = "item_prism_ore", color = "#4de8ff" },
		prism_lens = { model = "item_prism_lens", color = "#4de8ff" },
		sun_prism = { model = "item_solar_crown", color = "#ffd23d" },
		glow_lantern = { model = "item_prism_lantern", color = "#4de8ff" },
		ember_ore = { model = "item_ember_ore", color = "#ff5a1f" },
		ember_ingot = { model = "item_ember_ingot", color = "#ff4a1f" },
		magma_cell = { model = "item_magma_cell", color = "#ff8a1f" },
		heat_engine = { model = "item_heat_engine", color = "#ff5a3c" },
		voltite_ore = { model = "item_voltite_ore", color = "#ffe14d" },
		bolt_crystal = { model = "item_bolt_crystal", color = "#8f9dff" },
		volt_coil = { model = "item_volt_coil", color = "#ffe14d" },
		storm_battery = { model = "item_storm_battery", color = "#b08aff" },
		stardust = { model = "item_stardust", color = "#e9a6ff" },
		starsteel = { model = "item_starsteel", color = "#8dffe6" },
		-- The finale's item, so it shines brightest of all.
		pocket_star = { model = "item_pocket_star", color = "#ff6ef0", glow = 0.75, light = 10 },
		gem_common = { model = "item_gem_round", tint = "#e9f1ff", color = "#e9f1ff" },
		gem_uncommon = { model = "item_gem_emerald", tint = "#3ddc84", color = "#3ddc84" },
		gem_rare = { model = "item_gem_round", tint = "#3d8bff", color = "#3d8bff" },
		gem_epic = { model = "item_gem_emerald", tint = "#a259ff", color = "#a259ff" },
		gem_legendary = { model = "item_gem_round", tint = "#ffd23d", color = "#ffd23d" },
		gem_mythic = { model = "item_gem_emerald", tint = "#ff3b4e", color = "#ff3b4e" },
		gem_secret = { model = "item_gem_heart", tint = "#ff4df0", tint2 = "#3de0ff", color = "#ff4df0" },
	} :: { [string]: Item },

	-- Every variant but the plain one.
	variants = {
		shiny = { color = "#ffffff", bubble = 2.4, beam = 5, sparkles = 10, burst = 14 },
		golden = {
			color = "#ffc93d",
			body = "#ffb300",
			glow = "#ffd23d",
			bubble = 2.6,
			beam = 8,
			sparkles = 16,
			light = 9,
			burst = 26,
		},
		prismatic = {
			color = "#ff4df0",
			rainbow = true,
			bubble = 2.8,
			beam = 12,
			sparkles = 20,
			trail = true,
			burst = 40,
		},
		voidheart = {
			color = "#ff1fb4",
			body = "#1c0838",
			glow = "#3a0a6e",
			bubble = 3.2,
			beam = 16,
			sparkles = 26,
			trail = true,
			burst = 60,
		},
	} :: { [string]: Variant },

	-- The arrows that run along a belt, by its Mk, and the trim on anything better than Mk 1.
	tierColors = { "#ffd23d", "#3de0ff", "#ff4df0" },
	-- The belt surface, where the running arrows cover the modelled one.
	beltDeck = "#3a3358",
	-- What floats over a machine that can't put down what it made.
	blocked = "#ffb020",

	-- From the lowest to the highest.
	quality = {
		{ items = 150, belts = 60, bursts = 4 },
		{ items = 400, belts = 130, bursts = 8 },
		{ items = 900, belts = 260, bursts = 14 },
	} :: { Quality },
}

return Visuals
