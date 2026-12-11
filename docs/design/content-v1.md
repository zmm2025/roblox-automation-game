# Deepbelt content v1

This document holds the first-pass content data for `src/shared/content`: detailed tables for the layers 1-3 vertical slice and an outline for layers 4-6. Read it when authoring content tables, running balance simulations, or wiring quests and unlock progression.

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

Variants are rolled by the server on a per-plot clock (exponential waiting times scaled by the player's luck) and applied to a random active drill's next ore. The guaranteed first Shiny is forced onto the next ore when layer-1 Core Quest 3 reaches 5 of 30 Sun Bars (`sunstone_bar`), so the player sees it ride through the Forge and keep its shine.

## 3. Buildings

| Id | Display name | Footprint | Cost~ | Unlock | Notes |
| --- | --- | --- | --- | --- | --- |
| `belt` | Belt | 1 x 1 | free | L1 quest 1 | Faster with [Belt Speed](#7-upgrade-tracks) |
| `drill` | Drill | 2 x 2 on node | L1 10, L2 3,400, L3 20,000, each x1.15 per drill already owned on that layer | L1 quest 1 | Mk 2 at L1 quest 6, Mk 3 at L3 quest 4 |
| `forge` | Forge | 2 x 2 | L1 80, L2 1,700, L3 9,000 | L1 quest 2 | 20 ticks per item at Mk 1; Mk 2 at L2 quest 3, Mk 3 at L3 quest 5 |
| `bridge` | Bridge | 1 x 1 | free | L1 quest 5 | Also auto-placed by belt drags |
| `splitter` | Splitter | 1 x 1 | free | L2 quest 1 | |
| `cracker` | Geode Cracker (formerly Cracker) | 2 x 2 | 12,000 | L2 quest 2 | 20 ticks per geode at Mk 1 (1:1 with Mk 1 Drill); Mk 2 at L2 quest 6 |
| `cash_portal` | Cash Portal | 2 x 2 | 6,000 | L2 quest 4 | Extra seller |
| `lift` | Item Lift (formerly Lift) | 1 x 1 (two floors) | 5,000 | L3 quest 1 | Up or down |
| `assembler` | Crafter (formerly Assembler) | 3 x 3 | 65,000 | L3 quest 2 | 20 ticks per craft at Mk 1; Mk 2 at L3 quest 3 |
| `generator` | Generator | 2 x 2 | - | L4 | Outline only |
| `sorter` | Sorter | 1 x 1 | free | L5 | Outline only |

**Mk upgrades:** going up to Mk 2 costs 3x the building's base price, and from Mk 2 to Mk 3 costs 12x. Each doubles its speed. The base price is the first one's on that layer, however many are owned.

**Logistics tiers:** Belt (`belt`), Splitter (`splitter`), Sorter (`sorter`), Bridge (`bridge`), and Item Lift (`lift`) all share the belt tiers and speeds (Mk 1 `24`, Mk 2 `48`, Mk 3 `96` units per tick) and change together, with [Belt Speed](#7-upgrade-tracks).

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

Each breakthrough also pays Cash once: 9,100~ on reaching layer 2, and 53,000~ on reaching layer 3. It buys two Drills and a Forge there. Layer 4 pays nothing until it is designed. After a Recore, the breakthroughs pay again.

Quest kinds are `sell {item, count}` and `sellTag {tag, count}` (used for "any gem"). Any variant counts. Quests are strictly sequential within a layer, and only the deepest layer's quests are active.

## 6. Hand tools

- **Pickaxe:** 1 ore per hit at start, `0.4 s` cooldown, works on any node on a floor you have unlocked (your own plot or public ledges). Starting backpack holds 10 items; walking within ~12 studs of a Core Drill intake or Cash Portal sells the lot. See [Upgrade tracks](#7-upgrade-tracks) for Pickaxe Power and Bigger Bag levels.
- **Hyper Vein (formerly Rich Vein):** every 4-6 minutes~ one node on your plot becomes a Hyper Vein for `60 s` (bright pulsing glow, world arrow). Each hit gives 3x the usual ore; the fifth hit overcharges every drill and machine on that floor x3 for `40 s`.
- **Geodes:** hitting a Geode node by hand cracks a geode on the spot every sixth hit and puts a random gem (using the same weights as the Geode Cracker) straight into the backpack with the full rarity reveal. Hand-mined geodes never enter the backpack as geodes, and there is no geode cracking at the Core Drill.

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

- **Belt Speed** is bought once for the whole plot. It brings every Belt, Bridge, Splitter, Sorter, and Item Lift up to its Mk, and new ones start at that Mk. Belts are never upgraded one by one.
- **Core Boost** adds to itself (level 4 is +30%), then multiplies with Core Shards, Friend Boost, and events. It counts towards the offline rate. Its 15 prices, in Cash~: 100, 170, 290, 490, 830, 1,400, 2,300, 3,700, 6,000, 10,000, 20,000, 45,000, 120,000, 400,000, and 1,500,000. The last ones are steep so that a lucky rare find doesn't buy them all and leave nothing to save for.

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

## 9. Layers 4-6 outline

These layers will be detailed after the layers 1-3 vertical slice is proven:

- **Layer 4, Magma Falls (formerly Magma Works):** Emberstone (`ember_ore`), forged Ember Ingot (`ember_ingot`), fuel Magma Cell (`magma_cell`, made from `ember_ore` + `sporeglass_ore`) burned in Generators (`generator`) for a factory-wide speed boost, and product Blaze Engine (`heat_engine`). Quests end with the first Recore becoming available.
- **Layer 5, Storm Vault (needs Recore 1):** Voltite (`voltite_ore`), Volt Coil (`volt_coil`), Sorter (`sorter`), alternate recipes found as relics on public ledges, and product Storm Battery (`storm_battery`).
- **Layer 6, Star Core (needs Recore 1):** Stardust (`stardust`), Star Shard (`star_shard`), Cargo Tubes (outline item, not yet specified), finale product Pocket Star (`pocket_star`), and a visible end-of-run monument on the Top Rim (formerly the Rim).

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

- Layer 4 to 6 numbers (Generator cost, power, burn time, power draw, their machines, and recipes)
- Cargo Tubes
- Alternate recipes
- What Sparks (`sparks`) buy beyond the Offline Vault
- Cosmetics
