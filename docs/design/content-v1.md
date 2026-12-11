# Deepbelt content v1

This document holds the first-pass content data for `src/shared/content`: detailed tables for the layers 1-3 vertical slice and full structural specifications (with provisional numbers) for layers 4-6. Read it when authoring content tables, running balance simulations, or wiring quests and unlock progression.

Related docs: [Vision](../vision.md), [Game design](game-design.md), [Simulation spec](sim-spec.md), [UX spec](ux-spec.md), [Runtime architecture](runtime-architecture.md).

Everything here is data, not code: items, buildings, recipes, nodes, quests, and tuning constants live in plain Luau tables so numbers can be tuned without touching systems. Ids are stable strings; all player-facing text comes from `src/shared/content/Strings.luau`, keyed by id. Values marked `~` will be tuned by the balance simulator.

## 1. Items

| Id | Display name | Layer | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- | --- |
| `sunstone_ore` | Sunstone | 1 | ore | 2 | Drill / pickaxe on Sunstone node |
| `sunstone_bar` | Sun Bar | 1 | part | 8 | Forge: 1 `sunstone_ore` |
| `sporeglass_ore` | Glowspore (formerly Sporeglass) | 2 | ore | 8 | Drill / pickaxe |
| `glowglass` | Glowglass | 2 | part | 32 | Forge: 1 `sporeglass_ore` |
| `geode` | Geode | 2 | geode | 5 | Drill on Geode node |
| `gem_common` .. `gem_secret` | Cloud Quartz, Glow Jade, Sky Sapphire, Royal Amethyst, Solar Diamond, Dragon Ruby, Rainbow Heart | 2 | gem | 20 / 50 / 150 / 500 / 3,000 / 20,000 / 250,000 | Geode Cracker (`cracker`): 1 `geode`, weighted; or pickaxe on Geode node (every 6th hit, same weights) |
| `prism_ore` | Prism Ore (formerly Prism) | 3 | ore | 24 | Drill / pickaxe |
| `prism_lens` | Prism Lens | 3 | part | 64 | Forge: 1 `prism_ore` |
| `sun_prism` | Solar Crown | 3 | product | 180 | Crafter (`assembler`, formerly Assembler): 1 `prism_lens` + 2 `sunstone_bar` |
| `glow_lantern` | Prism Lantern | 3 | product | 260 | Crafter: 1 `prism_lens` + 1 `glowglass` |

**Geode Cracker weights (per 10,000):**

| Id | Display name | Rarity | Weight |
| --- | --- | --- | --- |
| `gem_common` | Cloud Quartz | Common | 6,000 |
| `gem_uncommon` | Glow Jade | Uncommon | 2,500 |
| `gem_rare` | Sky Sapphire | Rare | 1,000 |
| `gem_epic` | Royal Amethyst | Epic | 400 |
| `gem_legendary` | Solar Diamond | Legendary | 90 |
| `gem_mythic` | Dragon Ruby | Mythic | 9 |
| `gem_secret` | Rainbow Heart | Secret | 1 |

**Item visuals:** ores are chunky glowing nuggets in the layer's glow colour; forged parts are clean bright shapes (bar, pane, lens); products are small "toy" objects with an emissive core. Give every item a distinct silhouette and colour so belts read at a glance.

## 2. Variants

| Variant | Multiplier~ | Base mean time between~ |
| --- | --- | --- |
| none | 1 | - |
| `shiny` (Shiny) | 10 | 90 s |
| `golden` (Golden) | 50 | 10 min |
| `prismatic` (Prismatic) | 500 | 100 min |
| `voidheart` (Voidheart) | 5,000 | 17 h |

