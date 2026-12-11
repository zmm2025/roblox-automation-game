# Deepbelt simulation spec

This document is the authoritative behaviour specification for `src/shared/sim`, covering grid space, lanes, buildings, recipes, selling, plot modifiers, commands, performance budgets, and required tests. Read it before implementing or changing simulation logic, client item rendering, or server state reconciliation.

Related docs: [Vision](../vision.md), [Game design](game-design.md), [UX spec](ux-spec.md), [Content v1](content-v1.md), [Runtime architecture](runtime-architecture.md).

`src/shared/sim` is pure Luau, integer-only, deterministic, and uses no Roblox APIs. The server runs it as the source of truth for money; clients run the same module from the same commands purely to draw items. Anything not specified here is the implementer's choice, provided the tests in [Required tests](#9-required-tests) pass.

## 1. Space and time

- **Tick:** 10 Hz. All durations are integer ticks. Never read a wall clock inside the sim.
- **Plot:** a stack of floors. Floor `f` is 1-based (`1` = top layer). A plot starts with floor 1 and gains floors through the `UnlockFloor` command.
- **Floor grid:** 24 x 24 cells, with `x` and `z` in `0..23`, addressed as cell `(x, z)`. One cell equals 4 studs, which equals **240 units**.
- **Directions:** `0 = North (-z)`, `1 = East (+x)`, `2 = South (+z)`, `3 = West (-x)`. A building's `rot` (`0..3`) rotates its local layout clockwise in 90-degree steps. Local "front" is North at `rot = 0`.
- **Core Drill (`core`, also called the Core):** a fixed, non-removable seller occupying cells `x` `10..13`, `z` `22..23` on every unlocked floor. It accepts items from any adjacent belt pointing into it.
- **Nodes:** each floor has fixed ore nodes (2 x 2 cells) defined by content data: `{x, z, oreItem, richness}`. Drills can only be placed directly on a node. Nothing else can be placed on node cells.
  - **Node yield cycle (not yet in the code):** Planned: a node may define a repeating yield cycle `items = { itemId, ... }` instead of a single `oreItem` (for example, three `voltite_ore` followed by one `bolt_crystal`). A Drill on a cycled node tracks a deterministic per-drill step index starting at `1`, advancing by `1` on each produced item and wrapping around `#items`. The index is saved in snapshots and resets if the Drill is removed or moved.
- **Blocked cells:** content data may mark cells unbuildable (such as pillars or the player lift pad). Later a floor can have locked regions that an `ExpandFloor` command opens, so design for a per-cell "buildable" mask.

## 2. Buildings

Every building has the shape `{id, typeId, floor, x, z, rot, tier, config}`:

- `(x, z)` is the footprint origin after rotation (the minimum `x` and `z` of the footprint).
- `id` is unique per plot and assigned by the server (never reused within a session).
- `tier` is the Mk level (`1..n`).
- `config` is a `u16` whose meaning depends on `typeId`.

Footprints must be in bounds, on buildable cells, and non-overlapping. Placement validation lives in a pure shared function used by both the client ghost and the server:

```luau
canPlace(plot, typeId, floor, x, z, rot) -> (ok, reasonCode)
```

### 2.1 Lanes

A **lane** is a 1-D track of length `L` units with one entry (position `0`) and one exit (position `L`). Items on a lane have an integer position and never overlap: consecutive items keep at least `S = 120` units apart. A lane has a speed `v` units per tick (`v <= S`).

Each tick, lanes are processed in **downstream-first order** (a lane runs after the thing it feeds). For each lane, walking from the lead item backwards:

1. The lead item advances by `v`, stopping at `L`. If it would pass `L`, it tries to **hand off** to the lane's target (see [Handoff targets and feeders](#22-handoff-targets-and-feeders)), carrying any leftover distance. If the target refuses, it waits at `L`.
2. Every other item advances by `v`, staying at least `S` units behind the item ahead.

