--!strict
-- What the factory looks like: which model stands for each id in the content, and the colours added in code. Plain data,
-- with colours as "#rrggbb".

export type Building = {
	model: string,
	hardware: { [number]: string }?,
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
		drill = { model = "drill_rollers", hardware = { [2] = "drill_level_2", [3] = "drill_level_3" }, spin = 7 },
		forge = { model = "forge_rollers", hardware = { [2] = "forge_level_2", [3] = "forge_level_3" }, spin = 9 },
		cracker = { model = "cracker_rollers", hardware = { [2] = "cracker_level_2", [3] = "cracker_level_3" } },
		assembler = {
			model = "crafter_rollers",
			hardware = { [2] = "crafter_level_2", [3] = "crafter_level_3" },
			spin = 2.6,
		},
		cash_portal = { model = "cash_portal_rollers", spin = 1.4 },
		lift = { model = "lift_base", segment = "lift_segment", top = "lift_top" },
		-- Its lens takes the colour of the item it picks out. See sorterNone and sorterAnyVariant.
		sorter = { model = "sorter" },
		-- Its flywheel turns and its core glows while it has fuel.
		generator = {
			model = "generator_rollers",
			hardware = { [2] = "generator_level_2", [3] = "generator_level_3" },
			spin = 5,
		},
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

	core = "core_intake_rollers",
	liftPad = "player_pad",
	guidePointer = "guide_pointer",
	-- How much of its paint's brightness the guide's arrow in the world keeps, as Neon looks brighter than its colour.
	guidePointerLight = 0.55,
	titleConveyor = "title_conveyor",
	titleCleat = "title_cleat",

	-- By the ore that comes out. The Storm Vault's veins give Bolt Crystals too, and show both.
	nodes = {
		sunstone_ore = "node_sunstone",
		sporeglass_ore = "node_mint_caps",
		geode = "node_crystal_hollow",
		prism_ore = "node_prism",
		ember_ore = "node_emberstone",
		voltite_ore = "node_storm_vein",
		stardust = "node_stardust",
	} :: { [string]: string },
	-- So that a layer's nodes don't all look alike, each is turned a quarter turn at a time plus up to `nodeJitter`
	-- radians either way, and sized from `nodeScale[1]` to `nodeScale[2]` (but Geode rocks keep their size, for their
	-- cracks), the same for everyone.
	nodeJitter = 0.25,
	nodeScale = { 0.88, 1.1 },
	-- What each layer adds round its nodes on the player's own plot, by layer, so they have a shape of their own on each:
	-- `count` of `model` at `scale`, `out` studs from the node's middle and `up` over the floor; `vent` lays a pool of
	-- the ore's glow under it. A Drill on the node covers all but floating ones.
	nodeDress = {
		{ model = "sunstone_cluster_s", count = 2, scale = 0.6, out = 3.2, up = 0 },
		{ model = "glowcap_s", count = 3, scale = 0.5, out = 3.4, up = 0 },
		{ model = "prism_spire_s", count = 2, scale = 1, out = 3, up = 0 },
		{ model = "basalt_columns", count = 1, scale = 0.24, out = 3.2, up = 0, vent = true },
		{ model = "storm_rod_s", count = 2, scale = 0.6, out = 3.3, up = 0 },
		{ model = "star_shards_s", count = 2, scale = 0.55, out = 2.4, up = 9.6 },
	} :: { { model: string, count: number, scale: number, out: number, up: number, vent: boolean? } },

	-- The ring that runs across a floor when its power reaches the most.
	surge = "#ffe14d",
	-- Hyper Veins, and the floors they overcharge.
	hyperVein = "#ff3df2",
	overcharge = "#3dfaff",

	-- The Star Beacon, stacked from three models: the base, one segment for each tier, and the crown with the star on
	-- top. Their heights as modelled, and the segment's width, in studs. Each piece's Tint takes the tier's colour. See
	-- BeaconStack, which also widens the crown upwards by its width ^ crownLift.
	beacon = {
		base = "beacon_base",
		segment = "beacon_segment",
		crown = "beacon_star",
		baseStuds = 7,
		segmentStuds = 16,
		crownStuds = 16.5,
		segmentWidthStuds = 10.96,
		crownLift = 0.5,
		-- How far in from the plot's back edge it stands on the Top Level, in studs.
		backStuds = 30,
		-- How fast the star turns, in radians per second, and how long the shards take to bob up and back.
		starSpin = 0.8,
		bobSeconds = 2.6,
		-- How far its light reaches at the first tier, and how much further at each tier after it. It stays near the
		-- star, so that it doesn't wash the tower out.
		lightStuds = 18,
		lightStep = 2,
		-- What the star's own pale gold is multiplied by, so it stays a deep yellow in the sun, and its light's colour.
		starColor = "#ffd64a",
		-- Sparkles a second around the star.
		sparkles = 8,
		-- How much brighter the Tint is than the tier's colour, as its greys darken it.
		tintBrightness = 1.25,
		-- How bright the segments' windows are, out of 1, as Neon blooms more the wider it is. The star's glow keeps
		-- glowBrightness.
		windowBrightness = 0.5,
		-- How long a rainbow tier takes to go through every hue, and how strong its colours are.
		rainbowSeconds = 8,
		rainbowSaturation = 0.8,
	},

	-- The Core Drill grows with each Recore, up to `most` of them: its crown is drawn `crownScales` times as big for
	-- 0, 1, 2 and so on Recores, a halo of light rings it, and its glowing parts take the colour for the number of
	-- Recores. The biggest, halo and all, stays on the Top Level's deck, clear of its edge over the shaft.
	coreRecore = {
		crownScales = { 1, 1.12, 1.22, 1.31, 1.39, 1.46 },
		most = 5,
		glows = { "#5bffb0", "#4de8ff", "#b08aff", "#ff4df0", "#ffd23d" },
		-- The collar of light: how far across, as a share of the crown's width, and how far up the crown it sits, in
		-- studs as modelled: the middle of its widest ring.
		halo = 1.15,
		haloUp = 5.15,
	},

	-- What floats over a Sorter: the icon of the item it picks out. Always while building, and otherwise within this many
	-- studs of the player. How big it is, in studs.
	sorterTag = { nearStuds = 20, buildStuds = 140, studs = 2 },
	-- What floats over a Generator that has run out of fuel: the icon of the first fuel, pulsing. How big it is, in studs.
	needsFuel = { icon = "magma_cell", studs = 2.2, color = "#ff8a1f" },
	-- The server's events.
	events = {
		goldRush = "#ffd23d",
		overdrive = "#4dfff0",
		meteorShower = "#ff7a2e",
		giantGeode = "#ff6fc8",
		-- The glow in a meteor's cracks, for its sparks.
		meteorGlow = "#ff9a2e",
		-- The stage's band while no event is running.
		stageIdle = "#8f7bd6",
	},

	-- The events' models. A meteor comes down as `falling`, lands as the first of its `stages` and breaks down through
	-- the others as it's mined, a new one at each equal share of its hits (see Strikes.geodeStage). A new player's own
	-- starts at `miniStage`. Their shards take the colour of their ore. A landed one's first stage is `across` times as
	-- wide as the space its hits count in.
	meteors = {
		falling = "meteor_falling",
		stages = { "meteor_l", "meteor_m", "meteor_s" },
		miniStage = 2,
		across = 1.15,
		-- How bright the glowing seam is, out of 1, so it shows on the darker floors.
		seam = 0.95,
		-- How far its light reaches, as a share of its size, and how bright it is.
		lightAcross = 2.2,
		light = 2.5,
		-- The soft glow on the ground under a landed one, which fades out to nothing at its edge: how wide, as a share of
		-- its size, how far faded at rest and how much more at the dim of its pulse (0 as bright as it gets, 1 gone), how
		-- see-through its middle and outer circles are at their brightest (stronger than the game's other ground glows, as
		-- the rock covers the middle), and its colour on each layer's floor, chosen to stand out against it.
		ring = {
			across = 2.6,
			strong = 0.74,
			faint = 0.95,
			fade = 0,
			pulse = 0.25,
			colors = { "#ff9a2e", "#ff9a2e", "#ffb02e", "#3dfaff", "#ff9a2e", "#ffd23d" },
		},
	},
	-- The Giant Geode's stages, one after another as its meter fills. See Strikes.geodeStage.
	giantGeode = { "giant_geode_1", "giant_geode_2", "giant_geode_3" },
	-- The stage on the Top Level that the Giant Geode stands on, and the height of its deck, in studs.
	eventStage = { model = "event_stage", deckStuds = 0.72 },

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

	-- Machine badges and upgrade sparks match the fitted trim. Belt arrows keep their own colours.
	tierColors = { "#ffd23d", "#3de0ff", "#ffc53d" },
	beltColors = { "#ffd23d", "#3de0ff", "#ff4df0" },
	-- The belt surface, where the running arrows cover the modelled one.
	beltDeck = "#3a3358",

	-- The inserts in the roller cowls, also used on placement ghosts.
	openings = {
		hopper = "hopper_light",
		outfeed = "outfeed_light",
		shutter = "outfeed_shutter",
		take = "#3d9bff",
		give = "#ffb224",
		quiet = "#264a86",
		lit = "#7cc6ff",
	},
	-- What floats over a machine that can't put down what it made.
	blocked = "#ffb020",
	-- The ring round the badge over a stopped drill or machine, by why it stopped. Needing an item uses the item's colour.
	stalls = {
		notConnected = "#ff4d5e",
		outputBlocked = "#ffb020",
		noInput = "#4f7dff",
		wrongItem = "#ff4d5e",
		-- Paused by the player: not a fault, so not the amber of a jam.
		paused = "#b07cff",
	},
	-- The pulsing ring on the first cell where a line stops.
	lineBreak = "#ff4d5e",

	-- From the lowest to the highest.
	quality = {
		{ items = 150, belts = 60, bursts = 4 },
		{ items = 400, belts = 130, bursts = 8 },
		{ items = 900, belts = 260, bursts = 14 },
	} :: { Quality },
}

return Visuals