Variants are rolled by the server on a per-plot clock (exponential waiting times scaled by the player's luck) and applied to a random active drill's next item (whatever it produces next, including a Bolt Crystal on a mixed vein). The guaranteed first Shiny is forced onto the next ore when layer-1 Core Quest 3 reaches 5 of 30 Sun Bars (`sunstone_bar`), so the player sees it ride through the Forge and keep its shine.

## 3. Buildings

| Id | Display name | Footprint | Cost~ | Unlock | Notes |
| --- | --- | --- | --- | --- | --- |
| `belt` | Belt | 1 x 1 | free | L1 quest 1 | Faster with [Belt Speed](#7-upgrade-tracks) |
| `drill` | Drill | 2 x 2 on node | L1 10, L2 3,400, L3 20,000, each x1.15 per drill already owned on that layer | L1 quest 1 | Mk 2 at L1 quest 6, Mk 3 at L3 quest 4 |
| `forge` | Forge | 2 x 2 | L1 80, L2 1,700, L3 9,000 | L1 quest 2 | 20 ticks per item at Mk 1; Mk 2 at L2 quest 3, Mk 3 at L3 quest 5 |
| `bridge` | Bridge | 1 x 1 | free | L1 quest 5 | Also auto-placed by belt drags |
| `splitter` | Splitter | 1 x 1 | free | L2 quest 1 | |
| `cracker` | Geode Cracker (formerly Cracker) | 2 x 2 | 12,000 | L2 quest 2 | 20 ticks per geode at Mk 1 (1:1 with Mk 1 Drill); Mk 2 at L2 quest 6, Mk 3 at L4 quest 4 |
| `cash_portal` | Cash Portal | 2 x 2 | 6,000 | L2 quest 4 | Extra seller |
| `lift` | Item Lift (formerly Lift) | 1 x 1 (two floors) | 5,000 | L3 quest 1 | Up or down |
| `assembler` | Crafter (formerly Assembler) | 3 x 3 | 65,000 | L3 quest 2 | 20 ticks per craft at Mk 1; Mk 2 at L3 quest 3, Mk 3 at L4 quest 3 |
| `generator` | Generator | 2 x 2 | 60,000~ (L4) | L4 quest 1 | Burns fuel for a fixed plot-wide power boost; Mk 2 at L4 quest 6, Mk 3 at L6 quest 5 |
| `sorter` | Sorter | 1 x 1 | free | L5 quest 1 | Sends filtered item straight ahead; others split left/right |
| `tube_in` | Tube Launcher | 1 x 1 | TBD | L6 quest 1 | Cargo Tube entrance; sends items on one of 8 colour channels |
| `tube_out` | Tube Catcher | 1 x 1 | TBD | L6 quest 1 | Cargo Tube exit; delivers items on matching colour channel (1 s transit) |

**Mk upgrades:** going up to Mk 2 costs 3x the building's base price, and from Mk 2 to Mk 3 costs 12x. Each doubles its speed, except Generators, whose tiers raise their power boost instead. The base price is the first one's on that layer, however many are owned.

**Logistics tiers:** Belt (`belt`), Splitter (`splitter`), Sorter (`sorter`), Bridge (`bridge`), Item Lift (`lift`), and Cargo Tubes (`tube_in`, `tube_out`) all share the belt tiers and speeds (Mk 1 `24`, Mk 2 `48`, Mk 3 `96` units per tick) and change together, with [Belt Speed](#7-upgrade-tracks).

**Output edge:** A Drill or machine pushes its output along its whole front edge: the target in front of any front-row cell is a valid output (two cells for a 2 x 2 building, three for a 3 x 3). When several front targets exist, the building serves them round-robin with a persistent pointer, skipping targets that refuse this tick. Models show this as a tray along the front edge with one chevron per front cell. A centred chute on an even-width building cannot line up with a cell, and letting any front cell work is more forgiving for new players.

**Pass-through:** A machine passes along whatever it cannot use right now, out of its front edge. The content flag `passThrough` controls this per building type. It is on by default, so it applies to every machine in v1: Forge, Geode Cracker, Crafter, and Generator. Setting it to `false` makes a machine refuse the item instead.

**Refunds:** removing any building refunds: for a type with scaling price (Drills), the current price of the last unit owned (price at `owned - 1`), so remove-then-rebuy is always free; for every other type, its price on that layer; plus every Mk upgrade price paid on that building. No per-building price paid is stored. Downgrades do not exist; upgrades are refunded only by removing the building.

## 4. Floors

Each floor is 24 x 24 cells. The Core Drill (`core`, also called the Core) occupies `x` `10..13`, `z` `22..23`. The player lift pad occupies `x` `0..1`, `z` `22..23` (unbuildable).

Suggested node layouts (2 x 2 each, origin cell listed), arranged so the first node sits a short straight belt away from the Core Drill:

- **Floor 1 (Sunstone Caves):** Sunstone (`sunstone_ore`) at `(11, 17)` [tutorial node, directly in front of the Core Drill], `(6, 16)`, `(16, 16)`, `(4, 9)`, `(18, 9)`, `(11, 5, rich)`, `(2, 5)`, `(20, 5)`.
- **Floor 2 (Glowcap Hollow):** Glowspore (`sporeglass_ore`) at `(11, 16)`, `(5, 14)`, `(17, 14)`, `(3, 6)`, `(19, 6)`, `(11, 9, rich)`, `(1, 14)`, `(21, 14)`; Geode (`geode`) at `(7, 3)`, `(15, 3)`, `(11, 3)`.
- **Floor 3 (Prism Rift):** Prism Ore (`prism_ore`) at `(11, 16)`, `(4, 15)`, `(18, 15)`, `(6, 6)`, `(16, 6)`, `(11, 3, rich)`, `(1, 17)`, `(21, 17)`, `(2, 3)`, `(20, 3)`; Geode (`geode`) at `(2, 10)`, `(20, 10)`.

## 5. Core Quests (formerly Core Orders)

| Layer | # | Requirement | Unlocks |
| --- | --- | --- | --- |
| 1 | 1 | Sell 5 `sunstone_ore` | Drill, Belt |
| 1 | 2 | Sell 20 `sunstone_ore` | Forge |
| 1 | 3 | Sell 30 `sunstone_bar` | Pickaxe Power goes on sale |
| 1 | 4 | Sell 60 `sunstone_bar` | Core Boost goes on sale |
| 1 | 5 | Sell 120 `sunstone_bar` | Bridge, Bigger Bag level 2 |
| 1 | 6 | Sell 200 `sunstone_bar` | Drill Mk 2 |
| 1 | 7 | Sell 300 `sunstone_bar` | **Breakthrough to layer 2** |
| 2 | 1 | Sell 40 `sporeglass_ore` | Splitter |
| 2 | 2 | Sell 100 `glowglass` | Geode Cracker |
| 2 | 3 | Sell 12 gems (any) | Forge Mk 2 |
| 2 | 4 | Sell 300 `glowglass` | Cash Portal |
| 2 | 5 | Sell 40 gems (any) | Codex luck bonus, Belt Speed level 2 goes on sale |
| 2 | 6 | Sell 1,000 `glowglass` | Geode Cracker Mk 2 |
| 2 | 7 | Sell 1,300 `glowglass` | **Breakthrough to layer 3** |
| 3 | 1 | Sell 60 `prism_ore` | Item Lift |
| 3 | 2 | Sell 200 `prism_lens` | Crafter |
| 3 | 3 | Sell 45 `sun_prism` | Crafter Mk 2 |
| 3 | 4 | Sell 140 `glow_lantern` | Drill Mk 3 |
| 3 | 5 | Sell 180 `sun_prism` | Forge Mk 3 |
| 3 | 6 | Sell 500 `glow_lantern` | Belt Speed level 3 goes on sale |
| 3 | 7 | Sell 1,200 `glow_lantern` | **Breakthrough to layer 4** |

Each breakthrough also pays Cash once: 9,100~ on reaching layer 2, and 53,000~ on reaching layer 3. It buys two Drills and a Forge there. Breakthrough Cash for layers 4 to 6 is TBD in the balance pass. After a Recore, the breakthroughs pay again.

Quest kinds are `sell {item, count}` and `sellTag {tag, count}` (used for "any gem"). Any variant counts. Quests are strictly sequential within a layer, and only the deepest layer's quests are active.

## 6. Hand tools

- **Pickaxe:** 1 ore per hit at start, `0.4 s` cooldown, works on any node on a floor you have unlocked (your own plot or public ledges). Starting backpack holds 10 items; walking within ~12 studs of a Core Drill intake or Cash Portal sells the lot. See [Upgrade tracks](#7-upgrade-tracks) for Pickaxe Power and Bigger Bag levels.
- **Hyper Vein (formerly Rich Vein):** every 4-6 minutes~ one node on your plot becomes a Hyper Vein for `60 s` (bright pulsing glow, world arrow). Each hit gives 3x the usual ore; the fifth hit overcharges every drill and machine on that floor x3 for `40 s`.
- **Geodes:** hitting a Geode node by hand cracks a geode on the spot every sixth hit and puts a random gem (using the same weights as the Geode Cracker) straight into the backpack with the full rarity reveal. Hand-mined geodes never enter the backpack as geodes, and there is no geode cracking at the Core Drill.
- **Mixed veins:** hitting a mixed-vein node by hand follows the same cycle as a Drill: every fourth hit gives the by-product (Bolt Crystals on layer 5) instead of the main ore.

## 7. Upgrade tracks

| Track | Level | Effect | Price~ |
| --- | --- | --- | --- |
| Pickaxe Power | 1 | 1 ore per hit | start |
| Pickaxe Power | 2 | 2 ore per hit | 50 Cash, on sale from layer 1 Core Quest 3 |
| Pickaxe Power | 3 | 4 ore per hit | 250 Cash |
| Pickaxe Power | 4 | 8 ore per hit | 1,000 Cash |
| Pickaxe Power | 5 | 16 ore per hit | 5,500 Cash |
| Bigger Bag | 1 | 10 slots | start |
| Bigger Bag | 2 | 20 slots | free, from layer 1 Core Quest 5 |
| Bigger Bag | 3 | 40 slots | 200 Cash |
| Bigger Bag | 4 | 80 slots | 1,500 Cash |
| Bigger Bag | 5 | 160 slots | 10,000 Cash |
| Bigger Bag | 6 | 320 slots | 120,000 Cash |
| Belt Speed | 1 | Mk 1 belts | start |
| Belt Speed | 2 | Mk 2 belts | 8,000 Cash, on sale from layer 2 Core Quest 5 |
| Belt Speed | 3 | Mk 3 belts | 100,000 Cash, on sale from layer 3 Core Quest 6 |
| Core Boost | 1 | Everything sells at its normal price | start |
| Core Boost | 2 to 16 | +10% on everything sold for each level, up to +150% | see below, on sale from layer 1 Core Quest 4 |
| Offline Vault | 1 | 50% rate, 8 h cap | start |
| Offline Vault | 2 | 60% rate, 10 h cap | 50 Sparks |
| Offline Vault | 3 | 75% rate, 12 h cap | 200 Sparks |

- **Belt Speed** is bought once for the whole plot. It brings every Belt, Bridge, Splitter, Sorter, Item Lift, and Cargo Tube (`tube_in`, `tube_out`) up to its Mk, and new ones start at that Mk. Belts are never upgraded one by one.
- **Core Boost** adds to itself (level 4 is +30%), then multiplies with Core Shards, Friend Boost, and events. It counts towards the offline rate. Its 15 prices for layers 1 to 3, in Cash~: 100, 170, 290, 490, 830, 1,400, 2,300, 3,700, 6,000, 10,000, 20,000, 45,000, 120,000, 400,000, and 1,500,000. The last ones are steep so that a lucky rare find doesn't buy them all and leave nothing to save for. Layers 4, 5, and 6 each unlock 10 more Core Boost levels (prices TBD).
- **Further levels in layers 4 to 6:** Pickaxe Power, Bigger Bag, and Offline Vault (levels 4 and 5, priced in Sparks) gain additional levels through layer 4 to 6 Core Quests (numbers TBD; see [Not yet specified](#11-not-yet-specified)).

Cash-bought upgrade tracks (Pickaxe Power, Bigger Bag, Belt Speed, Core Boost) reset on Recore, but stay on sale. Offline Vault upgrades (bought with Sparks) are kept.

## 8. Currencies and Sparks rewards

Currencies use three ids: `cash` (Cash), `sparks` (Sparks, play-earned), and `shards` (Core Shards, from Recore).

| Source | Amount |
| --- | --- |
| First discovery of an item (Codex claim) | 5 Sparks |
| First Shiny / Golden / Prismatic / Voidheart of an item (Codex claim) | 5 / 15 / 50 / 250 Sparks |
| Core Quest complete | 3 Sparks (10 for a layer's last quest) |
| Rush Quest complete | 3 Sparks, plus Cash equal to 60 s of current income |
| Taking part in a server event | 5 Sparks |

**Codex luck:** `+1%` variant luck per 10 Codex entries claimed (unlocked at layer 2 Core Quest 5).

## 9. Layers 4-6

Structure, ids, and unlock order are decided here; all numbers marked `~` are provisional first guesses to be tuned in the balance pass after layers 1-3 are retuned. Display names are chosen to avoid clashes with currencies (Sparks, Core Shards) and variants (Shiny).

Principles carried over from layers 1-3:

- One new verb per layer: **power** (layer 4), **by-products and boosted recipes** (layer 5), **cargo tubes** (layer 6).
- Each layer's headline product consumes the previous layer's headline product, keeping upper floors active and making Item Lifts and Cargo Tubes matter.
- Seven Core Quests per layer, each unlocking something; ratios stay 1:1 and 2:1; raw ore always sells.
- Geode nodes appear on every floor so the Geode Cracker stays relevant.

### 9.1 Layer 4: Magma Falls (formerly Magma Works) — power

| Id | Display name | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- |
| `ember_ore` | Emberstone | ore | 80 | Drill / pickaxe on Emberstone node |
| `ember_ingot` | Ember Ingot | part | 200 | Forge: 1 `ember_ore` |
| `magma_cell` | Magma Cell | fuel | 150 | Crafter: 2 `ember_ore` |
| `heat_engine` | Blaze Engine | product | 1,500 | Crafter: 2 `ember_ingot` + 1 `glow_lantern` |

- **Recipes:** Forge melts 1 `ember_ore` into 1 `ember_ingot`. Crafter makes 1 `magma_cell` from 2 `ember_ore` (made on layer 4 itself so the first fuel needs no upper-floor feed; the cross-floor dependency sits in `heat_engine`, which needs Prism Lanterns (`glow_lantern`) brought down by Item Lift).
- **New building — Generator (`generator`, 2 x 2):** takes fuel from any side like a machine and passes everything else out of its front edge. Each Generator that currently holds fuel adds a fixed speed boost to every Drill and machine on the plot, summed and capped at `+50%`. The HUD power meter shows the current boost against the cap; building more of the factory never lowers it, and power never slows anything. Three tiers (each raises its boost instead of speed): Mk 1 from layer 4 quest 1, Mk 2 from layer 4 quest 6, Mk 3 from layer 6 quest 5.
  - Provisional numbers (`~`): cost `60,000` on layer 4; per-Generator boost Mk 1 `+5%`, Mk 2 `+10%`, Mk 3 `+15%` (cap `+50%`); `magma_cell` burns `20 s` (`200` ticks).
- **Floor nodes:** 10 Emberstone (`ember_ore`) nodes (one rich), 2 Geode (`geode`) nodes. Exact coordinates TBD.
- **Core Quest unlock order (7 quests, item counts TBD):**
  1. Generator (`generator`)
  2. Next Pickaxe Power and Bigger Bag levels
  3. Crafter (`assembler`) Mk 3
  4. Geode Cracker (`cracker`) Mk 3
  5. 10 more Core Boost levels
  6. Generator (`generator`) Mk 2
  7. **Recore becomes available** (layers 5 and 6 require Recore 1)
- **Pacing target (active player, provisional):** 25 to 35 min for layer 4; Recore 1 back to layer 4 in 20 min or less.

### 9.2 Layer 5: Storm Vault (needs Recore 1) — by-products and boosted recipes

| Id | Display name | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- |
| `voltite_ore` | Voltite | ore | 250 | Drill / pickaxe on mixed-vein node (3 of every 4 items) |
| `bolt_crystal` | Bolt Crystal | by-product / fuel | 400 | Drill / pickaxe on mixed-vein node (every 4th item) |
| `volt_coil` | Volt Coil | part | 600 | Forge: 1 `voltite_ore` |
| `storm_battery` | Storm Battery | product | 6,000 | Crafter: 2 `volt_coil` + 1 `heat_engine` |

- **Mixed veins:** layer 5's headline for every player is mixed veins and Bolt Crystal boosted recipes. Storm Vault ore nodes output a repeating cycle of three Voltite (`voltite_ore`) followed by one Bolt Crystal (`bolt_crystal`). Hand mining a mixed vein follows the same pattern (every fourth hit gives Bolt Crystals instead of Voltite). A variant roll lands on the drill's next item whatever it is, so a Bolt Crystal can be Shiny. Because machines pass along what they cannot use, a mixed belt works without a Sorter.
- **New building — Sorter (`sorter`, 1 x 1, free):** the optional control tool that lets a player decide where Bolt Crystals go (boosted Crafters, Generators, or the Core) instead of whichever machine meets them first. Sends one chosen filtered item (or `any_variant`) straight ahead and splits everything else left and right round-robin. Configured via a filter picker in build mode. Shares belt tiers.
- **Boosted recipes (replaces relics on public ledges for v1):** recipes that spend Bolt Crystals (`bolt_crystal`) to boost output. They are locked until unlocked by their Core Quest (tracked in a per-plot unlocked-recipe set in the sim, planned). When a machine has all inputs for an unlocked boosted recipe, it prefers that recipe over the plain one.
  - Crafter: 1 `voltite_ore` + 1 `bolt_crystal` -> 2 `volt_coil` (double Volt Coils, layer 5 quest 2)
  - Crafter: 1 `ember_ore` + 1 `bolt_crystal` -> 3 `magma_cell` (triple Magma Cells, layer 5 quest 4)
- **Generator fuel:** `bolt_crystal` burns `40 s` (`400` ticks)~ in any Generator.
- **Floor nodes:** 10 mixed-vein nodes (one rich), 2 Geode (`geode`) nodes. Exact coordinates TBD.
- **Core Quest unlock order (7 quests, item counts TBD):**
  1. Sorter (`sorter`)
  2. Boosted recipe: double Volt Coils (`volt_coil`)
  3. 10 more Core Boost levels
  4. Boosted recipe: triple Magma Cells (`magma_cell`)
  5. Next Pickaxe Power level
  6. Offline Vault level 4 (priced in Sparks)
  7. **Breakthrough to layer 6**
- **Pacing target (active player, provisional):** 35 to 45 min.

### 9.3 Layer 6: Star Core (needs Recore 1) — cargo tubes and the finale

| Id | Display name | Kind | Base value~ | Made by |
| --- | --- | --- | --- | --- |
| `stardust` | Stardust | ore | 800 | Drill / pickaxe on Stardust node |
| `starsteel` | Starsteel (formerly `star_shard`, Star Shard) | part | 2,000 | Forge: 1 `stardust` |
| `pocket_star` | Pocket Star | product (finale) | 25,000 | Crafter: 2 `starsteel` + 1 `storm_battery` |

- **New buildings — Cargo Tubes (`tube_in` Tube Launcher and `tube_out` Tube Catcher, each 1 x 1):** each building is set to one of eight colour channels (**Red**, **Orange**, **Yellow**, **Green**, **Cyan**, **Blue**, **Purple**, **Pink**); the ring on the model takes the channel colour. The Tube Launcher sucks an item up its glass tube with a whoosh, and it drops out of a Tube Catcher's tube on the same channel `1 s` (`10` ticks) later on any floor of the plot; nothing is drawn between them. Exits are served round-robin between a channel's Catchers, skipping any that cannot take the item this tick (like a Splitter); if none can, the item waits in the Launcher. Shares belt tiers for throughput, replacing multi-floor Item Lift chains. Cost TBD in the balance pass.
- **Floor nodes:** 10 Stardust (`stardust`) nodes (one rich), 2 Geode (`geode`) nodes. Exact coordinates TBD.
- **Core Quest unlock order (7 quests, item counts TBD):**
  1. Cargo Tubes (`tube_in`, `tube_out`)
  2. Final Pickaxe Power level
  3. 10 more Core Boost levels
  4. Hyper Veins twice as often
  5. Generator (`generator`) Mk 3
  6. Offline Vault level 5 (priced in Sparks)
  7. **Finale:** lights the player's personal **Star Beacon** monument on the Top Rim (visible to everyone in the server), plays the biggest effect in the game, awards a large Sparks sum (TBD), and offers Recore 2 (more Core Shards, a bigger Core Drill, and each Recore after the finale raises the Star Beacon a tier — taller, brighter, new colour — for the whole server to see; no new layers in v1).
- **Pacing target (active player, provisional):** 45 to 60 min.

## 10. Tuning constants

| Constant | Value~ |
| --- | --- |
| Starting Cash | 0 |
| Offline earnings rate (base) | 50% |
| Offline earnings cap (base) | 8 h |
| Codex luck bonus | +1% variant luck per 10 Codex entries claimed |
| Friend Boost per friend | 10% |
| Friend Boost maximum | 30% |
| Server event interval | 600 s |
| Hyper Vein (formerly rich vein) interval | 240-360 s |
| Drill cost growth per owned drill on layer | 1.15 |
| Mk upgrade cost multiplier | Mk 2 3, Mk 3 12 |
| Breakthrough Cash | Layer 2 9,100, layer 3 53,000 |
| Recore shard constant `K` | 2,500,000. Meant to make the first Recore give ~15 Core Shards, but needs choosing again: layer 3 alone now earns enough for about 13 |

## 11. Not yet specified

Do not invent values for these items; ask for a design pass first:

- Final balanced numbers for layers 4 to 6 (item values, Core Quest counts, breakthrough Cash, building prices on layers 4 to 6 including Cargo Tubes, Generator boost values and fuel burn times, Core Boost prices for the extra levels unlocked on layers 4 to 6, Pickaxe Power and Bigger Bag levels unlocked on layers 4 to 6, and finale Sparks reward)
- Offline Vault levels 4 and 5 (rate, cap, and Sparks price)
- Exact node coordinates for floors 4 to 6
- What Sparks (`sparks`) buy beyond the Offline Vault
- Cosmetics

## 12. Pending copy changes

Strings in `src/shared/content/Strings.luau` to update in a later code pass:

- Rename `star_shard` to `starsteel` (Starsteel).
- Update layer 5's subtitle (currently mentions hidden ancient blueprints).
- Update `generator.desc` so it covers Bolt Crystals as well as Magma Cells.
- Update `sorter.desc` to match the sim (chosen item goes straight ahead; everything else splits left and right).
