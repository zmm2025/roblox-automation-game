--!strict

-- Words that go by what the player is using: `keyboard`, `touch` and `gamepad`, and `prompt` for the rest and for when
-- none of its buttons works. See input/Hints.
type Line = { prompt: string, keyboard: string?, touch: string?, gamepad: string? }

return {
	game = {
		title = "Deepbelt",
		shortDescription = "Build a glowing underground belt factory and smash through new layers",
	},

	-- The title on joining, and the arrival at the player's plot.
	opening = {
		tagline = "How deep can your factory go?",
		play = "Play",
		loading = "Loading...",
		-- Over the player as the camera lands behind them.
		yourMine = "This is your mine",
	},

	layers = {
		[1] = {
			name = "Sunstone Caves",
			subtitle = "Gold caves full of fresh ore",
		},
		[2] = {
			name = "Glowcap Hollow",
			subtitle = "Neon mushrooms and hidden Geodes",
		},
		[3] = {
			name = "Prism Rift",
			subtitle = "Blazing crystals and two-part recipes",
		},
		[4] = {
			name = "Magma Falls",
			subtitle = "Lava rivers that power your factory",
		},
		[5] = {
			name = "Storm Vault",
			subtitle = "Crackling lightning and Bolt Crystals",
		},
		[6] = {
			name = "Star Core",
			subtitle = "The glowing heart of the world",
		},
	},

	items = {
		sunstone_ore = {
			name = "Sunstone",
			desc = "Golden ore fresh from the rock",
		},
		sunstone_bar = {
			name = "Sun Bar",
			desc = "Melted Sunstone, worth more cash",
		},
		sporeglass_ore = {
			name = "Glowspore",
			desc = "Neon ore from giant mushrooms",
		},
		glowglass = {
			name = "Glowglass",
			desc = "Neon glass that shines bright",
		},
		geode = {
			name = "Geode",
			desc = "Crack it for a random Gem",
		},
		gem_common = {
			name = "Quartz",
			desc = "A silver crystal from Geodes",
		},
		gem_uncommon = {
			name = "Jade",
			desc = "A bright mint-green stone",
		},
		gem_rare = {
			name = "Sapphire",
			desc = "A deep blue, sparkling gem",
		},
		gem_epic = {
			name = "Amethyst",
			desc = "A bold purple crystal",
		},
		gem_legendary = {
			name = "Diamond",
			desc = "A golden gem worth huge cash",
		},
		gem_mythic = {
			name = "Ruby",
			desc = "A blazing red jewel",
		},
		gem_secret = {
			name = "Opal",
			desc = "The rarest rainbow gem",
		},
		prism_ore = {
			name = "Prism Ore",
			desc = "Crystal chunks full of color",
		},
		prism_lens = {
			name = "Prism Crystal",
			desc = "Splits light into rainbows",
		},
		sun_prism = {
			name = "Solar Crown",
			desc = "A golden crown of prism light",
		},
		glow_lantern = {
			name = "Prism Lantern",
			desc = "A dazzling neon lamp",
		},
		ember_ore = {
			name = "Emberstone",
			desc = "Sizzling lava rock that glows orange",
		},
		ember_ingot = {
			name = "Ember Ingot",
			desc = "A red-hot bar of magma",
		},
		magma_cell = {
			name = "Magma Cell",
			desc = "Lava fuel for Generators",
		},
		heat_engine = {
			name = "Blaze Engine",
			desc = "A roaring engine worth top cash",
		},
		voltite_ore = {
			name = "Voltite",
			desc = "Zappy yellow ore that hums",
		},
		bolt_crystal = {
			name = "Bolt Crystal",
			desc = "Fuels Generators and boosted recipes",
		},
		volt_coil = {
			name = "Volt Coil",
			desc = "A glowing ring of electricity",
		},
		storm_battery = {
			name = "Storm Battery",
			desc = "Trapped lightning worth huge cash",
		},
		stardust = {
			name = "Stardust",
			desc = "Shimmering dust from the stars",
		},
		starsteel = {
			name = "Starsteel",
			desc = "A bar of forged starlight",
		},
		pocket_star = {
			name = "Pocket Star",
			desc = "A tiny sun you made yourself",
		},
	},

	tags = {
		gem = "Gem",
		ore = "Ore",
	},

	variants = {
		shiny = {
			name = "Shiny",
			banner = "Shiny find! 10x cash!",
		},
		golden = {
			name = "Golden",
			banner = "Golden find! 50x cash!",
		},
		prismatic = {
			name = "Prismatic",
			banner = "PRISMATIC! 500x cash!",
		},
		voidheart = {
			name = "Cosmic",
			banner = "COSMIC! 5,000x cash!",
		},
	},

	rarities = {
		common = "Common",
		uncommon = "Uncommon",
		rare = "Rare",
		epic = "Epic",
		legendary = "Legendary",
		mythic = "Mythic",
		secret = "Secret",
	},

	buildings = {
		belt = {
			name = "Belt",
			desc = "Carries items the way it points",
		},
		drill = {
			name = "Drill",
			desc = "Mines an ore rock nonstop",
		},
		forge = {
			name = "Forge",
			desc = "Melts ore into pricier items",
		},
		bridge = {
			name = "Bridge",
			desc = "Carries one Belt over another",
		},
		splitter = {
			name = "Splitter",
			desc = "Splits a Belt into two or three",
		},
		cracker = {
			name = "Geode Cracker",
			desc = "Cracks Geodes into random Gems",
		},
		cash_portal = {
			name = "Cash Portal",
			desc = "Sells any item on the spot",
		},
		lift = {
			name = "Item Lift",
			desc = "Sends items to the next layer",
		},
		assembler = {
			name = "Crafter",
			desc = "Crafts two items into one",
		},
		generator = {
			name = "Generator",
			desc = "Burns Magma Cells or Bolt Crystals to speed up your whole factory",
		},
		sorter = {
			name = "Sorter",
			desc = "One item goes straight, the rest turn",
		},
		tube_in = {
			name = "Tube Launcher",
			desc = "Shoots items to a matching-color Tube Catcher on any layer",
		},
		tube_out = {
			name = "Tube Catcher",
			desc = "Catches items from matching-color Tube Launchers",
		},
		core = {
			name = "Core Drill",
			desc = "Buys your items and smashes into deeper layers",
		},
	},

	-- A tube's channel.
	channels = { "Red", "Orange", "Yellow", "Green", "Cyan", "Blue", "Purple", "Pink" },

	tiers = {
		[1] = "Level 1",
		[2] = "Level 2",
		[3] = "Level 3",
		-- Where there's little room, such as the badge over a building.
		short = { "Lv 1", "Lv 2", "Lv 3" },
		upgradeSlam = "{tier}!",
		-- A building with its Level: "Drill Level 2".
		named = "{name} {tier}",
	},

	orders = {
		-- In the card's heading: which of the layer's quests this is. Tapping it opens the quest list.
		count = "Quest {count}/{total}",
		countTip = "See the quests",
		-- The layer's quests are all claimed and the next layer needs a Recore first: the card says so, with a button.
		recoreTitle = "Recore to reach Layer {layer}",
		-- After the finale, while a Recore still raises the Star Beacon, and once it can't go higher.
		recoreBeacon = "Recore to raise your Star Beacon",
		recoreShards = "Recore for more Core Shards",
		recoreButton = "Recore",
		recoreTip = "Open Recore",
		sell = "Sell {count}x {item}",
		-- Only what a belt brings counts, not what the player carries.
		sellBelt = "Sell {count}x {item} from a Drill",
		sellTag = "Sell {count}x any {tag}",
		-- So many of a building on the plot, such as "4 Drills", and at a Level.
		have = "Run {what}",
		haveTier = "Upgrade {what} to {tier}",
		-- A number of a building, for the {what} above: "4 Drills".
		counted = "{count} {what}",
		complete = "Quest done!",
		reward = "Unlocks {item}",
		-- When a quest unlocks two things, and when it unlocks more. Never "+1" for the rest, which reads as a bonus.
		rewardBoth = "Unlocks {first} and {second}",
		rewardMore = "Unlocks {first}, {second} & more",
		-- The same on a phone, where that is too long for the card.
		rewardPair = "{first} and {second}",
		rewardFirst = "{first} & more",
		-- What was done, on the card while a quest waits to be claimed.
		done = {
			sell = "Sold {count}x {item}",
			sellBelt = "Sold {count}x {item} from a Drill",
			sellTag = "Sold {count}x any {tag}",
			have = "{what} running",
			haveTier = "{what} at {tier}",
		},
		-- More than one of a building, for "have" goals.
		plural = {
			belt = "Belts",
			drill = "Drills",
			forge = "Forges",
			bridge = "Bridges",
			splitter = "Splitters",
			cracker = "Geode Crackers",
			cash_portal = "Cash Portals",
			lift = "Item Lifts",
			assembler = "Crafters",
			generator = "Generators",
			sorter = "Sorters",
			tube_in = "Tube Launchers",
			tube_out = "Tube Catchers",
		},
		-- What the unlocks that aren't buildings or upgrades are called. Boosted recipes go by their id.
		rewards = {
			boost_sun_prism = "Double Solar Crowns",
			boost_volt_coil = "Double Volt Coils",
			boost_magma_cell = "Triple Magma Cells",
			boost_starsteel = "Double Starsteel",
			-- Geodes can hold Amethyst, Diamond, Ruby and Opal from then on.
			crack_geode_rare = "Rarer Gems",
			hyperVein = "Hyper Veins twice as often",
			recore = "Recore",
			finale = "Star Beacon",
			-- From then on, claiming what the Collection has found raises the chance of rare finds.
			codexLuck = "Luck from your Collection",
		},
		-- What a boosted recipe makes, more than one of it, for its tip after the count: "2x Solar Crowns!".
		made = {
			boost_sun_prism = "Solar Crowns",
			boost_volt_coil = "Volt Coils",
			boost_magma_cell = "Magma Cells",
			boost_starsteel = "Starsteel",
		},
		sparkReward = "Quest reward! +{count} Sparks",
		sparkRewardOne = "Quest reward! +{count} Spark",
		-- A quest whose target is met waits on the card for the player to claim it.
		met = "Quest done!",
		claim = "Claim!",
		claimTip = "Claim your reward",
		-- While building, the card is put away, so the notices say it.
		claimWhileBuilding = "Core Quest done! Claim your reward",
		-- Every quest on the layer is claimed. The card's button opens the next one when the player is ready.
		layerDone = "Layer {layer} done!",
		breakThrough = "Break through!",
		breakThroughTo = "Down to {name}",
		breakThroughTip = "Break through to {name}",
		unlockCard = {
			title = "New Unlock!",
			both = "{first} + {second}",
			more = "{first} + {second} & more",
			-- Several waiting their turn, on one card.
			many = "{count} new unlocks",
		},
		rush = {
			title = "Rush Quest",
			start = "Sell {count}x {item} in {time}",
			-- What it asks for when any of a kind will do.
			anyTag = "any {tag}",
			progress = "{count}/{target}",
			reward = "+{cash} and {sparks} Sparks",
			rewardOne = "+{cash} and 1 Spark",
			-- The Sparks beside their picture, on the card when it is won.
			sparksShort = "+{count}",
			-- What the card says for a few seconds when it ends, in place of what it asked for.
			won = "Rush Quest done!",
			missed = "Rush Quest missed",
			missedNote = "Out of time",
		},
	},

	-- One line each. `keyboard`, `touch` and `gamepad` are for players with those; the rest get `prompt`. The button to
	-- press goes in place of {key}.
	tutorial = {
		mine_ore = {
			prompt = "Mine the glowing Sunstone rock",
			keyboard = "Hold {key} to mine Sunstone",
			touch = "Hold the glowing Sunstone to mine",
			gamepad = "Hold {key} to mine Sunstone",
		},
		first_sale = {
			prompt = "Walk to the Core Drill to sell",
		},
		-- A step that needs a part in hand first: the step's own words, {step}, and the key or button that picks the part,
		-- such as "Place a Drill on a Sunstone rock [1]". From outside build mode, and in it.
		pick_step = {
			prompt = "{step}",
			keyboard = "{step} {key}",
			touch = "{step}: tap Build",
			gamepad = "{step} {key}",
		},
		pick_step_building = {
			prompt = "{step}",
			keyboard = "{step} {key}",
			touch = "{step}: tap the {part}",
			gamepad = "{step} {key}",
		},
		-- In build mode, for a part that has no slot on the Build bar: More has it.
		pick_step_more = {
			prompt = "{step}",
			keyboard = "{step} {key}",
			touch = "{step}: tap More",
			gamepad = "{step} {key}",
		},
		-- With the part in hand, for any step that has no line of its own on how to put it down: the step's own words, and
		-- the button that does it. By touch that is the round green one.
		place_step = {
			prompt = "{step}",
			touch = "{step} {key}",
			gamepad = "{step} {key}",
		},
		place_step_belt = {
			prompt = "{step}",
			touch = "{step}: drag",
			gamepad = "{step}: hold {key}",
		},
		-- For a step that is done with a button on the HUD, such as a layer's: a gamepad gets there from Select.
		press_step = {
			prompt = "{step}",
			gamepad = "{step} {key}",
		},
		place_drill = {
			prompt = "Place a Drill on a Sunstone rock",
			keyboard = "Click a Sunstone rock to place a Drill",
			touch = "Tap a Sunstone rock, then {key}",
			gamepad = "Aim at a Sunstone rock, press {key}",
		},
		draw_belt = {
			prompt = "Drag a Belt from the Drill to the Core Drill",
			keyboard = "Drag a Belt from the Drill to the Core Drill",
			touch = "Drag a Belt from the Drill to the Core Drill",
			gamepad = "Hold {key}, drag a Belt to the Core Drill",
		},
		place_forge = {
			prompt = "Place a Forge on the Belt",
		},
		-- Where the Drill has no Belt yet, or its Belt was taken up.
		place_forge_drill = {
			prompt = "Put a Forge by the Drill",
		},
		join_forge = {
			prompt = "Belt the Forge to the Core Drill",
		},
		-- A Forge that nothing goes into.
		feed_forge = {
			prompt = "Belt a Drill into the Forge",
		},
		save_drill = {
			prompt = "Mine more Sunstone to buy a Drill",
		},
		save_forge = {
			prompt = "Mine more to buy a Forge",
		},
		save_upgrade = {
			prompt = "Mine more to upgrade a {part}",
		},
		-- A machine the player paused holds the line up. The button to press is on its card, with a play sign.
		resume_part = {
			prompt = "{part} paused: press play",
			keyboard = "{part} paused: point, click play",
			touch = "{part} paused: tap it, then play",
			gamepad = "{part} paused: aim, press {key}",
		},
		-- In build mode, where a click or a tap does something else.
		resume_part_building = {
			prompt = "{part} paused: close Build",
			keyboard = "{part} paused: close Build {key}",
			touch = "{part} paused: tap Done",
			gamepad = "{part} paused: close Build {key}",
		},
		-- A machine is sent something it can't use, such as Sun Bars into a second Forge: what to take away. The machine
		-- itself says what it can't use (status.wrongItem).
		clash_part = {
			prompt = "Take this {part} off the line",
		},
		-- The same when taking anything away would stop something else that sells: only what is wrong, at that machine.
		stuck_part = {
			prompt = "{item} is stuck at this {part}",
		},
		-- A Drill, a Forge or a Belt that faces a rock, a wall or another machine, with no way on for a Belt. First Build
		-- mode, or a free hand.
		turn_part = {
			prompt = "Turn this {part} around",
			keyboard = "Turn this {part}: press {key}",
			touch = "Turn this {part}: tap Build",
			gamepad = "Turn this {part}: press {key}",
		},
		turn_part_tool = {
			prompt = "Turn this {part}: tap Move",
		},
		-- By touch it turns while it is being moved.
		turn_part_aim = {
			prompt = "Turn this {part} around",
			keyboard = "Point at this {part}, press {key}",
			touch = "Turn this {part}: tap it",
			gamepad = "Aim at this {part}, press {key}",
		},
		turn_part_carry = {
			prompt = "Turn it, then put it down",
			keyboard = "Press {key} to turn it, then click",
			touch = "Tap turn, then {key}",
			gamepad = "Press {key}, then put it down",
		},
		-- What gets a line going again, or built, on the later layers, where it is as the player made it. {item} is what
		-- goes in, or what comes out of a machine to place.
		place_drill_on = {
			prompt = "Place a Drill on a {item} rock",
		},
		place_machine = {
			prompt = "Place a {part} to make {item}",
		},
		place_cracker = {
			prompt = "Place a Geode Cracker to make Gems",
		},
		gem_cracker_drill = {
			prompt = "Put a Geode Cracker by the Drill",
		},
		place_here = {
			prompt = "Place a {part} here",
		},
		place_lift_up = {
			prompt = "Place an Item Lift to bring {item} up",
		},
		join_part = {
			prompt = "Belt the {part} to the Core Drill",
		},
		feed_part = {
			prompt = "Belt {item} into the {part}",
		},
		set_sorter = {
			prompt = "Set this Sorter to {item}",
		},
		set_tube = {
			prompt = "Set this {part} to Channel {channel}",
		},
		save_part = {
			prompt = "Mine more to buy: {part}",
		},
		wait_part = {
			prompt = "Save up to buy: {part}",
		},
		-- Something old on a Belt stops at a machine that can't use it: as the tip for a full Belt says it.
		clear_belt = {
			prompt = "Belt full? Use Clear",
			keyboard = "Belt full? Clear with {key}",
			touch = "Belt full? Tap Clear",
			gamepad = "Belt full? Clear with {key}",
		},
		clear_belt_build = {
			prompt = "Belt full? Build, then Clear",
			touch = "Belt full? Tap Build, then Clear",
			gamepad = "Belt full? Press {key}, then Clear",
		},
		clear_belt_aim = {
			prompt = "Clear this Belt",
			keyboard = "Click this Belt to clear it",
			touch = "Tap this Belt to clear it",
			gamepad = "Aim at this Belt, press {key}",
		},
		-- Once things sell by themselves: the last step of a quest that only needs time.
		watch = {
			prompt = "Watch it sell",
		},
		-- After a Recore, in place of building the same things by hand again. First from outside build mode, and then in it,
		-- where the Rebuild button is.
		rebuild_layer = {
			prompt = "Rebuild this layer: open Build",
			keyboard = "Rebuild this layer: open Build {key}",
			touch = "Rebuild this layer: tap Build",
			gamepad = "Rebuild this layer: open Build {key}",
		},
		rebuild_layer_building = {
			prompt = "Press Rebuild to get this layer back",
			touch = "Tap Rebuild to get this layer back",
			gamepad = "Press Rebuild to get this layer back {key}",
		},
		leave_build = {
			prompt = "Close Build to mine again",
			keyboard = "Press {key} to mine again",
			touch = "Tap Done to mine again",
			gamepad = "Press {key} to mine again",
		},
		-- {part} is the building a quest asks for at a Level.
		upgrade_part = {
			prompt = "Upgrade a {part}",
			keyboard = "Upgrade a {part} {key}",
			touch = "Upgrade a {part}: tap it",
			gamepad = "Upgrade a {part} {key}",
		},
		-- A quest asks for more of a building than there are.
		place_part = {
			prompt = "Place another {part}",
		},
		place_crafter = {
			prompt = "Place a Crafter to make {item}",
		},
		feed_crafter = {
			prompt = "Belt {inputs} into the Crafter",
		},
		place_lift = {
			prompt = "Place an Item Lift to bring {item} down",
		},
		place_generator = {
			prompt = "Place a Generator",
		},
		-- A quest for something an earlier layer makes. {layer} is that layer.
		go_floor = {
			prompt = "Go to Layer {layer} to make more",
		},
		-- In build mode where the layer buttons aren't, as on a phone: Done closes it first. {layer} is where to go.
		go_floor_building = {
			prompt = "Go to Layer {layer}: close Build",
			keyboard = "Go to Layer {layer}: close Build {key}",
			touch = "Go to Layer {layer}: tap Done",
			gamepad = "Go to Layer {layer}: close Build {key}",
		},
		go_home = {
			prompt = "Head back to your mine",
		},
		-- A quest to upgrade a building that is on another floor, such as the Generators. {layer} is where they are.
		go_part = {
			prompt = "Go to Layer {layer} to upgrade",
		},
		-- A quest for gems. Before the Geode Cracker is unlocked, by hand: what it's for, and how far along. {sold} and
		-- {goal} are the quest's.
		gem_by_hand = {
			prompt = "Hit a Geode 6 times for a Gem",
		},
		leave_build_geode = {
			prompt = "Close Build to mine a Geode",
			keyboard = "Press {key} to mine a Geode",
			touch = "Tap Done to mine a Geode",
			gamepad = "Press {key} to mine a Geode",
		},
		-- Once the Geode Cracker is unlocked: a Drill on a Geode rock, a Cracker on its belt, and a belt on to the Core.
		gem_drill = {
			prompt = "Place a Drill on a Geode rock",
		},
		gem_cracker = {
			prompt = "Place a Geode Cracker on the Belt",
		},
		gem_join = {
			prompt = "Belt the Geode Cracker to the Core Drill",
		},
		gem_save = {
			prompt = "Save up for a Geode Cracker",
		},
		gem_save_drill = {
			prompt = "Save up for a Drill",
		},
		geode_line = {
			prompt = "Belt the Drill into the Geode Cracker",
		},
		find_geodes = {
			prompt = "Go to Layer {layer} for Geodes",
		},
		sell_gems = {
			prompt = "Walk to the Core Drill to sell Gems",
		},
		-- A press on the quest card, for a line that stops somewhere.
		track_broken = {
			prompt = "This line stops here: fix it",
		},
		-- Said once, as a notice, the first time each comes up. {times} is what it sells for.
		first_shiny = {
			prompt = "Shiny find! Sells for {times}x",
		},
		first_vein = {
			prompt = "Hyper Vein! {hits} hits for {times}x speed",
		},
		geodes_whole = {
			prompt = "Drills dig whole Geodes. Crack them for Gems",
		},
	} :: { [string]: Line },

	hud = {
		cashPerSecond = "+{cash}/s",
		-- A chip that comes up when a line on the floor in sight has been stuck for a few seconds. Pressing it points at
		-- where the line breaks.
		stuckLine = {
			prompt = "Line stuck: find it",
			keyboard = "Line stuck: click to find",
			touch = "Line stuck: tap to find",
		} :: Line,
		-- Beside the guide's arrow at the edge of the screen, while the free rock it points at is out of view.
		rockThisWay = "Rock this way",
		-- A card for something new, said in one line in the notices instead while building: its title and its name.
		cardLine = "{title} {name}",
		buildButton = "Build",
		shop = "Shop",
		codex = "Collection",
		recore = "Recore",
		settings = "Settings",
		salePopup = "+{cash}",
		-- The red dot on a button: something is waiting, and past the most it counts to.
		badge = { alert = "!", more = "{count}+" },
		-- After a notice that has come up more than once: how many times.
		repeated = "×{count}",
		-- The bag beside the cash: what it holds, what it says when it can't hold more, and its tooltip.
		bag = {
			count = "{count}/{target}",
			full = "Bag full",
			tip = "Sell your bag at the Core Drill",
		},
		-- What was just earned, on a card in the notices that stays long enough to read: a title, and each amount on its
		-- own line.
		earned = {
			gemCash = "+{cash} from {count} Gems",
			sparks = "+{count} Sparks",
			spark = "+{count} Spark",
			event = "Event reward",
			geodeEscaped = "Giant Geode got away",
			-- What the player's part in an event earned them, apart from their factory's cash: in what it paid at its end,
			-- and on its chip while it runs.
			eventCash = "+{cash} from the {event}",
			eventTally = "+{cash}",
		},
		depthGauge = {
			label = "Layer {layer}",
			-- A layer with its name, {layer} being the label above: "Layer 1 · Sunstone Caves".
			named = "{layer} · {name}",
			-- On the meter under the shaft, when the layer's Core Quests are all done and the next layer waits for the player.
			questsDone = "Ready!",
			-- When they are all done but the next layer stays shut until a Recore.
			recoreNeeded = "Recore needed",
			-- The tooltip on the meter under the shaft, which opens the quest list.
			questsHint = "Finish {total} Core Quests to break through",
			recoreHint = "Recore to reach Layer {layer}",
			listHint = "See the quests",
			-- On a phone, the button that opens the panel of layers.
			layers = "Layers",
			layersTip = "Go to another layer",
			-- Tapping the next layer while it is ready breaks through.
			breakThroughTip = "Break through to {name}",
		},
		orderCard = {
			progress = "{count}/{target}",
			-- Tapping the card while the quest is on opens the Collection at how to make what it asks for.
			hint = "See the recipe",
		},
	},

	build = {
		-- When a line first gets a drill's items to the Core.
		connected = "Connected!",
		rotate = "Rotate",
		remove = "Remove",
		upgrade = "Upgrade",
		move = "Move",
		copy = "Copy",
		undo = "Undo",
		done = "Done",
		free = "Free",
		removeHint = "Pick what to remove",
		moveHint = "Pick a building to move",
		putDownHint = "Pick a new spot",
		upgradeHint = "Pick a building to upgrade",
		-- The Clear tool throws away the items on a whole run of belts; with Shift, on one belt.
		clear = "Clear",
		clearHint = "Pick a Belt to clear",
		-- The line over the build bar while a tool is on: the tool, and what to do with it. The tool's own key or button
		-- again puts the tool away, as do right-click, Esc and B.
		modeLine = "{tool}: {hint}",
		-- The Upgrade button on a building's card, and the tip over a building in the Upgrade tool.
		offer = {
			button = "Upgrade",
			-- Over a building in the Upgrade tool, the next Level and what it changes: "Level 2: 30 → 60/min". The card
			-- shows the Level it is at just above, so its button gives only the change.
			gives = "{level}: {change}",
			givesBoost = "{level}: Boost {change}",
			-- At the last Level. Not "Top Level", which is the place at the top of the shaft.
			top = "Max Level",
		},
		goToPlot = "Go to your mine to build",
		nothingToUndo = "Nothing to undo",
		beltDragHint = "Drag to lay Belts",
		liftUp = "Goes up a layer",
		liftDown = "Goes down a layer",
		-- Over the sides of a building about to be placed: where things go into it, and where they come out.
		flowIn = "IN",
		flowOut = "OUT",
		-- Under a Drill's price once it has snapped onto a free ore node.
		drillHere = "Dig here",
		-- Picking what a Sorter sends straight ahead, and a tube's colour.
		config = {
			filterTitle = "Straight ahead: {item}",
			anyRare = "Rare finds",
			clear = "Clear",
			nothing = "Nothing",
			-- With how many other tubes share its channel.
			channelTitle = "Channel {number} · {count} linked",
			-- A channel's number, on its swatch and over every tube in build mode.
			channelNumber = "{number}",
			-- A swatch's tooltip: its number and colour.
			channelName = "Channel {number} · {color}",
		},
		-- Building a floor again from its blueprint.
		rebuild = {
			price = "Rebuild {cash}",
			-- When there's only cash for some of it now: `left` is what the rest will cost.
			partial = "Rebuild {cash} (+{left} later)",
			-- The same when what goes back now costs nothing, such as Belts.
			free = "Rebuild for Free",
			partialFree = "Rebuild Free (+{left} later)",
			-- When there isn't the cash for any of it: what the next part costs.
			next = "Next part: {cash}",
			-- When the rest of it only helps once another layer is back.
			waitsFor = "Layer {floor} comes first",
			done = "Rebuilt {count} {count:building|buildings} for {cash}",
			nothing = "This layer is all built",
			-- Under the button, when it is pressed too soon: how much cash is missing.
			cantAfford = "{cash} more to rebuild the next part",
			waits = "Rebuild Layer {floor} first",
		},
		moreSlot = "More",
		menu = {
			title = "Build Menu",
			logistics = "Move items",
			production = "Make items",
			special = "Special",
		},
		-- To someone who tries to upgrade something locked while the guide asks for a Level for another kind.
		pointAt = {
			touch = "Tap a {part}",
			other = "Point at a {part}",
		},
		reasons = {
			occupied = "Spot is taken",
			-- Over the ghost when a building is in the spot: what is there, and what to do instead.
			occupiedBy = "{name} is here",
			-- The same for an Item Lift, when the spot is free but the one it goes to on the other layer isn't.
			occupiedOn = "{name} on Layer {layer}",
			tryEmpty = "Try an empty spot",
			tryNode = "Try an ore rock",
			needsNode = "Needs an ore rock",
			locked = "Unlock this first",
			lockedQuest = "Unlocks with Quest {quest}",
			lockedLayer = "Unlocks on Layer {layer}",
			cantAfford = "Not enough cash",
			outOfBounds = "Outside your mine",
			wrongFloor = "Wrong layer",
			bridgeLocked = "Unlock Bridge to cross Belts",
			onNode = "Only Drills go on ore rocks",
			outputSide = "Items come out here",
			floorFull = "This layer is full",
			beltSpeed = "Buy Belt Speed in the Shop",
			notABelt = "Only Belts can be cleared",
			gone = "That's already gone",
		},
	},

	status = {
		noInput = "Needs items",
		outputBlocked = "Jammed",
		-- Over a machine refusing what is at the front of its belt.
		wrongItem = "Can't use {item}",
		notConnected = "Not connected",
		needsItem = "Needs {item}",
		paused = "Paused",
		-- In the badge of a machine that needs items, when there is no picture of what it needs.
		unknown = "?",
		-- The {item} in the two above, where it isn't the item's name. The fuel hint names what burns with these too.
		many = {
			sunstone_bar = "Sun Bars",
			geode = "Geodes",
			prism_lens = "Prism Crystals",
			sun_prism = "Solar Crowns",
			glow_lantern = "Prism Lanterns",
			ember_ingot = "Ember Ingots",
			magma_cell = "Magma Cells",
			heat_engine = "Blaze Engines",
			bolt_crystal = "Bolt Crystals",
			volt_coil = "Volt Coils",
			storm_battery = "Storm Batteries",
		},
		-- On the first cell where a line stops.
		breaks = {
			needsBelt = "Needs a Belt",
			beltEnds = "Belt ends here",
			wrongWay = "Wrong way",
		},
	},

	-- The card that says what a building, an item or an ore rock is, with its real numbers.
	inspect = {
		-- A building's Level, beside its name.
		level = "Level {tier}",
		-- A building's numbers, each a minute at the speed the factory runs now, beside the item's picture.
		rate = "{count}/min",
		-- Its Level and its rate on one line, where there is little room: "Level 1 · 120/min".
		brief = "{tag} · {rate}",
		-- Between what goes into a building and what comes out, and between two things that go in. The Collection's
		-- recipes and the tip for a boosted recipe use them too.
		arrow = "→",
		plus = "+",
		-- What a Power Generator adds to the factory's speed, beside the power picture.
		boost = "+{percent}%",
		sells = "Sells anything you belt into it",
		-- On a Cash Portal's card, with the quest icon: its sales count as the Core's do.
		countsForQuests = "Counts for quests",
		-- Under a Geode Cracker's rates: what comes out is a surprise.
		randomGems = "Random Gems",
		-- Before the pictures of what a machine can make, before it has made anything.
		canMake = "Makes",
		-- Over a part in hand when the guide is asking for it now. A part in hand is unlocked, so it says nothing else.
		asked = "Do this now",
		-- The keycaps for the part in hand, each beside a picture of what it does.
		caps = {
			click = "Click",
			rightClick = "Right-click",
			tap = "Tap",
			drag = "Drag",
		},
		-- An ore rock: mined by hand or with a Drill, twice as fast on a rich one.
		rock = "Ore rock",
		rich = "Rich rock",
		twice = "2x",
		geode = "Crack it for a random Gem",
		gem = "{rarity} Gem",
	},

	selection = {
		-- Under an upgrade's price: what the next Level changes. In numbers, as a phone's button has room for little more.
		upgradeRate = "{from} → {to}/min",
		upgradeBoost = "+{from}% → +{to}%",
		maxTier = "Max Level",
	},

	-- How to get an item, on its page in the Collection.
	recipes = {
		-- A gem's chance from each Geode a Cracker opens, or that the pickaxe cracks.
		chance = "Crack Geodes: {percent}% chance",
		boosted = "Boosted",
		-- Two notes on one recipe: "Boosted · Unlocks at Layer 3, Quest 5".
		boostedNote = "{boosted} · {note}",
		-- A boosted recipe that a quest has yet to unlock, and that quest.
		locked = "Locked",
		lockedAt = "Unlocks at Layer {layer}, Quest {quest}",
		-- Two things that go into one machine: "Prism Crystal + Glowglass".
		both = "{first} + {second}",
		usedIn = "Goes into",
		back = "Back",
		-- A layer's badge, in its colour: under the Drill and pickaxe for what is dug there, and under an ingredient from
		-- another layer.
		fromLayer = "L{layer}",
		-- When the recipe can't be shown yet: the item is on a layer not reached.
		later = "Reach Layer {layer} to see how",
	},

	shop = {
		title = "Shop",
		pickaxe = "Pickaxe Power",
		backpack = "Bigger Bag",
		beltSpeed = "Belt Speed",
		coreBoost = "Core Boost",
		offlineVault = "Offline Vault",
		-- Over the bottom of the list while more rows are hidden below.
		more = "Scroll for more",
		-- Buys as many levels as there is cash for. It shows only when that is two or more: what it buys, over what they
		-- cost in all.
		maxLevels = "Buy {count}",
		maxSparks = "{count} Sparks",
		boughtMany = "+{count} levels!",
		maxed = "Max Level",
		-- Where to unlock what isn't on sale yet.
		lockedQuest = "Finish Core Quest {quest}",
		lockedLayer = "Reach Layer {layer}",
		nextLevel = "Next: {effect}",
		-- What the next level changes, beside what there is now. {now} and {next} are numbers.
		next = {
			pickaxe = "Next: {next} ore per hit (now {now})",
			backpack = "Next: holds {next} items (now {now})",
			-- {times} is how many times as fast as belts are at the start.
			beltSpeed = "Next: Belts move {times}x as fast",
			-- What one more level adds to sales, in percent, and about how much more a second that is at the moment.
			coreBoost = "Next: +{step}% on all sales, about +{cash}/s",
			-- The same before anything sells.
			coreBoostIdle = "Next: +{step}% on all sales (now +{percent}%)",
		},
		notEnoughSparks = "Not enough Sparks",
		tracks = {
			pickaxe = {
				[1] = "1 ore per hit",
				[2] = "2 ore per hit",
				[3] = "4 ore per hit",
				[4] = "8 ore per hit",
				[5] = "16 ore per hit",
				[6] = "24 ore per hit",
				[7] = "32 ore per hit",
				[8] = "36 ore per hit",
			},
			backpack = {
				[1] = "Holds 10 items",
				[2] = "Holds 20 items",
				[3] = "Holds 40 items",
				[4] = "Holds 80 items",
				[5] = "Holds 160 items",
				[6] = "Holds 320 items",
				[7] = "Holds 640 items",
				[8] = "Holds 1,280 items",
			},
			beltSpeed = {
				[1] = "All Belts are Level 1",
				[2] = "All Belts are Level 2",
				[3] = "All Belts are Level 3",
			},
			-- Every level: 0% to start with.
			coreBoost = "Everything sells for {percent}% more",
			offlineVault = {
				[1] = "50% cash, up to 8h away",
				[2] = "60% cash, up to 10h away",
				[3] = "75% cash, up to 12h away",
				[4] = "85% cash, up to 16h away",
				[5] = "100% cash, up to 24h away",
			},
		},
	},

	power = {
		full = "Max power!",
		noFuel = "Generators need fuel",
		-- The same, saying what burns: the fuels from the layers reached.
		burns = "Generators need {fuels}",
		fuelOr = "{first} or {second}",
		-- The meter: what power adds now, against the most it can.
		meter = "+{percent}% · Max +{cap}%",
		-- The same where there's only room for a short bar, and what the fuel hint says there.
		short = "+{percent}%",
		fullShort = "Max!",
		fuelShort = "No fuel",
		surge = "MAX POWER! Everything runs faster!",
	},

	travel = {
		lockedFloor = "Locked",
		-- On the layer buttons: what tapping a layer or the Top Level does.
		goTo = "Go to {name}",
		here = "{name}: you are here",
		rimShort = "Top Level",
		rimTip = "Go up to the Top Level",
		-- Over an Item Lift, where it sends items, and on the buttons over a lift pad, where each rides to.
		downTo = "Down to Layer {layer}",
		upTo = "Up to Layer {layer}",
		-- Back to the player's own plot, from the Top Level or anywhere else: the button on the event chip, what it says
		-- over the pad on the Top Level, and what it says when it goes.
		home = "Home",
		homeTip = "Back to your mine",
		homePad = "To your mine",
		goingHome = "Back to your mine",
		-- When they arrive on the Top Level.
		rimArrived = "Home takes you back",
		-- After a breakthrough: the floor they left is still theirs, and still earning.
		stillRunning = "Layer {layer} keeps earning! Go back any time",
		-- Over an Item Lift whose far end can't take anything.
		blocked = "Exit blocked",
		-- After a fall onto a layer they haven't opened: they're put back on their deepest open floor, this layer.
		keptOut = "Layer locked. Back to Layer {layer}",
	},

	pickaxe = {
		backpackFull = "Bag full: sell at the Core Drill",
		-- Over a Geode being cracked by hand, once it cracks open. Until then it says Strings.geode.hitsLeft.
		geodeCracked = "Cracked!",
		hit = "+{count} {item}",
		richVein = {
			spawn = "Hyper Vein in your mine! Hit it",
			overcharge = "This layer runs 3x faster for {time}!",
			neighborHelp = "Helped {player}! Bonus ore!",
			-- The chip while one is up: how many hits of the five, and the time left.
			chip = "Hyper Vein {count}/{target}",
			-- The same where there's no room for its name.
			chipShort = "{count}/{target}",
			-- Over the vein itself, after a pickaxe: the hits still to go, what they win, and the time left. A line break
			-- makes the label taller.
			marker = "HYPER VEIN",
			markerLine = "{hits} {hits:hit|hits} = {times}x speed\non this layer  {time}",
			-- The same over a rock with a Drill on it: it is still hit by hand.
			markerDrill = "Hit the Drill!\n{hits} {hits:hit|hits} = {times}x speed\non this layer  {time}",
			-- Once the floor is overcharged: what each hit gives now.
			markerDone = "{ore}x ore  {time}",
			-- To its owner, when someone else hits it.
			helped = "{player} is helping mine your Hyper Vein!",
			overchargeChip = "Layer {floor} 3x",
			overchargedBy = "{player} overcharged your layer!",
		},
	},

	geode = {
		result = "{rarity} {item}!",
		hitsLeft = "{count} more hits",
		oneHitLeft = "1 more hit",
	},

	events = {
		nextIn = "Next event in {time}",
		active = "{time} left",
		-- While Overdrive powers up.
		charging = "Charging up...",
		-- Over a meteor or the Giant Geode: the hits it still needs.
		hitsLeft = "{count} {count:hit|hits}",
		-- Over a meteor in its last few seconds: the hits it still needs and how long it has left.
		hitsLeftTimed = "{count} {count:hit|hits}  {time}",
		-- Where a meteor was, when its time ran out before it was mined.
		meteorFaded = "Meteor faded away",
		geodeStage = "GIANT GEODE",
		-- Over the Giant Geode: its name, and the hits it has had of those it needs.
		geodeHits = "{name}  {count} / {target}",
		-- Under the Giant Geode's meter: how many players have hit it, so it reads as done together.
		crew = "{count} miners smashing!",
		crewOne = "1 miner smashing!",
		-- Over another player each time they hit the Giant Geode.
		crewHit = "+1",
		-- On the event chip, while the event is on the Top Level and the player isn't.
		go = "Go to Top Level",
		geodeCracked = "Giant Geode cracked!",
		-- A new player's own meteor.
		miniMeteor = "Meteor in your mine! Hit it for loot",
		meteorShower = {
			name = "Meteor Shower",
			desc = "Mine meteors for ore and Gems",
		},
		goldRush = {
			name = "Gold Rush",
			-- On the chip at the top while it runs, so that what it does stays in sight after the banner.
			chip = "Gold Rush: 3x luck",
			desc = "Drills get 3x luck for rare finds",
		},
		overdrive = {
			name = "Overdrive",
			chip = "Overdrive: 2x speed",
			desc = "Drills and machines run 2x as fast",
		},
		giantGeode = {
			name = "Giant Geode",
			desc = "Crack it together on the Top Level",
		},
	},

	offline = {
		title = "Welcome Back!",
		earned = "Your factory earned",
		away = "while you were away for {time}",
		claim = "Claim",
		upgradeHint = "Upgrade the Offline Vault to earn more",
		-- How long the Vault took to fill, and the most it can hold: "3h 20m / 8h".
		stored = "{time} / {cap}",
		full = "Vault full! {cap} / {cap}",
	},

	save = {
		loading = "Loading your factory...",
		-- Shown as the player has to leave.
		loadFailed = "Couldn't load your factory. Your save is safe. Rejoin to try again.",
		tooNew = "This server is out of date. Your save is safe. Rejoin to play.",
		ended = "Your game is saved. Rejoin to keep playing.",
		refunded = {
			one = "1 building didn't fit. You got {cash} back",
			many = "{count} buildings didn't fit. You got {cash} back",
		},
	},

	codex = {
		title = "Collection",
		unknown = "???",
		-- The card for something found for the first time.
		newItem = "New: {item}",
		newVariant = "New: {variant} {item}",
		more = "+{count} more in Collection",
		see = { prompt = "In your Collection", keyboard = "Click to view", touch = "Tap to view" } :: Line,
		stamp = "NEW!",
		-- The screen.
		claimAll = "Claim All",
		plain = "Normal",
		claimSparks = "+{count}",
		found = "Found",
		notFound = "Not found",
		collection = "{count}/{target}",
		luckNext = "{count} more for +{percent}% luck",
		luckNextOne = "1 more for +{percent}% luck",
		-- Once Collection luck is open: the luck so far, and how many claimed finds it comes from.
		luckNow = "Luck +{percent}% from {count} finds",
		luckNowOne = "Luck +{percent}% from 1 find",
		-- Before it opens: when it does, and that what is claimed before then counts too.
		luckLocked = "Unlocks at Layer {layer}, Quest {quest}",
		luckEveryFind = "Every find counts",
		lockedHint = "{count} things to find",
		value = "Sells for {cash}",
		multiplier = "{count}x",
		nothingToClaim = "Find new things to earn Sparks",
	},

	-- A rare find, as it happens.
	-- Optional advice, on the chip at the bottom of the screen: five words at most. See state/Tips.
	tips = {
		upgrade_part = "Upgrade a {part}",
		shop_upgrade = "{name} in the Shop",
		travel = "Pick a layer to ride",
		spend_sparks = "Spend Sparks in the Shop",
		-- A machine that can't keep up, so the Drills behind it stop.
		bottleneck_more = "Add a second {part}",
		-- A machine that takes two things, fed both on one belt, waiting for one while the belt is full of the other.
		bottleneck_sides = "One side for each item",
		-- Once, when a run of Belts into a machine stays full though the machine works flat out.
		belt_backed_up = {
			prompt = "Belt full? Use Clear",
			keyboard = "Belt full? Clear with {key}",
			gamepad = "Belt full? Clear with {key}",
		} :: Line,
		-- Once ever, from layer 2, to a player with no friend in the server.
		friends = "Friends here: +{percent}% cash each",
		-- The first time a quest unlocks a boosted recipe, after its recipe in pictures and how many it makes: what it
		-- makes, from orders.made. With the count before it, it reads "2x Solar Crowns!".
		boost_recipe = "{name}!",
	},
	tipChip = {
		dismiss = "Hide this tip",
		-- How many come out, after the last picture of a recipe.
		count = "{count}x",
	},
	-- Friend Boost: the chip beside the cash and its tooltip, and the notice when it goes up, by who came or by how much
	-- when it was more than one friend.
	friends = {
		chip = "+{percent}%",
		tip = "Friends here: more cash and rare finds",
		came = "{name} is here! +{percent}% cash",
		up = "Friend Boost! +{percent}% cash",
	},
	-- The Sparks counter's tooltip: what Sparks are for, or when the first thing they buy goes on sale.
	sparks = {
		spend = "Spend Sparks in the Shop",
		locked = "Sparks buy upgrades from Layer {layer}, Quest {quest}",
	},

	-- The list of a layer's Core Quests, opened from the count on the quest card.
	questList = {
		title = "Core Quests",
		layer = "Layer {layer}",
		progress = "{count}/{target}",
		-- What a quest asks for, beside its picture: "20x Sunstone", "5x any Gem", "4 Drills at Level 2".
		count = "{count}x {item}",
		countAny = "{count}x any {tag}",
		countTier = "{what} at {tier}",
		-- The Sparks of a quest that unlocks nothing new, beside their icon.
		sparks = "+{count}",
	},

	reveals = {
		look = "Look!",
		slam = "{variant} {item}!",
		slamUnknown = "{variant}!",
		multiplier = "{count}x CASH!",
		salePopup = "+{cash} ({count}x!)",
		-- On the card at the bottom of the screen that names a rare find while the camera is on it: its variant and item
		-- (or only its variant when the item isn't known), and what it multiplies its price by.
		findTitle = "{variant} {item}!",
		findUnknown = "{variant} find!",
		-- Several finds of one variant that waited together, on one card.
		findMany = "{count} {variant} finds!",
		-- Under the best of several finds that share a card: how many more there were.
		more = "+{count} more",
		moreAway = "+{count} more while you were away",
		findWorth = "{count}x cash",
		-- Over a rare item as it sells: its variant's name, in the variant's colour, and what it fetched.
		saleNamed = "{variant}! +{cash} ({count}x!)",
	},

	recore = {
		title = "Recore",
		confirm = "Recore Now",
		cancel = "Not Yet",
		locked = "Finish Layer 4 to unlock Recore",
		done = "Recore done! Core Shards boost every sale",
		-- When the Core Drill got bigger too, which it does for the first few.
		doneGrew = "Recore done! Your Core Drill grew",
		-- The Recore screen.
		gainTitle = "You get",
		gain = "+{count} Core {count:Shard|Shards}",
		have = "{count} Core Shards total · +{percent}% cash forever",
		keepsTitle = "You keep",
		resetsTitle = "Starts over",
		-- Under the pictures of what is kept and what starts over: one or two words each, or
		-- two short lines.
		tiles = {
			blueprints = "Blueprints",
			unlocks = "Unlocks",
			collection = "Collection",
			sparks = "Sparks",
			sparkUpgrades = "Spark\nupgrades",
			cash = "Cash",
			bag = "Bag",
			buildings = "Buildings",
			quests = "Quests",
			cashUpgrades = "Cash\nupgrades",
			layer = "Back to\nLayer 1",
		},
		opensLayers = "Unlocks Layers 5 and 6!",
		raisesBeacon = "Grows your Star Beacon!",
		confirmAgain = "Press again to Recore",
		count = "Recore {count}",
		blueprintsReady = "Blueprints saved! Rebuild any layer in Build",
	},

	social = {
		rareFindBanner = "{player} found a {variant} {item}!",
		goldenFindTicker = "{player} found a Golden {item}!",
		-- Under a banner for the rarest finds.
		rareFindNote = "Somewhere in the caves...",
		leaderboards = {
			deepest = "Deepest Mine",
			richest = "Richest Miner",
			rarest = "Rarest Find",
			-- A row's layer badge, and its Recores beside it.
			layer = "L{layer}",
			recores = "{count}",
			place = "{place}",
			-- A find: its variant's name and the item's.
			find = "{variant} {item}",
			-- A player with nothing to show on a board yet.
			none = "—",
		},
	},

	breakthrough = {
		rumble = "The floor is cracking!",
		number = "Layer {layer}",
		reward = "Breakthrough bonus! +{cash}",
	},

	finale = {
		beaconRaised = "Your Star Beacon grew to Level {level}!",
		recoreOffer = "Recore again to grow your Star Beacon",
		skip = "Skip",
		-- Over the screen when the star lights, and under it.
		litTitle = "STAR CORE LIT!",
		litLevel = "Star Beacon Level {level}",
		grewTitle = "STAR BEACON GREW!",
		-- For everyone else in the server.
		bannerTitle = "Star Beacon!",
		litBanner = "{player} lit a Star Beacon!",
		grewBanner = "{player}'s Star Beacon grew to Level {level}!",
		-- The card after it.
		rewardTitle = "Star Beacon Level {level}",
		rewardSparks = "+{count} Sparks",
		recoreAgain = "Recore Again",
		later = "Later",
	},

	settings = {
		music = "Music",
		effects = "Sound FX",
		machines = "Machines",
		effectsLevel = {
			label = "Visual FX",
			full = "Full",
			reduced = "Reduced",
			minimal = "Minimal",
		},
		hideOtherItems = "Hide other players' items",
		on = "On",
		off = "Off",
		louder = "+",
		quieter = "-",
		level = "{count}/{target}",
		muteAll = "Mute All",
		unmuteAll = "Sound On",
	},

	-- Keys whose own names are too long for a keycap, and a key held with another: "Ctrl+Z".
	keys = {
		ctrl = "Ctrl",
		esc = "Esc",
		space = "Space",
		enter = "Enter",
		combo = "{modifier}+{key}",
	},

	numbers = {
		suffixes = { "K", "M", "B", "T", "Qa", "Qi" },
		-- A length of time.
		days = "{count}d",
		hours = "{count}h",
		minutes = "{count}m",
		-- The two biggest units of a length of time: "3h 20m".
		both = "{first} {second}",
	},

	errors = {
		generic = "Something went wrong. Try again.",
		tooFast = "Slow down a little",
	},

	-- Answers to the Studio-only debug commands.
	debug = {
		unknownFactory = 'No factory called "{name}". Try one of: {names}',
		-- Stand-ins for other players on the leaderboards, and for friends, in Studio.
		pretendNames = { "Nova", "Pip", "Rook", "Juno", "Bix" },
	},
}
