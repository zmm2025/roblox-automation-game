# Deepbelt game design

This document defines the game loop, world layout, economy, progression, events, and social rules for Deepbelt v1. Read it when making gameplay, balance, world-building, or scope decisions.

Related docs: [Vision](../vision.md), [Simulation spec](sim-spec.md), [UX spec](ux-spec.md), [Content v1](content-v1.md), [Runtime architecture](runtime-architecture.md).

Read [vision.md](../vision.md) first; this document turns those goals into concrete rules. Numbers marked `~` are starting values to be tuned with the balance simulator and playtests.

## 1. The pitch

You own a glowing vertical mine. Drills pull ore out of the rock, belts carry it through machines, and everything pours into your Core Drill (`core`, also called the Core) for cash. Sell enough and the Core Drill smashes through the floor into a wilder, more valuable layer. Your factory keeps earning while you are away, rare variants ride your belts, and five other players are doing the same thing around the same shaft.

- **The loop every player reads in ten seconds:** ore comes out, rides a belt, turns into money.
- **The loop that keeps them playing:** money buys more and better machines, the Core Drill breaks into a new layer, and the new layer brings a new ore, a new machine, and a new look.

## 2. World

- **Server:** 6 players.
- **The Shaft:** a huge hexagonal pit, open to a bright stylised sky at the top. Each of the six sides belongs to one player's plot. Looking across or down the shaft shows everyone's factories glowing.
- **Plot:** a vertical stack of floors cut into that side of the shaft wall, open on the shaft side. Each floor is a 24 x 24-cell build grid (96 x 96 studs), 48 studs below the previous one.
- **Core Drill:** a giant drill column on the shaft-side edge of the plot that runs down through every floor the player has unlocked. On every floor it has an intake that buys anything fed into it. It serves as the seller, the milestone counter, and the plot's signature landmark in one object. Extra sellers, called Cash Portals (`cash_portal`), can be bought later for convenience. What they sell counts for quests just as the Core's sales do, and a Cash Portal's card says so.
- **Floors and layers:** floor N is layer N. Each layer has its own biome, palette, ore, and node layout. Before a floor is unlocked it is solid rock; the cracks in its face, where the Core Drill is biting, glow with that layer's colour.
- **Getting around:** a player lift pad on every floor, with a button over it for each floor next to it ("Up to Layer 1", "Down to Layer 3"; instant, with a whoosh), and the depth gauge's layer buttons for any open floor. Away from your own mine (on the Top Level, a public ledge or a neighbour's plot), a Home button beside the event chip takes you back to the floor you were last on, and so does the yellow pad on the Top Level, labelled "To your mine". Falling into the shaft is harmless and fun: the glowing pool at the bottom launches you back up to your own layer 1.
- **Top Level:** a public ring around the top of the shaft joining the plots. It holds the spawn point of last resort, the event stage, and the Star Beacons. The fallback spawn faces three leaderboard stands on the event-stage side of the pad, leaving the view down the shaft open on the left. A teal down arrow marks Deepest Mine, gold coins mark Richest Miner, and a pink gem marks Rarest Find. They show live figures for the players in the server (section 10). A Collection monument was cut from v1. Keep it small; the plots are the game.
- **Public ledges:** each layer depth has a public ring ledge joining the plots at that depth, open to players who have unlocked that layer. Meteors fall there during a Meteor Shower. This is the "explore" space.

Buildings are drawn by each client from plot state; the server does not create building instances. Other players' factories are visible (buildings and scrolling belts always, moving items when close).

## 3. Layers

Version 1 ships six layers. Every layer keeps machines the same colours; only the cave changes. Player-facing layer, ore, and building names live in `src/shared/content/Strings.luau`.

