# Deepbelt content v1

This document holds the content data for `src/shared/content`, for all six layers. Read it when authoring content tables, running balance simulations, or wiring quests and unlock progression.

Related docs: [Vision](../vision.md), [Game design](game-design.md), [Simulation spec](sim-spec.md), [UX spec](ux-spec.md), [Runtime architecture](runtime-architecture.md).

Everything here is data, not code: items, buildings, recipes, nodes, quests, and tuning constants live in plain Luau tables so numbers can be tuned without touching systems. Ids are stable strings; all player-facing text comes from `src/shared/content/Strings.luau`, keyed by id. Values marked `~` will be tuned by the balance simulator.

## 1. Items

| Id | Display name | Layer | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- | --- |
| `sunstone_ore` | Sunstone | 1 | ore | 2 | Drill / pickaxe on Sunstone node |
| `sunstone_bar` | Sun Bar | 1 | part | 8 | Forge: 1 `sunstone_ore` |
| `sporeglass_ore` | Glowspore | 2 | ore | 3 | Drill / pickaxe |
| `glowglass` | Glowglass | 2 | part | 11 | Forge: 1 `sporeglass_ore` |
| `geode` | Geode | 2 | geode | 2 | Drill on Geode node |
| `gem_common` .. `gem_rare` | Quartz, Jade, Sapphire | 2 | gem | 7 / 17 / 50 | Geode Cracker (`cracker`): 1 `geode`, weighted; or pickaxe on Geode node (every 6th hit, same weights) |
| `gem_epic` .. `gem_secret` | Amethyst, Diamond, Ruby, Opal | 3 | gem | 170 / 1,000 / 7,000 / 80,000 | The same, once layer 3 Core Quest 6 has unlocked rarer gems |
| `prism_ore` | Prism Ore | 3 | ore | 5 | Drill / pickaxe |
| `prism_lens` | Prism Crystal | 3 | part | 13 | Forge: 1 `prism_ore` |
| `sun_prism` | Solar Crown | 3 | product | 40 | Crafter (`assembler`): 1 `prism_lens` + 1 `prism_ore`; or, once layer 3 Core Quest 5 has unlocked Double Solar Crowns, 1 `prism_lens` + 1 `sunstone_bar` for 2 |
| `glow_lantern` | Prism Lantern | 3 | product | 57 | Crafter: 1 `prism_lens` + 1 `glowglass` |

**The first combined product is made on one floor.** A Solar Crown takes a Prism Crystal and a Prism Ore, both from layer 3: half a Drill's ore goes through a Forge and the other half straight in, each at a side of its own. Bringing things down from another floor comes next, with the Prism Lantern (layer 3 and the layer above it). Two recipes take things from layers that aren't next to each other. Double Solar Crowns, a boosted recipe that comes on layer 3's visit back to layer 1, takes Sun Bars two floors down, through an Item Lift from layer 1 to 2 and a second, in the next cell, from layer 2 to 3. It gives Sun Bars a use after layer 1. Double Starsteel, on layer 6's visit back to layer 1, takes Sun Bars down a Cargo Tube (section 9.3).

**Geode Cracker weights (per 10,000).** A Geode holds one of three gems at first (`crack_geode`). Layer 3 Core Quest 6 unlocks the rarer ones (`crack_geode_rare`, a boosted recipe): from then on every Geode, by machine or by hand, and every gem from a meteor or the Giant Geode, uses the second column. The Collection lists the four rarer gems under layer 3, so layer 2 shows three, and a gem's page shows one chance: the one Geodes crack with now, or for a gem they can't hold yet, the chance it will have.

| Id | Display name | Rarity | At first | Once unlocked |
| --- | --- | --- | --- | --- |
| `gem_common` | Quartz | Common | 6,300 | 6,000 |
| `gem_uncommon` | Jade | Uncommon | 2,650 | 2,500 |
| `gem_rare` | Sapphire | Rare | 1,050 | 1,000 |
| `gem_epic` | Amethyst | Epic | - | 400 |
| `gem_legendary` | Diamond | Legendary | - | 90 |
| `gem_mythic` | Ruby | Mythic | - | 9 |
| `gem_secret` | Opal | Secret | - | 1 |

**Item visuals:** ores are chunky glowing nuggets in the layer's glow colour; forged parts are clean bright shapes (bar, pane, lens); products are small "toy" objects with an emissive core. Give every item a distinct silhouette and colour so belts read at a glance.

## 2. Variants

| Variant | Multiplier~ | Base mean time between~ |
| --- | --- | --- |
| none | 1 | - |
| `shiny` (Shiny) | 10 | 90 s |
| `golden` (Golden) | 50 | 10 min |
| `prismatic` (Prismatic) | 500 | 100 min |
| `voidheart` (Cosmic) | 5,000 | 17 h |

