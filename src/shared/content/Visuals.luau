--!strict
-- What the factory looks like: which model stands for each id in the content, and the colours added in code. Plain data,
-- with colours as "#rrggbb".

export type Building = {
	-- Nothing to show for it yet: a box in this colour stands in.
	model: string?,
	box: string?,
	-- It borrows another's model, or a box, until it has its own.
	placeholder: boolean?,
	-- Multiplies the model's own colours.
	tint: string?,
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
	-- It borrows another's model until it has its own.
	placeholder: boolean?,
	-- The colour of its sparks.
	color: string,
	-- For a model that comes in many colours.
	tint: string?,
	-- Fades between `tint` and this.
	tint2: string?,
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
		sorter = { model = "splitter", tint = "#ffa6f4", placeholder = true },
		generator = { box = "#ff5a3c", placeholder = true },
		tube_in = { model = "bridge", tint = "#7ee8ff", placeholder = true },
		tube_out = { model = "bridge", tint = "#ffd27e", placeholder = true },
	} :: { [string]: Building },

	core = "core_intake",
	liftPad = "player_pad",

	-- By the ore that comes out. Layers 4 to 6 borrow from the layers above until they have their own.
	nodes = {
		sunstone_ore = "node_sunstone",
		sporeglass_ore = "node_glowspore",
		geode = "node_geode",
		prism_ore = "node_prism",
		ember_ore = "node_sunstone",
		voltite_ore = "node_prism",
		stardust = "node_prism",
	} :: { [string]: string },
	-- Placeholders: colours over the borrowed node models until layers 4 to 6 have their own. A mixed vein's glowing
	-- parts take the colour of the rarest thing in its cycle.
	nodeTints = {
		ember_ore = "#ff5a1f",
		voltite_ore = "#ffe14d",
		stardust = "#ff6ef0",
	} :: { [string]: string },

	-- Cargo Tubes: the colour of each channel, from 1. A Launcher's ring and a Catcher's ring take their channel's.
	channels = { "#ff4757", "#ff8a1f", "#ffd23d", "#43e56b", "#4de8ff", "#3d8bff", "#a259ff", "#ff5fb8" },
	-- A Generator's glow while it burns fuel, and while it has none.
	generator = { fuelled = "#ffb020", empty = "#4a3a5e" },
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
		ember_ore = { model = "item_sunstone_ore", tint = "#ff7a4d", color = "#ff5a1f", placeholder = true },
		ember_ingot = { model = "item_sunstone_bar", tint = "#ff6a4d", color = "#ff4a1f", placeholder = true },
		magma_cell = { model = "item_gem_round", tint = "#ff8a1f", color = "#ff8a1f", placeholder = true },
		heat_engine = { model = "item_solar_crown", tint = "#ff7a5c", color = "#ff5a3c", placeholder = true },
		voltite_ore = { model = "item_prism_ore", tint = "#fff04d", color = "#ffe14d", placeholder = true },
		bolt_crystal = { model = "item_gem_emerald", tint = "#6a7dff", color = "#8f9dff", placeholder = true },
		volt_coil = { model = "item_prism_lens", tint = "#fff04d", color = "#ffe14d", placeholder = true },
		storm_battery = { model = "item_prism_lantern", tint = "#b08aff", color = "#b08aff", placeholder = true },
		stardust = { model = "item_prism_ore", tint = "#e9a6ff", color = "#e9a6ff", placeholder = true },
		starsteel = { model = "item_sunstone_bar", tint = "#b8fff0", color = "#8dffe6", placeholder = true },
		pocket_star = { model = "item_solar_crown", tint = "#ff8af4", color = "#ff6ef0", placeholder = true },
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