| # | Layer name | Palette (walls / glow / accent) | Ore | New idea |
| --- | --- | --- | --- | --- |
| 1 | Sunstone Caves | violet / gold / cyan | Sunstone (`sunstone_ore`) | Dig, drill, belt, sell; Forge (`forge`); Splitter (`splitter`) |
| 2 | Glowcap Hollow | teal / mint / pink | Glowspore (`sporeglass_ore`), Geodes (`geode`) | Sorter (`sorter`); Geode Cracker (`cracker`) for random gems |
| 3 | Prism Rift | cobalt / cyan / hot pink | Prism Ore (`prism_ore`) | Crafter (`assembler`) with two inputs; Item Lifts (`lift`) |
| 4 | Magma Falls | plum / lava orange / yellow | Emberstone (`ember_ore`) | Generator (`generator`) and additive power boost |
| 5 | Storm Vault | deep teal rock / electric yellow / white | Voltite (`voltite_ore`), Bolt Crystal (`bolt_crystal`) | By-products and boosted recipes, sorted out of mixed belts |
| 6 | Star Core | indigo / magenta / mint-white | Stardust (`stardust`) | Cargo Tubes (`tube_in`, `tube_out`); finale (Star Beacon) |

**Each layer is its own place, not a recolour.** Every layer has the same build area and the same direction of production, but its own arrangement of ore nodes, landmark, gallery floor, build-floor pattern, node dressing, shaft corners, and air, so a greyscale screenshot still says which layer it is. The cave pieces are data in `src/shared/Scenery.luau`, built by `FloorBuilder` (floors and walls) and `CaveProps` (props). The build floor's relief is `src/shared/FloorSurface.luau`, drawn by the client's `FloorSurface` on the open floors of the layer the player is in; the node dressing is `Visuals.nodeDress`, drawn by `FloorProps` on the player's own plot.

| # | Landmark | Gallery and walls | Build floor | Ore nodes | Air |
| --- | --- | --- | --- | --- | --- |
| 1 | A timber portal most of the way to the roof, with a big lantern | Timber props across the walkway, each with a lantern hanging from it; planks between gold rails | Flagstones in staggered courses, in three clear shades, some sunk, a few crooked or chipped, with sunstone glowing up through a few joints | Small crystal clusters | Gold dust |
| 2 | Giant glowcap shelves climbing the back wall | Vines hanging from the roof; glowing moss | Faceted moss banks over dark earth, with pairs of small purple mushrooms with spotted domes and short stems | A ring of small mushrooms | Spores that drift up and turn |
| 3 | A prism arch almost to the roof | Crystal spires hanging from the roof; a zigzag crack of light | Square crystal plates, each cut corner to corner into two facets at different heights and shades, under a burst of glowing cracks | Tall prisms | Quick white glints |
| 4 | A lava fall twice the usual size, and tall basalt columns | A lava channel on dark basalt | Fractured basalt plates at four heights with glowing seams, with two rivers of lava running in sunken channels between them | A glowing vent and a basalt stump | Embers rising in streaks |
| 5 | Ribbed buttresses from floor to roof | Lightning crackling down from the roof between the ribs; a steel deck with a hazard line | Bevelled steel deck panels in bright, mid and dark steel, rows of rivets along the seams between four great plates, sunken grates glowing yellow from beneath, and hazard stripes along the back and the shaft side | Small storm coils | Sparks falling in streaks |
| 6 | A great star with two halos turning round it on different axes, and a field of floating shards | Glowing meteors floating; stars sunk in the floor | Polished bevelled tiles at two heights in clear steps of shade, two clouds of nebula tinting many tiles violet-magenta and violet-blue, fading softly so no single tile stands out like a chosen cell, and a star chart set faintly into them | Star shards floating over them | Turning stars |

**The build floor has depth.** The walking and building surface stays flat. Thin glowing or painted marks rise a few hundredths of a stud. In Glowcap Hollow, each pair of decorative mushrooms fits in one cell, fades away in Build and stays hidden while a building occupies that cell. The relief itself only goes down: seams sink to a darker grout, plates have a darker stepped edge, and some tops sit a little lower than others. A low kerb runs round the build grid's three walled sides, the floor is lighter in the middle than at the walls, and rubble and chips of the layer's stone gather along the kerb. Each plate has a pale bevel on two sides and a dark seam round it, and neighbouring plates are clearly different shades. Where plates are square they are whole build cells, so their seams lie under the build grid's lines. The marks keep off ore nodes, the Core and the lift pad, so nothing glows under a node or a Drill; a river of lava runs on under a node rather than round it. Everything is the floor's own shade or a layer colour, so the factory on top stays the brightest thing.