Variants are rolled by the server on a per-plot clock (exponential waiting times scaled by the player's luck) and applied to a random active drill's next item (whatever it produces next, including a Bolt Crystal on a mixed vein). The guaranteed first Shiny is forced onto the next ore when layer-1 Core Quest 3 reaches 5 of 10 Sun Bars (`sunstone_bar`), so the player sees it ride through the Forge and keep its shine. A player who leaves before a Drill has dug it gets it on their next visit, once the title has gone and the Offline Vault has been collected. A Drill takes one variant at a time, so with more due than there are free Drills, the rest wait.

## 3. Buildings

| Id | Display name | Footprint | Cost~ | Unlock | Notes |
| --- | --- | --- | --- | --- | --- |
| `belt` | Belt | 1 x 1 | free | L1 quest 1 | Faster with [Belt Speed](#7-upgrade-tracks) |
| `drill` | Drill | 2 x 2 on node | L1 10, L2 1,700, L3 13,000, L4 43,000, L5 300,000, L6 3,100,000, each x1.15 per drill already owned on that layer | L1 quest 1 | Level 2 at L1 quest 8, Level 3 at L3 quest 5 |
| `forge` | Forge | 2 x 2 | L1 40, L2 850, L3 6,000, L4 18,000, L5 120,000, L6 1,300,000 | L1 quest 2 | 10 ticks per item at Level 1 (keeps up with two Level 1 Drills); Level 2 at L1 quest 7, Level 3 at L3 quest 7 |
| `splitter` | Splitter | 1 x 1 | free | L1 quest 5 | Shares a belt between two or three ways out, such as a second machine when one can't keep up |
| `bridge` | Bridge | 1 x 1 | free | L2 quest 1 | Also auto-placed by belt drags |
| `sorter` | Sorter | 1 x 1 | free | L2 quest 3 | Sends filtered item straight ahead; others split left/right. Takes out of a belt what the machine on it can't use |
| `cracker` | Geode Cracker | 2 x 2 | L1-L2 3,000, L3 13,000, L4 22,000, L5 180,000, L6 1,400,000 | L2 quest 2 | 10 ticks per geode at Level 1 (keeps up with two Level 1 Drills); Level 2 at L2 quest 6, Level 3 at L4 quest 4 |
| `cash_portal` | Cash Portal | 2 x 2 | 3,000 | L2 quest 4 | Extra seller |
| `lift` | Item Lift | 1 x 1 (two floors) | 1,700 | L3 quest 3 | Up or down |
| `assembler` | Crafter | 3 x 3 | L1-L3 32,000, L4 36,000, L5 360,000, L6 2,800,000 | L3 quest 2 | 10 ticks per craft at Level 1; Level 2 at L3 quest 4, Level 3 at L4 quest 3 |
| `generator` | Generator | 2 x 2 | 36,000 | L4 quest 2 | Burns fuel for a fixed plot-wide power boost; Level 2 at L4 quest 6, Level 3 at L6 quest 8 |
| `tube_in` | Tube Launcher | 1 x 1 | 300,000 | L6 quest 1 | Cargo Tube entrance; sends items on one of 8 colour channels |
| `tube_out` | Tube Catcher | 1 x 1 | 300,000 | L6 quest 1 | Cargo Tube exit; delivers items on matching colour channel (1 s transit) |

**Level upgrades:** going up to Level 2 costs 3x the building's base price, and from Level 2 to Level 3 costs 10x. Each doubles its speed, except Generators, whose tiers raise their power boost instead. The base price is the first one's on that layer, however many are owned.

**Logistics tiers:** Belt (`belt`), Splitter (`splitter`), Sorter (`sorter`), Bridge (`bridge`), Item Lift (`lift`), and Cargo Tubes (`tube_in`, `tube_out`) all share the belt tiers and speeds (Level 1 `24`, Level 2 `48`, Level 3 `96` units per tick) and change together, with [Belt Speed](#7-upgrade-tracks).

**Output edge:** A Drill or machine pushes its output along its whole front edge: the target in front of any front-row cell is a valid output (two cells for a 2 x 2 building, three for a 3 x 3). When several front targets exist, the building serves them round-robin with a persistent pointer, skipping targets that refuse this tick. Models show this as a tray along the front edge with one chevron per front cell. A centred chute on an even-width building cannot line up with a cell, and letting any front cell work is more forgiving for new players.

**Machines back up:** A machine takes only what one of its recipes uses, and only while it has room for it: three crafts' worth of each input. Anything else waits on the belt, and so does the line behind it, back to the Drills, which say **Jammed**. A Generator takes only fuel; the Core and Cash Portals take everything. A stopped machine says why, in words and with the item's picture: **Can't use** an item, or **Needs** an input. The fixes are a Splitter and a second machine, or a higher Level, for one that can't keep up, and a Sorter for a belt that carries something the machine can't use. The full rules are in [sim-spec](sim-spec.md#3-machines-and-recipes).

**Refunds:** removing any building refunds: for a type with scaling price (Drills), the current price of the last unit owned (price at `owned - 1`), so remove-then-rebuy is always free; for every other type, its price on that layer; plus every Level upgrade price paid on that building (nothing for logistics, as Belt Speed pays for all of theirs at once). No per-building price paid is stored. Downgrades do not exist; upgrades are refunded only by removing the building.

## 4. Floors

Each floor is 24 x 24 cells. The Core Drill (`core`, also called the Core) occupies `x` `10..13`, `z` `22..23`. The player lift pad occupies `x` `0..1`, `z` `22..23` (unbuildable).

Node layouts (2 x 2 each, origin cell listed; the positions live in `src/shared/content/Floors.luau`). Each layer has its own arrangement, in keeping with its theme and how its factory is built, so arriving on a new layer doesn't look like the last room recoloured. Layer 1 keeps the first node a short straight belt from the Core Drill; on deeper layers, the node in front of the Core stands at least six clear rows back from it, so there is room to put machines in.

- **Floor 1 (Sunstone Caves), an open fan:** Sunstone (`sunstone_ore`) at `(11, 17)` [tutorial node, directly in front of the Core Drill], `(6, 16)`, `(16, 16)`, `(3, 10)`, `(19, 7)`, `(12, 4, rich)`, `(1, 3)`, `(21, 3)`.
- **Floor 2 (Glowcap Hollow), groves:** a grove halfway down the left wall, another at the back right, and the geodes in an arc across the back. Glowspore (`sporeglass_ore`) at `(8, 12)`, `(5, 11)`, `(16, 8)`, `(2, 7)`, `(19, 4)`, `(13, 5, rich)`, `(0, 13)`, `(21, 10)`; Geode (`geode`) at `(6, 3)`, `(16, 1)`, `(10, 1)`.
- **Floor 3 (Prism Rift), a jagged rift:** nodes step down each wall at uneven heights, with the rich node in the back corner of the middle and the middle node pulled back from the Core. Prism Ore (`prism_ore`) at `(11, 14)`, `(4, 13)`, `(18, 12)`, `(4, 5)`, `(17, 4)`, `(9, 1, rich)`, `(1, 17)`, `(21, 17)`, `(0, 2)`, `(20, 1)`; Geode (`geode`) at `(1, 10)`, `(21, 10)`.
- **Floor 4 (Magma Falls), falls:** a zig-zag cascade down the left wall and a tight column down the right, with the Generators' row along the back left clear. Emberstone (`ember_ore`) at `(11, 11)`, `(12, 7, rich)`, `(3, 12)`, `(19, 14)`, `(7, 6)`, `(16, 6)`, `(0, 14)`, `(21, 16)`, `(2, 5)`, `(21, 5)`; Geode (`geode`) at `(0, 8)`, `(21, 12)`.
- **Floor 5 (Storm Vault), a ring:** the veins stand in a ring around the rich one, with the geodes at its top and the two side veins out against the walls. Mixed veins (`voltite_ore` and `bolt_crystal`) at `(11, 13)`, `(11, 7, rich)`, `(3, 10)`, `(19, 10)`, `(6, 4)`, `(16, 4)`, `(2, 15)`, `(20, 15)`, `(0, 6)`, `(22, 6)`; Geode (`geode`) at `(9, 1)`, `(13, 1)`.
- **Floor 6 (Star Core), a scattered constellation:** no two sides alike. Stardust (`stardust`) at `(13, 9)`, `(8, 5, rich)`, `(2, 6)`, `(21, 7)`, `(3, 11)`, `(19, 12)`, `(6, 1)`, `(16, 1)`, `(1, 17)`, `(22, 18)`; Geode (`geode`) at `(0, 2)`, `(19, 1)`.

## 5. Core Quests

| Layer | # | Requirement | Unlocks | Steps |
| --- | --- | --- | --- | --- |
| 1 | 1 | Sell 5 `sunstone_ore` | Drill, Belt | mine |
| 1 | 2 | Sell 20 `sunstone_ore` from a Drill (what the player carries doesn't count) | Forge | drill, belt, watch |
| 1 | 3 | Sell 10 `sunstone_bar` | Pickaxe Power goes on sale | forge, watch |
| 1 | 4 | Sell 100 `sunstone_bar` | Core Boost goes on sale | forge |
| 1 | 5 | Have 4 `drill` on the plot | Splitter | drill |
| 1 | 6 | Have 2 `forge` on the plot | Bigger Bag level 2 | forge |
| 1 | 7 | Sell 550 `sunstone_bar` | Forge Level 2 | forge |
| 1 | 8 | Have 2 `forge` at Level 2 or higher on the plot | Drill Level 2 | upgrade |
| 1 | 9 | Sell 1,500 `sunstone_bar` | **Breakthrough to layer 2** | forge |
| 2 | 1 | Sell 40 `sporeglass_ore` | Bridge |  |
| 2 | 2 | Sell 200 `glowglass` | Geode Cracker |  |
| 2 | 3 | Sell 10 gems (any) | Sorter | cracker |
| 2 | 4 | Sell 1,800 `sunstone_bar` | Cash Portal | floor |
| 2 | 5 | Sell 1,000 `glowglass` | Collection luck bonus, Belt Speed level 2 and 3 more Core Boost levels go on sale |  |
| 2 | 6 | Sell 180 gems (any) | Geode Cracker Level 2 |  |
| 2 | 7 | Sell 2,300 `glowglass` | **Breakthrough to layer 3** |  |
| 3 | 1 | Sell 60 `prism_ore` | Belt Speed level 3 goes on sale |  |
| 3 | 2 | Sell 150 `prism_lens` | Crafter |  |
| 3 | 3 | Sell 100 `sun_prism` | Item Lift | crafter |
| 3 | 4 | Sell 120 `glow_lantern` | Crafter Level 2 | lift |
| 3 | 5 | Sell 1,000 `sunstone_bar` | Drill Level 3, boosted recipe: Double Solar Crowns | floor |
| 3 | 6 | Sell 200 `sun_prism` | Rarer gems in Geodes |  |
| 3 | 7 | Sell 300 gems (any) | Forge Level 3 |  |
| 3 | 8 | Sell 800 `glow_lantern` | **Breakthrough to layer 4** |  |
| 4 | 1 | Sell 150 `ember_ore` | Pickaxe Power level 6 and Bigger Bag levels 7 and 8 go on sale |  |
| 4 | 2 | Sell 500 `ember_ingot` | Generator |  |
| 4 | 3 | Have 1 `generator` on the plot | Crafter Level 3 | generator |
| 4 | 4 | Sell 375 `heat_engine` | Geode Cracker Level 3 |  |
| 4 | 5 | Sell 5,000 `glowglass` | 7 more Core Boost levels go on sale | floor |
| 4 | 6 | Sell 3,000 `ember_ingot` | Generator Level 2 |  |
| 4 | 7 | Have 5 `generator` at Level 2 or higher on the plot | 10 more Core Boost levels go on sale | upgrade |
| 4 | 8 | Sell 1,000 `heat_engine` | **Recore**. Once there has been one, **Breakthrough to layer 5** instead |  |
| 5 | 1 | Sell 525 `voltite_ore` | 10 more Core Boost levels go on sale |  |
| 5 | 2 | Sell 400 `bolt_crystal` | Boosted recipe: double Volt Coils |  |
| 5 | 3 | Sell 1,900 `volt_coil` | 40 more Core Boost levels go on sale |  |
| 5 | 4 | Sell 75 `storm_battery` | Boosted recipe: triple Magma Cells |  |
| 5 | 5 | Sell 600 `magma_cell` | Pickaxe Power level 7 goes on sale | floor |
| 5 | 6 | Sell 3,000 gems (any) | (Sparks only) |  |
| 5 | 7 | Sell 4,800 `volt_coil` | 30 more Core Boost levels go on sale |  |
| 5 | 8 | Sell 1,100 `sun_prism` | Offline Vault level 4 goes on sale | floor |
| 5 | 9 | Sell 850 `storm_battery` | **Breakthrough to layer 6** |  |
| 6 | 1 | Sell 210 `stardust` | Cargo Tubes |  |
| 6 | 2 | Sell 600 `starsteel` | Pickaxe Power level 8 goes on sale |  |
| 6 | 3 | Sell 420 `pocket_star` | 70 more Core Boost levels go on sale |  |
| 6 | 4 | Sell 6,500 gems (any) | Hyper Veins twice as often |  |
| 6 | 5 | Sell 4,600 `sunstone_bar` | Boosted recipe: Double Starsteel | floor |
| 6 | 6 | Sell 4,500 `starsteel` | Offline Vault level 5 goes on sale |  |
| 6 | 7 | Sell 900 `pocket_star` | 40 more Core Boost levels go on sale |  |
| 6 | 8 | Sell 7,500 `starsteel` | Generator Level 3 |  |
| 6 | 9 | Have 7 `generator` at Level 3 or higher on the plot | 20 more Core Boost levels go on sale | upgrade |
| 6 | 10 | Sell 1,100 `pocket_star` | **Finale** |  |

Each breakthrough also pays Cash once: 4,550~ on reaching layer 2, 34,000~ on layer 3, 111,000~ on layer 4, 780,000~ on layer 5, and 8,000,000~ on layer 6. It buys two Drills and a Forge there. After a Recore, the breakthroughs pay again.

Each quest has one goal: `sell {item, count, by?}` (with `by = "belt"`, only what reaches a seller on a belt counts), `sellTag {tag, count}` (used for "any gem"), or `have {id, count, tier?}` (that many of a building on the plot, on any floor, at that Level or higher; it counts what stands now, so it can go down again until the quest is claimed). Any variant counts. Quests are strictly sequential within a layer, and only the deepest layer's quests are active. No quest asks for the same item as the one before it, except layer 1's fourth, which says so (`again`). **Steps** are what the quest card's line says, in order, until the game shows each done: see [the guide](ux-spec.md).

**Earlier floors:** from layer 2, each layer has one goal for something an earlier floor makes, sized so the player is still buying or upgrading for most of it: once that floor is fully built, a bigger goal is only waiting.

**After a Recore:** the goals on layers that were done before it are 30%~ of their size, rounded up, and a belt-only goal counts what the player carries too. A `have` goal stays the same size. The factory has to be bought again, so at full size the way back to layer 4 would take far longer than the 20 minutes it should; at 30% it takes about 15.

**Recore instead of a breakthrough:** layer 4's last quest offers the Recore until there has been one, and opens layer 5 from then on.

## 6. Hand tools

- **Pickaxe:** 1 ore per hit at start, `0.4 s` cooldown, works on any node on a floor you have unlocked (your own plot or public ledges). Starting backpack holds 10 items; walking within ~12 studs of a Core Drill intake or Cash Portal sells the lot. See [Upgrade tracks](#7-upgrade-tracks) for Pickaxe Power and Bigger Bag levels.
- **Hyper Vein:** every 4-6 minutes~ (one that falls due when it can't start, such as during a server event or in the `60 s` after one, is tried again every `45 s`, so they don't pile up) one node on your plot becomes a Hyper Vein for `60 s` (the node's glow breathes between its ore's colour and the vein's, with a ring of light, a beam rising from it, sparks, a pointer at the edge of the screen, and a chip with its hits and time). Each hit gives 3x the usual ore; the fifth hit overcharges every drill and machine on that floor x3 for `60 s`, and they glow and spin faster for as long. A neighbour can hit it too: their hits count towards the fifth, and they keep the ore. Layer 6 makes them come twice as often.
- **Rush Quests:** see [Rush Quests and server events](#65-rush-quests-and-server-events).
- **Geodes:** hitting a Geode node by hand cracks a geode on the spot every sixth hit and puts a random gem (using the same weights as the Geode Cracker) straight into the backpack with the full rarity reveal. Hand-mined geodes never enter the backpack as geodes, and there is no geode cracking at the Core Drill.
- **Mixed veins:** hitting a mixed-vein node by hand follows the same cycle as a Drill: every fourth hit gives the by-product (Bolt Crystals on layer 5) instead of the main ore.

### 6.5 Rush Quests and server events

The numbers are in `content/Events.luau`.

- **Rush Quests:** `270-330 s`~ after the last one's time ran out (or would have, if it was won early), an optional quest to sell N of the item the factory earns most from, in `180 s`. Only an item sold in each quarter of the last minute counts, so a rare drop sold once is never asked for, and every Gem counts as one item, "any Gem", valued as the cheapest Gem. It ends early on a Recore, and when nothing it asks for has sold for a minute; the client also clears one whose time is up even if the server's word is lost, and a player who rejoins never sees an old one. N is what the factory sold in the last minute, at that pace for the 3 minutes, times `0.95`, rounded up to a tidy number (at least `5`). An engaged player finishes it by keeping the factory running and pushing a little; one that runs out turns grey and says "Rush Quest missed" for `3 s`, with no penalty. Never in a new player's first `180 s`, nor while the guide is teaching layer 1, nor while an overcharge or Overdrive has the factory running fast or in the minute after, since that pace would ask for too many and pay too much. Pays Cash equal to `150 s` of the plot's income, rounded down to two figures from $1,000 up, and `3` Sparks.
- **Server events:** every `600 s`, the first `300 s` after the server starts, one of these at random, never the same twice in a row. Each pays `5` Sparks for taking part when it ends, with its own small notice: everyone in the server for Gold Rush and Overdrive, and those who hit something for the other two, but never anyone who already got the Giant Geode's prize. A player who wasn't told of the event is paid without the notice.

| Event | Lasts | What it does |
| --- | --- | --- |
| Gold Rush | 60-90 s | Variant luck x3 for everyone; the shaft tints gold and belts sparkle |
| Overdrive | 60-90 s | After a `3 s` charge, every drill and machine runs x2 (`speedPermille` `2000`); belts don't change |
| Meteor Shower | 75-90 s | `2` meteors on each of a plot's `3` deepest floors, for its owner, and `2` on each ledge down to the deepest any player has reached. A meteor takes `8` hits; each pays 4x the pickaxe's ore of the layer's ore, and every fourth a gem. They never land on a building, node, Core or lift pad, and go when it ends; in a meteor's last `15 s` its label counts down, and it goes in a puff that says it faded |
| Giant Geode | 75-90 s | A geode on the event stage on the Top Level that needs `60` hits for each player in the server, and at least `100`, so that it takes most of a minute alone and less a head in a crowd. It breaks open in `3` stages, a new one at each third of its meter, with a crack burst at each. When it cracks the event ends for everyone, and everyone who hit it gets `3` gems, sold on the spot, and `5` Sparks more. If time runs out first, those who hit it are told it got away, with their `5` Sparks for taking part |

- **How meteors look:** each falls as a burning rock, lands large, and breaks down to medium and then small as it's mined, one stage per third of its hits; its shards take the colour of its layer's ore. A new player's own starts medium.
- **A new player's meteor:** `300 s` into their first game, if they have claimed layer 1 quest 4, are no deeper than layer 2, and no server event is due within `60 s`, one meteor lands on their deepest floor for `120 s`. Once. Its label counts down its last `15 s`, so it doesn't vanish unexplained.

## 7. Upgrade tracks

| Track | Level | Effect | Price~ |
| --- | --- | --- | --- |
| Pickaxe Power | 1 | 1 ore per hit | start |
| Pickaxe Power | 2 | 2 ore per hit | 50 Cash, on sale from layer 1 Core Quest 3 |
| Pickaxe Power | 3 | 4 ore per hit | 250 Cash |
| Pickaxe Power | 4 | 8 ore per hit | 1,000 Cash |
| Pickaxe Power | 5 | 16 ore per hit | 3,000 Cash |
| Pickaxe Power | 6 | 24 ore per hit | 150,000 Cash, on sale from layer 4 Core Quest 1 |
| Pickaxe Power | 7 | 32 ore per hit | 3,000,000 Cash, on sale from layer 5 Core Quest 5 |
| Pickaxe Power | 8 | 36 ore per hit | 30,000,000 Cash, on sale from layer 6 Core Quest 2 |
| Bigger Bag | 1 | 10 slots | start |
| Bigger Bag | 2 | 20 slots | free, from layer 1 Core Quest 6 |
| Bigger Bag | 3 | 40 slots | 200 Cash |
| Bigger Bag | 4 | 80 slots | 1,500 Cash |
| Bigger Bag | 5 | 160 slots | 5,000 Cash |
| Bigger Bag | 6 | 320 slots | 40,000 Cash |
| Bigger Bag | 7 | 640 slots | 300,000 Cash, on sale from layer 4 Core Quest 1 |
| Bigger Bag | 8 | 1,280 slots | 3,000,000 Cash |
| Belt Speed | 1 | Level 1 belts | start |
| Belt Speed | 2 | Level 2 belts | 4,000 Cash, on sale from layer 2 Core Quest 5 |
| Belt Speed | 3 | Level 3 belts | 33,000 Cash, on sale from layer 3 Core Quest 1 |
| Core Boost | 1 | Everything sells at its normal price | start |
| Core Boost | 2 to 21 | +10% on everything sold for each level, up to +200% | see below, on sale from layer 1 Core Quest 4 |
| Core Boost | 22 to 24 | 3 more, up to +230% | on sale from layer 2 Core Quest 5, so that something is worth saving for from layer 2's end into layer 3 |
| Core Boost | 25 to 31 | 7 more, up to +300% | on sale from layer 4 Core Quest 5 |
| Core Boost | 32 to 41 | 10 more, up to +400% | on sale from layer 4 Core Quest 7 |
| Core Boost | 42 to 51 | 10 more, up to +500% | on sale from layer 5 Core Quest 1 |
| Core Boost | 52 to 91 | 40 more, up to +900% | on sale from layer 5 Core Quest 3 |
| Core Boost | 92 to 121 | 30 more, up to +1,200% | on sale from layer 5 Core Quest 7 |
| Core Boost | 122 to 191 | 70 more, up to +1,900% | on sale from layer 6 Core Quest 3 |
| Core Boost | 192 to 231 | 40 more, up to +2,300% | on sale from layer 6 Core Quest 7 |
| Core Boost | 232 to 251 | 20 more, up to +2,500% | on sale from layer 6 Core Quest 9 |
| Offline Vault | 1 | 50% rate, 8 h cap | start |
| Offline Vault | 2 | 60% rate, 10 h cap | 50 Sparks |
| Offline Vault | 3 | 75% rate, 12 h cap | 200 Sparks |
| Offline Vault | 4 | 85% rate, 16 h cap | 500 Sparks, on sale from layer 5 Core Quest 8 |
| Offline Vault | 5 | 100% rate, 24 h cap | 1,000 Sparks, on sale from layer 6 Core Quest 6 |

- **Belt Speed** is bought once for the whole plot. It brings every Belt, Bridge, Splitter, Sorter, Item Lift, and Cargo Tube (`tube_in`, `tube_out`) up to its Level, and new ones start at that Level. Belts are never upgraded one by one.
- **Core Boost** adds to itself (level 4 is +30%), then multiplies with Core Shards, Friend Boost, and events. It counts towards the offline rate. The prices are in [Upgrades.luau](../../src/shared/content/Upgrades.luau). Its 20 prices for layers 1 to 3, in Cash~: 100, 170, 260, 400, 600, 900, 1,300, 1,800, 2,600, 4,000, 5,500, 7,500, 10,000, 13,000, 17,000, 22,000, 30,000, 40,000, 55,000, and 75,000. Each later lot climbs from where the last one stopped, and faster at its end, so that a lucky rare find doesn't buy it all and leave nothing to save for:
  - **Layer 4:** 20 levels, from 130,000 to 1.2 million Cash~
  - **Layer 5:** 80 levels, from 1.2 million to 16 million Cash~, most of them a few percent apart. The last ten are the first ten of the layer 6 lot below.
  - **Layer 6:** 140 levels, from 15 million to 66 million Cash~, a little apart, and then the last ten from 75 million to 300 million. Its first ten go on sale with layer 5's.
  
  Layers 5 and 6 have so many because their goals take minutes each: with a level always a few seconds of income away, there is always something to buy.
- **Pickaxe Power** stops doubling at level 5. If it went on, mining by hand would soon earn more than the factory.

Cash-bought upgrade tracks (Pickaxe Power, Bigger Bag, Belt Speed, Core Boost) reset on Recore, but stay on sale. The Recore also empties the backpack (what it held goes with the run's Cash), so a bag filled under Bigger Bag never ends up over the size it goes back to. It also resets cash still waiting in the Offline Vault (it counts towards the Core Shards, then goes with the rest of the Cash). Offline Vault upgrades (bought with Sparks) are kept.

## 8. Currencies and Sparks rewards

Currencies use three ids: `cash` (Cash), `sparks` (Sparks, play-earned), and `shards` (Core Shards, from Recore).

| Source | Amount |
| --- | --- |
| First discovery of an item (Collection claim) | 5 Sparks |
| First Shiny / Golden / Prismatic / Cosmic of an item (Collection claim) | 5 / 15 / 50 / 250 Sparks |
| Core Quest complete | 3 Sparks (10 for a layer's last quest) |
| Finale | 500 Sparks, the first time only |
| Rush Quest complete | 3 Sparks, plus Cash equal to 150 s of current income |
| Giant Geode cracked | 5 Sparks, plus 3 gems |
| Taking part in a server event | 5 Sparks (not on top of the Giant Geode's) |

**Collection luck:** `+1%` variant luck per 10 Collection entries found, claimed or not: the same number as the Collection's `N/135` count (unlocked at layer 2 Core Quest 5). Claiming an entry pays Sparks only.

## 9. Layers 4-6

The ideas behind the last three layers. Their Core Quests, node layouts, and prices are in the sections above. Display names are chosen to avoid clashes with currencies (Sparks, Core Shards) and variants (Shiny).

Principles carried over from layers 1-3:

- One new verb per layer: **power** (layer 4), **by-products and boosted recipes** (layer 5), **cargo tubes** (layer 6).
- Each layer's headline product consumes the previous layer's headline product, keeping upper floors active and making Item Lifts and Cargo Tubes matter.
- Eight, nine and ten Core Quests, most of them unlocking something; ratios stay 1:1 and 2:1; raw ore always sells.
- Geode nodes appear on every floor so the Geode Cracker stays relevant.

### 9.1 Layer 4: Magma Falls — power

| Id | Display name | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- |
| `ember_ore` | Emberstone | ore | 20 | Drill / pickaxe on Emberstone node |
| `ember_ingot` | Ember Ingot | part | 50 | Forge: 1 `ember_ore` |
| `magma_cell` | Magma Cell | fuel | 80 | Crafter: 2 `ember_ore`; or, once layer 5 Core Quest 4 has unlocked triple Magma Cells, 1 `ember_ore` + 1 `bolt_crystal` for 3 |
| `heat_engine` | Blaze Engine | product | 375 | Crafter: 2 `ember_ingot` + 1 `glow_lantern` |

- **Recipes:** Forge melts 1 `ember_ore` into 1 `ember_ingot`. Crafter makes 1 `magma_cell` from 2 `ember_ore` (made on layer 4 itself so the first fuel needs no upper-floor feed; the cross-floor dependency sits in `heat_engine`, which needs Prism Lanterns (`glow_lantern`) brought down by Item Lift).
- **New building — Generator (`generator`, 2 x 2):** takes fuel from any side, and nothing else. Each Generator that currently holds fuel adds a fixed speed boost to every Drill and machine on the plot, summed and capped at `+100%`. The HUD power meter shows the current boost against the cap; building more of the factory never lowers it, and power never slows anything. Three tiers (each raises its boost instead of speed): Level 1 from layer 4 quest 2, Level 2 from layer 4 quest 6, Level 3 from layer 6 quest 8. Layer 4's seventh quest asks for five Generators at Level 2 and layer 6's ninth for seven at Level 3, so power is something the player sees grow just before a layer's last goal.
  - Numbers (`~`): cost `36,000`; per-Generator boost Level 1 `+5%`, Level 2 `+10%`, Level 3 `+15%` (cap `+100%`); `magma_cell` burns `20 s` (`200` ticks).
  - They sell for twice the ore that goes into one. Layer 5's fifth quest sends the player back here for Magma Cells, just after it unlocks triple Magma Cells: Bolt Crystals sent up an Item Lift from layer 5 into the Crafter that fuels the Generators, and a Cash Portal at the end of the Generators' belt for what they don't burn.
- **Pacing target (active player):** 24 to 38 min for layer 4; Recore 1 back to layer 4 in 20 min or less.

### 9.2 Layer 5: Storm Vault (needs Recore 1) — by-products and boosted recipes

| Id | Display name | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- |
| `voltite_ore` | Voltite | ore | 60 | Drill / pickaxe on mixed-vein node (3 of every 4 items) |
| `bolt_crystal` | Bolt Crystal | by-product / fuel | 85 | Drill / pickaxe on mixed-vein node (every 4th item) |
| `volt_coil` | Volt Coil | part | 150 | Forge: 1 `voltite_ore` |
| `storm_battery` | Storm Battery | product | 1,500 | Crafter: 2 `volt_coil` + 1 `heat_engine` |

- **Mixed veins:** layer 5's headline for every player is mixed veins and Bolt Crystal boosted recipes. Storm Vault ore nodes output a repeating cycle of three Voltite (`voltite_ore`) followed by one Bolt Crystal (`bolt_crystal`). Hand mining a mixed vein follows the same pattern (every fourth hit gives Bolt Crystals instead of Voltite). A variant roll lands on the drill's next item whatever it is, so a Bolt Crystal can be Shiny. A Forge can't use Bolt Crystals, so a mixed belt into a Forge stops at the first one, and the Forge says it **can't use** them. A Sorter set to Voltite in front of it sends the Voltite on and the Bolt Crystals aside, to a Generator, a boosted Crafter, or a Cash Portal. A Crafter making double Volt Coils uses both, so a mixed belt can feed it directly.
- **Sorter (`sorter`, 1 x 1, free, from layer 2 quest 3):** decides where Bolt Crystals go (boosted Crafters, Generators, or the Core). Sends one chosen filtered item (or `any_variant`) straight ahead and splits everything else left and right round-robin. Configured via a filter picker in build mode. Shares belt tiers.
- **Boosted recipes:** recipes that spend Bolt Crystals (`bolt_crystal`) to boost output. (Double Solar Crowns on layer 3, which spends a Sun Bar, is the one boosted recipe before layer 5: see [Items](#1-items).) They are locked until unlocked by their Core Quest (tracked in a per-plot unlocked-recipe set in the sim). When a machine has all inputs for an unlocked boosted recipe, it prefers that recipe over the plain one.
  - Crafter: 1 `voltite_ore` + 1 `bolt_crystal` -> 2 `volt_coil` (double Volt Coils, layer 5 quest 2)
  - Crafter: 1 `ember_ore` + 1 `bolt_crystal` -> 3 `magma_cell` (triple Magma Cells, layer 5 quest 4)
  - A Bolt Crystal is worth 85, so that both recipes at least double what goes in, like every other.
- **Generator fuel:** `bolt_crystal` burns `40 s` (`400` ticks)~ in any Generator.
- **Pacing target (active player):** 30 to 45 min.

### 9.3 Layer 6: Star Core (needs Recore 1) — cargo tubes and the finale

| Id | Display name | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- |
| `stardust` | Stardust | ore | 200 | Drill / pickaxe on Stardust node |
| `starsteel` | Starsteel | part | 500 | Forge: 1 `stardust`; or, once layer 6 Core Quest 5 has unlocked Double Starsteel, Crafter: 1 `stardust` + 1 `sunstone_bar` for 2 |
| `pocket_star` | Pocket Star | product (finale) | 6,250 | Crafter: 2 `starsteel` + 1 `storm_battery` |

- **New buildings — Cargo Tubes (`tube_in` Tube Launcher and `tube_out` Tube Catcher, each 1 x 1):** each building is set to one of eight colour channels (**Red**, **Orange**, **Yellow**, **Green**, **Cyan**, **Blue**, **Purple**, **Pink**); the ring on the model takes the channel colour. The Tube Launcher sucks an item up its glass tube with a whoosh, and it drops out of a Tube Catcher's tube on the same channel `1 s` (`10` ticks) later on any floor of the plot; nothing is drawn between them. Exits are served round-robin between a channel's Catchers, skipping any that cannot take the item this tick (like a Splitter); if none can, the item waits in the Launcher. Shares belt tiers for throughput, replacing multi-floor Item Lift chains. Each costs 300,000~.
- **Double Starsteel:** a boosted Crafter recipe, 1 `stardust` + 1 `sunstone_bar` -> 2 `starsteel`, unlocked by layer 6's fifth quest, the visit back to layer 1 for Sun Bars. The Sun Bars come down in a Cargo Tube: a Tube Launcher on layer 1 at the end of a Sun Bar belt, and a Tube Catcher on the same channel on layer 6 into the Crafter, with Stardust on another side. No other Crafter recipe takes Stardust, so a Crafter given Stardust alone holds it and waits for a Sun Bar.
- **Finale (layer 6 quest 10):** lights the player's personal **Star Beacon** monument on the Top Level (visible to everyone in the server), plays the biggest effect in the game, awards 500 Sparks~, and offers Recore 2 (more Core Shards, a bigger Core Drill, and each Recore after the finale raises the Star Beacon a tier — taller, brighter, new colour — for the whole server to see; no new layers in v1). The seven tiers are in `StarBeacon.luau`: height and width in studs, brightness, and colour. Each is a stocky tower, 40 studs high and 20 wide at tier 1 (2:1) up to 140 by 35 at tier 7 (4:1), and coloured all over: the glow is only an accent, the star stays gold, and tier 7 slowly cycles through the rainbow. Finishing layer 6 again after a Recore pays no more Sparks.
- **How the finale plays (about 11 s):** the Core Drill surges, the camera rises up the shaft to the Top Level, the Beacon comes up out of its base a segment at a time, and the star ignites with a shockwave and a burst of every gem colour. Everyone else in the server sees the Beacon rise and a banner naming the player. The camera comes back, and a card counts up the Sparks and offers Recore again; it goes by itself and never blocks anything. The finale can be skipped after 2 s, and with reduced motion the camera stays put and everything happens at once. The camera goes up and down by the open shaft, never through a floor or the Core Drill, over the machines and round the Lifts, whose tubes reach the ceiling (`juice/ShaftPath`, tested with up to 6 Lifts on a floor; past about 12 a tube can very rarely still be in the way, for under `0.2 s`), well out from the ledges, looking down as it goes so that no slab or ledge is seen from below. The Core Drill never fades in a scene, and the pad on the Top Level that rides home and every sign and button over a pad or an Item Lift are hidden for its length. A Recore plays a shorter one (about 7 s): the Core Drill's crown grows, and the Beacon grows one segment and takes its new colour. A tier-k Beacon has k segments.
- **The bigger Core Drill:** each of the first `5` Recores grows the Core Drill's crown on the Top Level a visible step (to 1.12, 1.22, 1.31, 1.39 and 1.46 times its size) and gives its glowing parts a new colour, with a collar of light round its widest ring (`Visuals.coreRecore`). It stands over the shaft, so it never covers a cell or the lift.
- **Pacing target (active player):** 35 to 60 min. Ten goals near the six-minute limit can't fill 40, and always having something to do comes first.

## 10. Tuning constants

| Constant | Value~ |
| --- | --- |
| Starting Cash | 0 |
| Offline earnings rate (base) | 50% |
| Offline earnings cap (base) | 8 h |
| Offline Vault minimum away time | 60 s |
| Most the last 2 minutes can raise the offline rate over the last 10 | x3 |
| Left out of the offline rate after an overcharge or Overdrive ends | 30 s |
| Collection luck bonus | +1% variant luck per 10 Collection entries found |
| Friend Boost per friend | +10% cash and +10% variant luck |
| Friend Boost maximum | +30% cash and +30% variant luck |
| Server event interval | 600 s |
| Hyper Vein interval | 240-360 s; one that can't start when it falls due is tried again every 45 s, and none starts within 60 s of a server event |
| Hyper Vein overcharge | x3 for 60 s |
| Rush Quest | 270-330 s after the last one's time was up, 180 s long, 95% of the last minute's pace, pays 150 s of income |
| Drill cost growth per owned drill on layer | 1.15 |
| Level upgrade cost multiplier | Level 2 3, Level 3 10 |
| Breakthrough Cash | Layer 2 4,550, layer 3 34,000, layer 4 111,000, layer 5 780,000, layer 6 8,000,000 |
| Power boost cap | +100% |
| Fuel | `magma_cell` 200 ticks, `bolt_crystal` 400 ticks |
| Recore shard constant `K` | 5,800,000, so that the first Recore gives about 14 Core Shards |
| Recores needed | 1 for layers 5 and 6 |
| Core Quest goals on layers done before a Recore | 30% of their size |

## 11. Not yet specified

Do not invent values for these items; ask for a design pass first:

- What Sparks (`sparks`) buy beyond the Offline Vault
- Cosmetics

## 12. Placeholder art

Everything in the factory, the caves and the menus has its own model or icon. The layers 4 to 6 buildings show their settings with their own parts: the Generator's flywheel and core while it has fuel, the Sorter's lens in its filter's colour (a clear white light for Rare finds, dim for none), and each tube's ring in its channel's colour, with the channel's number over it in build mode. The eight channel colours are in `Visuals.channels`.

Nothing is built from plain parts any more. The Star Beacon is stacked from three models (base, one segment per tier, and the crown with the star), tinted with its tier's colour; the meteors, the Giant Geode's three stages and the event stage have their own models too (kit 5). The crown that stood over a Hyper Vein (`hyper_vein_fx`) is no longer used: the vein now shows on the node itself.

Every interface icon that is not an item or a building is flat, in the style in [Interface icons](art-style.md#interface-icons): the pickaxe, Belt Speed, Core Boost, power (`bolt`), the Core, the Star Beacon, Shop, Recore, travel (layer travel notices) and the stuck line chip. The meteor, crown, coin, Collection book, bag, clock and broom are outlined renders of models. The guide's arrow, the hammer, bulb, trophy and raw ore, and the glyphs with an arrow or a slant in them (Move, Rotate, Undo, Upgrade, Skip, Next, Play and Pause) are flat art too. Only the glyphs that plain boxes and circles draw well are drawn from shapes: the gear, lock, list, bin, tick, cross, copy, friends and the three dots. Sparks have their own icon (`sparks`, a blue four-point star shard). The rarity and variant marks (`circle`, `triangle`, `diamond`, `hexagon`, `star`, `burst`, `heart` and the Shiny `sparkle`, also used for Rare finds) are art drawn in greys, so they take the colour they are shown in.