A lane **accepts** an entering item only if the lane is empty or its rearmost item is past position `S`. The item enters at its carried leftover distance (a full `v` when it comes out of a drill or machine), cut down if needed to stay `S` units behind the rearmost item. It never enters at exactly `0`, so a stalled cell holds exactly 2 items, and a lane of any Mk carries one item per `S` units.

Recompute lane processing order whenever the layout changes. The order must be a deterministic function of the layout only (break cycles at the first building by floor, then `z`, then `x`) and must not depend on table iteration order.

Throughput check: a lane with `v = 24` carries 2 items per second (120 per minute).

### 2.2 Handoff targets and feeders

The **target** of a lane is whatever occupies the cell its exit faces: another lane's entry, a machine, a seller, or nothing (items wait at the end and never fall off). When several feeders compete for the same entry in one tick, the receiver serves them **round-robin** with a persistent pointer so no feeder starves.

### 2.3 Building types

| Type | Footprint | Behaviour |
| --- | --- | --- |
| **Belt** (`belt`) | 1 x 1 | One lane, `L = 240`, exit faces `rot`. Accepts entries from the three other sides (back and both sides; side-loading is how belts merge). Speed by tier: Mk 1 (formerly Mk1) `24`, Mk 2 `48`, Mk 3 `96` units/tick. |
| **Splitter** (`splitter`) | 1 x 1 | One lane, `L = 240`, entry at the back. At the exit it chooses among front, left, and right outputs that have a valid target, round-robin, skipping targets that refuse this tick. If none accepts, the item waits. Shares belt tiers and speeds. |
| **Sorter** (`sorter`) | 1 x 1 | A splitter with a filter: an item id (or `any_variant`), stored as an id in saved layouts. Without one, it works as a Splitter. Matching items go front; others go left and right round-robin. If a required side has no target, the item waits. Shares belt tiers and speeds. |
| **Bridge** (`bridge`) | 1 x 1 | Two independent crossing lanes: lane A runs along `rot` and lane B runs perpendicular. Lane B's direction is inferred at layout time from which perpendicular neighbour feeds it (default `rot + 1` if ambiguous). Shares belt tiers and speeds. |
| **Item Lift** (`lift`, formerly Lift) | 1 x 1 on floor `f` and the same cell on floor `f + dir` (`config` bit 0: `0` = down, `1` = up); both cells must be free | One lane, `L = 1200`, entry at the back on the source floor, exit at the front on the destination floor. Shares belt tiers and speeds. The `1200`-unit length across a 48-stud floor gap is intentional: lifts read as fast elevators (items move about 2.4x belt speed on screen). |
| **Tube Launcher** (`tube_in`, not yet in the code) | 1 x 1 | Planned: Cargo Tube entrance. Configured with a channel `1..8` in `config` (set through `Configure`). One input lane sharing belt tiers and speeds; an item leaving the lane enters a `10`-tick (`1 s`) transit delay and hands off to a **Tube Catcher** (`tube_out`) on the same channel on any floor of the plot, round-robin across matching Catchers with a persistent per-channel pointer (deterministic order by floor, `z`, `x`), skipping any Catcher that cannot accept the item this tick (exactly like a Splitter). If no Catcher can accept it, the item waits in the Launcher without loss. |
| **Tube Catcher** (`tube_out`, not yet in the code) | 1 x 1 | Planned: Cargo Tube exit. Configured with a channel `1..8` in `config` (set through `Configure`). Receives items from any **Tube Launcher** (`tube_in`) on the same channel and pushes them onto its output lane, sharing belt tiers and speeds. |
| **Drill** (`drill`) | 2 x 2, on a node | Every `period` ticks produces one `oreItem` (or the next item in a cycled node's `items`, planned) into a 1-item output buffer, then pushes it to a target along its front edge (see Ports). Behind a full buffer it keeps working until one more item is ready, then waits without loss. `period` by tier: Mk 1 `20`, Mk 2 `10`, Mk 3 `5`; a rich node halves `period` (round up). |
| **Seller** (`cash_portal` and Core Drill, `core`) | 2 x 2 (Core Drill 4 x 2) | Accepts any item from any adjacent feeder, always. See [Selling and counters](#4-selling-and-counters). |
| **Machine** (Forge (`forge`), Crafter (`assembler`, formerly Assembler), Geode Cracker (`cracker`, formerly Cracker), ...) | Per content data | See [Machines and recipes](#3-machines-and-recipes). |
| **Generator** (`generator`) | 2 x 2 | Burns fuel items to add a fixed plot-wide speed boost, and passes everything else through like a machine. Planned tiers and fuel table in [Plot modifiers](#5-plot-modifiers). |

**Logistics tiers:** Belt (`belt`), Splitter (`splitter`), Sorter (`sorter`), Bridge (`bridge`), Item Lift (`lift`), and (planned) Cargo Tubes (`tube_in`, `tube_out`) all share the belt tiers and speeds (Mk 1 `24`, Mk 2 `48`, Mk 3 `96` units/tick) and change together, with the Belt Speed upgrade (see [Content v1](content-v1.md#7-upgrade-tracks)).

**Ports:** A Drill, machine, or Generator pushes its output along its whole front edge: the target in front of any front-row cell is a valid output (two cells for a 2 x 2 building, three for a 3 x 3). When several front targets exist, the building serves them round-robin with a persistent pointer, skipping targets that refuse this tick. Models show this as a tray along the front edge with one chevron per front cell. A centred chute on an even-width building cannot line up with a cell, and letting any front cell work is more forgiving for new players. Machines and sellers accept input from any Belt, Splitter, Sorter, Bridge, Item Lift, or (planned) Tube Catcher exit that faces any other perimeter cell. This keeps hooking machines up forgiving.

## 3. Machines and recipes

Content data defines recipes with the shape `{machineType, inputs = {{item, n}, ...}, outputs = {{item, n}}, ticks}`. The player never needs to choose a recipe on a machine.

- **Unlocked recipes (not yet in the code):** Planned: a recipe may be flagged as locked by default (used for boosted recipes). Each plot keeps a set of unlocked recipe ids (saved in snapshots), updated via the `UnlockRecipe` command. A machine only considers recipes that are unlocked by default or present in the plot's unlocked-recipe set.
- **Input buffers:** per item type, capacity `2 x` the amount the recipe needs (minimum `2`).
- **Accepting an item:** a machine takes an incoming item into its input buffers if some unlocked recipe for this machine type contains that item together with every item type already in its buffers, and that item's buffer is not full.
- **Passing an item through:** a machine that cannot take an item into its input buffers right now moves it, unchanged, into its output buffer instead, and it leaves along the front edge like a product. Only when the output buffer has no room either does the machine refuse, and the feeder waits. A line of machines therefore never jams on what it carries: each machine uses what it can and passes the rest on. The per-type content flag `passThrough` (on by default) turns this off for a machine that should refuse instead.
- **Stale input flush (not yet in the code):** Planned: a machine that has sat idle for 50 ticks holding inputs that cannot complete a recipe, while passing other items through, sends those held inputs out of its output too, so a stray leftover never stops it from switching recipes.
- **Starting a craft:** when idle and its output buffer has room, the machine starts the first unlocked recipe (in content order, preferring the recipe it ran last) whose inputs are all present. Planned for boosted recipes: a machine prefers an unlocked boosted recipe whose inputs are all present over a plain recipe. Inputs are consumed at the start.
- **Progress:** each tick adds the plot's current speed in per-mille (see [Plot modifiers](#5-plot-modifiers)) to the work counter; a craft completes at `ticks x 1000`. Leftover work carries into the next craft if it starts right away. The building's tier scales its speed, whatever the recipe: Mk 1 x1, Mk 2 x2, Mk 3 x4.
- **Output buffer:** capacity `2` items, shared by products and passed items, first in first out; pushed to the output target one per tick when accepted. The craft under way keeps its place, so passed items never hold up a product.
- **Variants pass through:** the output's variant is the highest variant among the consumed inputs.
- **Random outputs (Geode Cracker):** a recipe may list a weighted table instead of fixed outputs. The roll uses a counter-based hash of `(plotSeed, buildingId, craftCount)` so every client gets the same result. Weights are fixed content data.
- **Status flags (for the view):** `Working`, `IdleNoInput`, `BlockedOutput` (idle behind a full output buffer), and `WrongItem` (only for a machine that does not pass items through). The view can also read how many items each machine has passed through.

## 4. Selling and counters

When a seller accepts an item, the item disappears and the sim records:

- `soldCount[item][variant] += 1`
- `soldValue += baseValue(item) x variantMultiplier(variant)` (integer cash units; global multipliers are applied by the server outside the sim)
- A per-tick event `{sellerId, item, variant, value}` for client effects.

The sim also increments `produced[item][variant]` whenever a drill or machine creates an item (used for the Codex), and `passed[item][variant]` whenever a machine passes one through (so an item that passes through two machines counts twice).

The server drains these counters, which sets them back to zero; clients ignore money. They are not part of the plot's state, so hashes and snapshots leave them out.

## 5. Plot modifiers

Plot-level integers are changed only by commands:

- `speedPermille` (default `1000`): scales drill and machine progress only (belts and other logistics lanes do not change speed). Drills accumulate effective speed permille per tick and emit at `period x 1000`.
- **Power:** each Generator (`generator`) that currently holds fuel adds its tier's `boostPermille` to the plot's power boost; fuel burns for `burnTicks` per item. Building more of the factory never lowers the boost, and power never slows anything below normal.
  - `powerBoostPermille = min(boostMaxPermille, sum of fuelled generators' boostPermille)` (with `boostMaxPermille` default `500`, i.e. `+50%`).
  - **Generator tiers and fuel table (not yet in the code):** Planned: Generators support tiers (`1..3`, upgraded via `SetTier`), with `boostPermille` defined per tier in content data (provisional: Mk 1 `50`, Mk 2 `100`, Mk 3 `150`). Burnable items live in a content fuel table mapping `itemId -> burnTicks` (provisional: `magma_cell = 200`, `bolt_crystal = 400`). A Generator accepts any item in the fuel table into its fuel buffer (passing all other items out of its front edge like a machine) and burns each item for its table `burnTicks` while adding its tier's `boostPermille` to the plot total.
- **Timed boosts:** `Boost {buildingIds, permille, untilTick}` (`permille` is at least `1000`) multiplies specific buildings (for hand-triggered overcharge and events). Timed boosts stack multiplicatively with each other, with `speedPermille`, and with the power boost, capped at x8 total (`8000` permille):
  - Effective speed = `min(8000, speedPermille x (1000 + powerBoostPermille) / 1000 x product(activeBoostPermille / 1000))` (integer arithmetic).
- **Next-item variants:** `SetNextVariant {drillId, variant}` makes that drill's next produced item the given variant. If one is already pending, the drill keeps the rarer of the two. The server decides when (time-based luck); the sim only obeys.

## 6. Commands

All state mutations go through tick-stamped commands applied at the start of the tick, in the order received. They name building types, items, and variants by content id:

- `Place`
- `Remove`
- `Move {id, floor, x, z, rot}`
- `SetTier {id, tier}` (upgrades only; downgrades do not exist; keeps the current craft or drill progress)
- `Configure {id, config, filter}` (`filter` sets a Sorter; `config` sets an Item Lift's direction and, planned and not yet in the code, a Cargo Tube's channel `1..8`)
- `UnlockFloor {floor}`
- `UnlockRecipe {recipeId}` (planned, not yet in the code: adds a locked recipe such as a boosted recipe to the plot's unlocked-recipe set)
- `SetSpeed {permille}`
- `Boost`
- `SetNextVariant`
- `ClearItems` (rebirth)
- `LoadLayout {buildings}` (join and blueprint restore; adds to what is already there, skips each building that does not fit, and reports it)

Removing or moving a building deletes the items inside it. The server refunds nothing for lost items; building refunds are handled outside the sim (current price at `owned - 1` for scaling-price types, flat price for flat-priced types, plus every Mk upgrade price paid on that building; no downgrades). Items on other lanes are untouched.

## 7. API

The [simulation README](../../src/shared/sim/README.md) is the reference for every call, command, and type. In short:

- `Sim.new(content)` makes a world that holds plots. `apply` queues a command for a plot, and `step` runs one tick.
- `drainStats` returns the counters from [Selling and counters](#4-selling-and-counters).
- `forEachItem` and `view` give clients what they draw.
- `snapshot` and `restore` copy a plot's whole state, and `hash` tells whether two copies match. Hashes leave out building ids (which depend on placement order), except for Geode Crackers, whose rolls depend on the id.
- `Placement.canPlace` is the shared placement check.
- `Sim.measureRate` measures what a layout earns.

`measureRate` builds a throwaway plot from a layout, runs it for `ticks` (default `6,000`), and reports the average of the last half. It is for balance tooling only: it is too slow to run when a player leaves, so offline earnings use the measured live rate described in [runtime-architecture.md](runtime-architecture.md).

## 8. Budgets

- **Tick time:** 500 buildings and 3,000 items on one plot must run in under 1 ms per tick on a desktop CPU under Lune (measure and report).
- **Snapshot size:** a snapshot of one full floor (500 buildings, 3,000 items) must stay under 20 KB; a full three-floor plot is about 35 KB.
- **Implementation guidance:** use struct-of-arrays and `--!native` where it helps. Start with the plain per-cell lane model; merge straight belt runs into longer lines only if the budget is missed.

## 9. Required tests

All tests run under Lune:

1. **Throughput:** one Mk 1 drill into a belt into a seller sells exactly 1 item per 20 ticks in steady state; four drills side-loaded onto one Mk 1 belt sell 2 per 10 ticks, and the belt never exceeds 2 items per cell.
2. **Back-pressure:** a belt with no target fills to exactly 2 items per cell and then stalls the drill without losing or duplicating items.
3. **Conservation:** over a long random run, `produced = sold + consumed by machines + in flight` (per item type, counting recipe ratios). Passing an item through neither makes nor uses one.
4. **Determinism:** two worlds fed the same 1,000 random commands produce identical hashes on every tick.
5. **Order independence:** building the same layout in a different placement order gives the same hash after the same ticks (with Geode Crackers placed first, so their ids match).
6. **Snapshot:** snapshot at tick N, restore into a fresh world, and run 500 ticks; the hash matches the original.
7. **Round-robin fairness:** two feeders into one belt alternate; a three-way splitter distributes within one item of even.
8. **Machines:** auto-recipe selection, output back-pressure, variant pass-through (highest wins), and deterministic Geode Cracker rolls. Passing through: a mixed belt with a 5:1 imbalance never jams, each machine added along a belt raises the processed share by exactly what it can handle, unusable items come out unchanged, and a blocked output stops it without losing anything.
9. **Item Lifts and Bridges:** items change floor correctly; crossing lanes never mix.
10. **Power and boosts:** speeds match the formulas in [Plot modifiers](#5-plot-modifiers) exactly.
11. **Loops:** a closed belt loop neither crashes nor loses items.
12. **Fuzz:** random valid layouts and commands for 10,000 ticks with invariants checked every tick (spacing, bounds, buffer caps).