Each node is also turned and sized its own way from a fixed seed, so two neighbours never match. A node's dressing hides while a building stands on any of its cells, so it never pokes through a Drill. The shaft's rock walls vary from plot to plot and layer to layer, some tiles upside down and odd layers with wider tiles, so their cracks don't repeat.

Layers 5 and 6 require the first rebirth (see [Rebirth](#8-rebirth-recore)).

**One new verb per layer.** New items are free; new concepts are rationed.

## 4. What the player does

At every moment the player must have something to **buy**, something to **do**, and something **about to happen**. Players should never feel stuck waiting.

- **Build and rearrange:** Belts (`belt`), Splitters (`splitter`), Sorters (`sorter`), and Bridges (`bridge`) are free. Removing a building refunds its price (for scaling-price buildings like Drills, the current price of the last unit owned, at `owned - 1`, so remove-then-rebuy is always free; for every other building, its price on that layer) plus every Level upgrade price paid on that building. No per-building price paid is stored. Downgrades do not exist; upgrades are refunded only by removing the building. Any building can be moved with its tier and settings. Drawing belts takes one drag. A machine takes only what it can use, so a line backs up instead of mixing things up: a belt carrying something the machine can't use stops at it, and so does a line feeding a machine that can't keep up, back to the Drills, which say **Jammed**. The stopped machine says why, in words and with the item's picture (**Can't use** it, or **Needs** an input), and once a quest the guide suggests the fix: a Splitter and a second machine, a higher Level, or each input from a side of its own. A Sorter takes out of a belt what the machine can't use. A belt run can be emptied with the Clear tool (the items are lost, not sold), and a Drill, machine or Generator can be paused from its card to let its line drain. A line that backed up while its machine was too slow stays backed up after an upgrade that only makes the machine as fast as its feed, so pausing a Drill or clearing the belt is the way to drain it.
- **Hand-mine:** a pickaxe is always in hand. Hitting any ore node on your plot pops ore into a small backpack (10 slots at start, upgradable); walking near the Core Drill sells it. Hand-mining is the first thing a new player does and stays useful: every few minutes a node on your plot becomes a **Hyper Vein** (held back until a server event is over, so the two never pile up). Hitting it pays 3x the ore, and the fifth hit overcharges every drill and machine on that floor (x3 for 60 s). Active play is held to at least 1.3x idle cash per minute on layers 2 to 6 (measured 1.41x to 2.48x in the pacing check).
- **Crack Geodes:** from layer 2, drills on geode nodes mine Geodes (`geode`) for the Geode Cracker (`cracker`), which breaks them into a random gem with a rarity beam. Hitting a geode node by hand cracks a geode on the spot every sixth hit and puts a random gem (same weights as the Geode Cracker) straight into your backpack with the full rarity reveal; hand-mined geodes never enter the backpack as geodes, and there is no cracking at the Core Drill. This is the game's "lucky block".
- **Chase quests:** the card in the top right always shows the current **Core Quest**, with one goal: sell N of item X (some only count what arrives on a belt, "Sell 20x Sunstone from a Drill", so a quest can teach the first Drill), sell N of anything with a tag (any gem), or have N of a building on the plot, at a Level or higher ("Run 4 Drills", "Upgrade 2 Forges to Level 2"), which counts what stands now, so it can go down again until the quest is claimed. When its target is met, the quest card turns to a pulsing **Claim** button that says what it pays. Claiming it unlocks something, awards Sparks (`sparks`), and starts the next quest, which counts only what is sold from then on. Claiming a layer's last quest makes the next layer **ready**: the card turns to a big Break through button and the depth gauge's next layer pulses, and the ride down plays only when the player presses either. Nothing moves the player while they build or have a screen open.
- **Rush Quests:** every ~5 minutes an optional timed quest appears (sell N of X in 3 minutes) for bonus Cash (150 s of current income, rounded down to two significant figures) and 3 Sparks. It only asks for something the factory sells steadily (Gems only as "any Gem"), and N is about what the factory would sell anyway, so keeping it running and pushing a little gets it done. It ends when its time is up, on a Recore, and when the factory stops selling what it asks for; one whose time runs out says "Rush Quest missed" on its card for 3 s and costs nothing.
- **Server events:** triggered every 10 minutes (see [Server events](#9-server-events)).
- **Collect:** the Collection records every item and variant; each discovery has a claimable reward.
- **Upgrade:** Drills (`drill`) and machines have Level tiers bought in place. The whole plot has upgrade tracks: Pickaxe Power (pickaxe), Bigger Bag (backpack), Belt Speed (one purchase speeds up every belt), Core Boost (+10% on everything sold per level, with more levels unlocked on each of layers 4 to 6, and many cheap ones on layers 5 and 6), and the Offline Vault.
- **Visit:** walk into neighbours' plots, watch their factories run, and hit their Hyper Veins to help.

## 5. The first layer

The simulated player's times, when it mines by hand. A new player takes a little longer. Each step of the first quests shows on the quest card, with the arrow at where to do it (see [the guide](ux-spec.md)).

| Time | Moment |
| --- | --- |
| 0:00 | Press Play on the title: the camera sweeps down the shaft and lands behind you on your own floor 1 (starting Cash is 0), facing the tutorial Sunstone node and the Core Drill. Times count from here, when you have control. The card says "Mine the glowing Sunstone rock", and the arrow points at it. |
| 0:11 | Five pickaxe hits sold at the Core Drill: **first sale**. The card turns to Claim. |
| 0:12 | Core Quest 1 claimed: **Drill** and **Belt** unlock. Cash is exactly the price of the first Drill (10). |
| 0:37 | Place the first Drill on a Sunstone rock, and drag the first Belt to the Core Drill: **first automatic sale**, fanfare, "+$/s" appears. |
| 1:09 | Core Quest 2 claimed (20 Sunstone sold from a Drill; what the player carries there doesn't count): **Forge** unlocks. |
| 1:34 | Place the first Forge on the Belt; Sunstone becomes Sun Bars (`sunstone_bar`) worth 4x, visibly. One Forge keeps up with two Drills. The guaranteed first Shiny rides through it and keeps its shine. |
| 1:51 | Core Quest 3 claimed (10 Sun Bars): **Pickaxe Power** goes on sale. |
| 3:07 | Core Quest 4 claimed (100 Sun Bars): **Core Boost** goes on sale. From here there is always something to save up for, and a meteor and Hyper Veins can come (see [Server events](#9-server-events)). |
| 3:11 | Core Quests 5 and 6 (four Drills running, then two Forges): the **Splitter** unlocks, then a second Bigger Bag level. |
| 5:26 | Core Quest 7 claimed (550 Sun Bars): **Forge Level 2** unlocks. |
| 5:42 | Core Quest 8 claimed (two Forges at Level 2): **Drill Level 2** unlocks, and doubles the floor. |
| 9:15 | Core Quest 9 claimed (1,500 Sun Bars): layer 2 is ready. On Break through, the Core Drill fires, the floor splits, and layer 2 floods the screen with a new colour, with Cash to start building there at once. |

The tutorial covers all nine layer-1 Core Quests through the breakthrough.

Targets with unaided new players: 90% reach first sale by 0:30, 80% own an automatic line by 1:30, and 70% are still playing at 5:00.

Unlock cadence, for a player who mines by hand while saving up. `node scripts/balance.mjs check` plays the game to measure these, and CI fails if one is missed. Its simulated players act at speeds measured from real playthroughs (see [settings.luau](../../tools/balance/settings.luau)):

| | Layer 1 | Layer 2 | Layer 3 | Layer 4 | Layer 5 | Layer 6 |
| --- | --- | --- | --- | --- | --- | --- |
| Time to finish | 9-12 min | 14-20 min | 18-28 min | 24-38 min | 30-45 min | 35-60 min |
| Middle gap between purchases | up to 20 s | up to 30 s | up to 45 s | up to 45 s | up to 45 s | up to 45 s |
| 90th percentile gap | up to 60 s | up to 90 s | up to 120 s | up to 120 s | up to 120 s | up to 120 s |
| Middle time a Core Quest goal takes | up to 60 s | up to 120 s | up to 200 s | up to 240 s | up to 240 s | up to 240 s |
| Share of Cash mined by hand | | | up to 30% | up to 30% | up to 30% | up to 30% |
| Time in waits of over 20 s with nothing to buy | | | | up to 50% | up to 50% | up to 50% |

There are also at least 10 purchases in the first 5 minutes, the first three quests take at most 2 minutes, never more than 180 s goes by between two purchases (300 s for a player who only builds), never more than 60 s with nothing left to buy, and no goal takes over 6 minutes. At every quest claim on layers 2 to 4, cash in hand is at most 3 times the price of the dearest thing on sale. The player always has something to do, and that comes before the layer times: where the two pull apart, the layer gets shorter. The first Drill of each layer goes down within 20 s of arriving. A player who only builds (never mines by hand, ignores Hyper Veins, Rush Quests and events, and raises a Level only when nothing else is left to buy or a quest asks) takes at least 1.2x as long on layers 3 to 6, and one who plays earns at least 1.3x as much a minute on layers 2 to 6. Layer 2's build waits on its unlocks, not on cash, so the two players take about as long there. The first Recore pays about 14 Core Shards, and layer 4 is reached again within 20 minutes of it.

A casual player, who is slower, builds too few Forges, and stops to rest, is held to these too: each layer takes at most 1.6x as long as for the active player, layer 2 is reached within 15 minutes, the first three quests take at most 2:45, and no goal takes over 4 minutes on layer 1 or 8 minutes deeper, on a first visit.

The check meets all of these but five, listed in [known issues](../known-issues.md): the time on layer 6, how long layer 2's goals take, the longest goal of the active and of the casual player, and how much longer the player who only builds takes on layer 3. It sets no such limit for layer 2, where that player is barely slower too.

The active simulated player reaches layer 2 at ~9 min, layer 3 at ~25 min, and layer 4 at ~43 min. The first Recore comes at ~70 min, layer 5 opens at ~93 min, layer 6 at ~123 min, and the finale is at about 2 h 39 min. The casual one finishes at about 3 h 12 min. Each claims a quest and breaks through a few seconds after it can (3 s for the active one, 6 s for the casual one). Both go for Hyper Veins (the casual one for half of them) and Rush Quests, and mine event meteors; only the active one goes up to the Giant Geode. The one who only builds does none of that, and doesn't get Gold Rush or Overdrive either; it finishes at about 3 h 20 min.

All of them play as a person would: they build first what the quest under way asks for, buy several levels of an upgrade in one visit to the Shop, use both of the boosted recipes that take Sun Bars, hammer out an ore goal by hand when that takes 10 s or less (but for the one who only builds, who puts the pickaxe away once there is a Drill), put back by hand after a Recore what a quest asks them to have, and spend Sparks on the Offline Vault. `node scripts/balance.mjs check` prints everything in the game that none of them ever uses, with the reason, and `node scripts/balance.mjs coverage` how often each uses what: whatever is added to the content tables turns up there by itself.

## 6. Economy

- **Currencies:** Cash (`cash`, starting at 0; buys everything in the factory), Sparks (`sparks`, earned only by play through Collection claims, quests, and server events; spent on Offline Vault upgrades and future convenience and cosmetics), and Core Shards (`shards`, earned from Recore).
- **Item values:** each layer has a headline product worth about 4x the previous layer's. Processing always at least doubles the value of what goes in. Raw ore always sells, so no layout earns zero. Cash is always whole dollars, and nothing sells for under $1. Income grows about tenfold a layer: the active player has about $10K on hand at ~7 min, $100K at ~26 min, and $1M at ~56 min (it was 5, 16 and 32 min, which felt rushed in playtests).
- **Costs:** every price of $1,000 or more is rounded to two significant figures where it is worked out (`util/Round`), so the Shop, the Build bar, the inspect card and the server all say the same: $1,234 is $1,200. Drills scale x1.15 per drill owned of that layer; machines cost the same however many are owned, and cost more on deeper layers; logistics are free. Each Level doubles the speed (except Generators, whose tiers raise their power boost instead): Level 2 costs 3x the base price, so upgrading what is there is soon the best buy, and Level 3 costs 10x. Buildings on layers 3 and 6 cost a step more than the pattern of the other layers would give, so a player who arrives with cash keeps spending it rather than piling it up.
- **Power:** from layer 4, each fuelled Generator (`generator`) adds a fixed speed boost to every Drill and machine on the plot (Level 1 +5%, Level 2 +10%, Level 3 +15%), summed up to a +100% cap. Building more of the factory never lowers the boost, and power never slows anything.
- **Throughput:** Level 1 Drill runs at 30/min; Level 1 Belt carries 120/min (four drills fill a belt); a machine keeps up with two Drills of the same Level; a third Drill, or a Drill a Level higher, backs the line up until a Splitter shares it with a second machine. Belt, Splitter, Sorter, Bridge, Item Lift, and Cargo Tubes (`tube_in`, `tube_out`) all share the belt tiers and speeds (Level 1 24, Level 2 48, Level 3 96 units per tick) and change together, with the Belt Speed upgrade. Ratios are only ever 1:1, 2:1, or 4:1.
- **Core Boost:** +10% on everything sold for each level, multiplying with Core Shards. The first few levels pay for themselves within a minute or so and the last take several minutes, so there is always something worth saving for. Three of the levels meant for layer 4 go on sale at layer 2's fifth quest, so that from layer 2's end into layer 3 there is still something dear to save for. Layers 5 and 6 put many cheap levels on sale, so there is something to buy every few seconds while a long goal fills.
- **Breakthrough Cash:** each breakthrough pays enough for two Drills and a Forge on the new layer, so nobody arrives unable to build.
- **Core Quests:** paid in items sold, not cash, so money alone never skips a layer. Each quest has one goal, and no quest asks for the same item as the quest before it (layer 1's third and fourth, both Sun Bars, are the one exception: the new Forge line, settled before the factory grows). From layer 2, each layer has a goal for something an earlier floor makes (Sun Bars on layers 2, 3 and 6, Glowglass on layer 4, Magma Cells and Solar Crowns on layer 5), sized so that the floor as the player left it needs at least 4 minutes for it. A layer's last quest asks for the most of its item of any quest on that layer, so a layer never ends on a smaller version of a goal already met, and no layer ends on a run of goals that pay nothing new. Layers 4 and 6 ask for Generators at a Level just before their last goal, so the extra power is something the player builds and sees.
- **Rare variants:** rolled on a **time basis per plot**, not per item, so big factories do not make them worthless. At base luck: Shiny every ~90 s (x10 value), Golden every ~10 min (x50), Prismatic every ~100 min (x500), Cosmic every ~17 h (x5,000). The chosen drill's next item carries the variant (whatever it produces next, including Bolt Crystals on mixed veins), and it survives every machine (highest input wins). Luck multiplies the rates and comes from the Collection (+1% variant luck per 10 Collection entries found, claimed or not, unlocked at layer 2 quest 5), friends, and events, never from purchases.
- **Gems from Geodes:** separate items with their own rarity ladder (Common to Secret), sold for Cash and counted toward gem Core Quests. On layer 2 a Geode only holds Common, Uncommon or Rare Gems, so the first gems are few and easy to learn; layer 3 quest 6 unlocks Rarer Gems, and from then on Geodes can hold all seven.
- **Offline earnings:** when a player leaves, the server measures the factory's steady rate and banks `rate x 50% x min(time away, 8 h)`. The return screen opens the Offline Vault and counts it up. Offline Vault upgrades (bought with Sparks) raise it to 60% / 10 h and 75% / 12 h, with levels 4 and 5 unlocked on layers 5 and 6. No variants and no quest progress happen offline.
- **Monetisation:** no monetisation in v1. Never sell cash or luck in any future version.

## 7. Progression inside a layer

Layers have 9, 7, 8, 8, 9 and 10 Core Quests. The first one can be met by hand-mining; the last needs a real production line. Each machine unlocks just after the player has met the problem it solves: four Drills overrun one Forge, then the Splitter; belts from the Glowspore rocks have to cross, then the Bridge; Geodes and Glowspore share belts, then the Sorter; Prism Lanterns need Glowglass from the floor above, then the Item Lift; and the Generator is used by the very next quest. A quest whose target is met waits on the card until the player claims it; the claim plays its fanfare and unlocks something (a building, a Level tier, or an upgrade to buy). Sales while a quest waits to be claimed count toward nothing: the next quest starts counting at the claim, so a claim is never a surprise and the card always says what to do next. The quest card shows "Quest 3/9" for the layer. The meter under the depth gauge fills with them; its tooltip says "Finish 9 Core Quests to break through", with the layer's own count, and tapping it opens the quest list.

Claiming the final quest makes the next layer ready, and the player chooses when to go: the card says "Break through!" and "Down to" the next layer, and that layer's button on the depth gauge pulses. Pressing either opens the layer, pays the Breakthrough Cash and plays the **breakthrough**: rumble, the floor doors split, the next layer's glow floods upward, a 3-second ride down plays, the palette cross-fades, and the layer title slams in. This is the trailer moment; overspend on it. Pressing it closes any open screen and build mode first. Afterwards a notice says the floor above is still theirs and still earning, and how to get back. A layer that is ready stays ready through a rejoin.

## 8. Rebirth (Recore)

- **Unlock:** available after completing layer 4. Layers 5-6 require Recore 1 (the rock is too hard for the first Core Drill); later content adds two layers per Recore.
- **Resets:** Cash, cash still waiting in the Offline Vault (it counts towards the Core Shards, then goes with the rest of the Cash), what is in the bag (which pays nothing), all placed buildings on every floor (clearing building ownership counts), floors below layer 1 (re-locked), Core Quest progress, and Cash-bought upgrade tracks (Pickaxe Power, Bigger Bag, Belt Speed, and Core Boost).
- **Keeps:** every floor's layout as a **blueprint** (one tap rebuilds a whole floor for its Cash price, or as much of it as you can afford, in the order it was first built; tap again for more; every machine starts running, whether or not it was paused), building and Level tier unlocks already earned (so blueprints can always be rebuilt), the Collection, Sparks (`sparks`) and everything bought with Sparks (including Offline Vault upgrades), and cosmetics.
- **Gives:** Core Shards = `floor(10 x cbrt(lifetime cash / K))`, each granting +5% sell value; a visibly bigger Core Drill (for the first five Recores); and access to layers 5 and 6 on Recore 1. After the layer 6 finale, each further Recore also raises the player's **Star Beacon** monument on the Top Level a tier (taller, brighter, new colour) for the whole server to see, alongside the bigger Core Drill.
- **Pacing:** rebuilding must feel like a victory lap: minutes, not an hour. Core Quests on layers that were done before the Recore ask for 30%~ as much, and everything they unlocked stays unlocked. A goal that only counts what comes from a Drill counts what the player carries too, as the floor is built again with its Forges, which make all the ore into bars. A save from before quests had one goal each keeps its place: each layer's quest number stays the same, as far as the layer has quests, and nothing it had unlocked is taken back.

## 9. Server events

Server events trigger every 10 minutes, last 60-90 s, and keep a countdown visible at all times. A big banner says when one starts. Events never pause factories, are joinable midway, and award 5 Sparks for taking part. They come at random, never the same one twice in a row. Their numbers are in [content-v1](content-v1.md#65-rush-quests-and-server-events).

1. **Meteor Shower:** glowing meteors fall on public ledges and plots; hand-mine them for ore bursts and gems. They never land on a building or a belt, and go when it ends.
2. **Gold Rush:** variant luck x3 for everyone. The shaft takes a gold tint and belts sparkle.
3. **Overdrive:** after a short charge, doubles drills and machines only (sets `speedPermille` to `2000`); belts do not change speed.
4. **Giant Geode:** appears on the event stage on the Top Level; everyone hits it against a shared meter (60 hits for each player on the server, and never under 100, so a player alone still has work to do), and when it cracks the event ends and everyone who hit it gets a gem reveal and Sparks. If it runs out first, they are told it got away. It shows that it is done together: under its meter a pink line counts the miners who have hit it ("3 miners smashing!"), and each time another player hits it they glow pink for a moment, pink sparks fly off the rock on their side, and a "+1" rises over them.

**A new player is left alone at first.** Until they have claimed layer 1 quest 4 they get no meteor of their own and no Hyper Vein, and a server event still runs for the server but shows them no banner, chip or travel button. After that a player gets at least 90 s between the starts of any two of their own meteor, a Hyper Vein and a server event's banner, and no Hyper Vein within 60 s of a server event ending. A new player gets a meteor of their own about 5 minutes in, once past quest 4, when no server event is due.

## 10. Social

- **Rare finds:** Shiny plays a local beam and sting only. Golden triggers a local flash and camera push-in for the owner, plus one line in a small server ticker for everyone else (no banner). Prismatic and Cosmic show a full server banner (not chat).
- **Friend Boost:** +10% cash and +10% variant luck per friend in the server, each up to +30%.
- **Leaderboards:** three boards on the Top Level rank the players in this server only (at most six): no saving, no other servers, nothing bought or paid out. Each row is a place, the player's headshot, their name and the figure; the top row takes the board's colour (teal, gold, pink), and the player's own row keeps its usual fill with a gold edge and a gold name, so it never looks like a second winner.
  - **Deepest Mine:** deepest layer reached, counting layers done before a Recore, then Recores, then who this server saw get there first. The server keeps the highest layer it has seen for each player while they are in it, so a Recore never lowers it. The save only keeps the layers that were done, so a player who Recored before finishing their deepest layer and then rejoins shows one layer less: the figure is for this visit. The row shows a layer badge ("L5") in the layer's colour with the layer's name under the player's name, and a Recore icon with a count when above zero.
  - **Richest Miner:** all the cash ever earned (the lifetime figure a Recore pays Core Shards for), not the wallet, to two significant figures from $1,000 up, as prices are ($65K).
  - **Rarest Find:** the best thing in the player's Collection, by its sell value with its variant applied, highest first; ties go to the rarer variant, then to who this server saw find theirs first. So a plain Secret gem ($80,000) is above a Shiny Sunstone ($20). Rare variants count, and so do gems, plain or not. The row shows the item's icon with its variant's soft glow and mark, and its name; a player with no find yet shows a dash and sits at the bottom.
  - The server works the lists out (`src/shared/rules/Leaderboards.luau`) and sends them at most every 5 s and only when they change; clients draw them on each board's `Screen` and `Header` parts with one SurfaceGui each, and redraw only when new lists come.
- **Help drill:** hitting a neighbour's Hyper Vein benefits both players.
- No theft and no trading in v1.

## 11. Scope

Version 1 ships all six layers, Recore, Rush Quests, server events, and the Collection. If scope ever needs to be trimmed in a future pass, cut in this order: Cargo Tubes, boosted recipes, Rush Quests, Friend Boost, leaderboards. Never cut sections 4 through 7.
