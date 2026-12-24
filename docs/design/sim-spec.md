# Deepbelt simulation spec

This document is the authoritative behaviour specification for `src/shared/sim`, covering grid space, lanes, buildings, recipes, selling, plot modifiers, commands, performance budgets, and required tests. Read it before implementing or changing simulation logic, client item rendering, or server state reconciliation.

Related docs: [Vision](../vision.md), [Game design](game-design.md), [UX spec](ux-spec.md), [Content v1](content-v1.md), [Runtime architecture](runtime-architecture.md).

`src/shared/sim` is pure Luau, integer-only, deterministic, and uses no Roblox APIs. The server runs it as the source of truth for money; clients run the same module from the same commands, and the same luck for each tick that rolled something, purely to draw items. Anything not specified here is the implementer's choice, provided the tests in [Required tests](#9-required-tests) pass.

## 1. Space and time

- **Tick:** 10 Hz. All durations are integer ticks. Never read a wall clock inside the sim.
- **Plot:** a stack of floors. Floor `f` is 1-based (`1` = top layer). A plot starts with floor 1 and gains floors through the `UnlockFloor` command.
- **Floor grid:** 24 x 24 cells, with `x` and `z` in `0..23`, addressed as cell `(x, z)`. One cell equals 4 studs, which equals **240 units**.
- **Directions:** `0 = North (-z)`, `1 = East (+x)`, `2 = South (+z)`, `3 = West (-x)`. A building's `rot` (`0..3`) rotates its local layout clockwise in 90-degree steps. Local "front" is North at `rot = 0`.
- **Core Drill (`core`, also called the Core):** a fixed, non-removable seller occupying cells `x` `10..13`, `z` `22..23` on every unlocked floor. It accepts items from any adjacent belt pointing into it.
- **Nodes:** each floor has fixed ore nodes (2 x 2 cells) defined by content data: `{x, z, item, rich, cycle?}`. Drills can only be placed directly on a node. Nothing else can be placed on node cells.
  - **Node yield cycle:** a node may also have a repeating `cycle = { itemId, ... }` (for example, three `voltite_ore` followed by one `bolt_crystal`). Its `item` is still the main ore, for drawing the node and for Hyper Veins, and must be in the cycle. A Drill on it starts with the first item and takes one step with each item it makes. The step is in snapshots and hashes, survives an upgrade, and goes back to the first if the Drill is removed or moved.
- **Blocked cells:** content data may mark cells unbuildable (such as pillars or the player lift pad). Later a floor can have locked regions that an `ExpandFloor` command opens, so design for a per-cell "buildable" mask.

## 2. Buildings

Every building has the shape `{id, typeId, floor, x, z, rot, tier, config}`:

- `(x, z)` is the footprint origin after rotation (the minimum `x` and `z` of the footprint).
- `id` is unique per plot and assigned by the server (never reused within a session).
- `tier` is the building's Level (`1..n`).
- `config` is a `u16` whose meaning depends on `typeId`.

Footprints must be in bounds, on buildable cells, and non-overlapping. Placement validation lives in a pure shared function used by both the client ghost and the server:

```luau
canPlace(view, typeId, floor, x, z, rot, config?, ignoreId?) -> (ok, reasonCode)
```

### 2.1 Lanes

A **lane** is a 1-D track of length `L` units with one entry (position `0`) and one exit (position `L`). Items on a lane have an integer position and never overlap: consecutive items keep at least `S = 120` units apart. A lane has a speed `v` units per tick (`v <= S`).

Each tick, lanes are processed in **downstream-first order** (a lane runs after the thing it feeds). For each lane, walking from the lead item backwards:

1. The lead item advances by `v`, stopping at `L`. If it would pass `L`, it tries to **hand off** to the lane's target (see [Handoff targets and feeders](#22-handoff-targets-and-feeders)), carrying any leftover distance. If the target refuses, it waits at `L`.
2. Every other item advances by `v`, staying at least `S` units behind the item ahead.

A lane **accepts** an entering item only if the lane is empty or its rearmost item is past position `S`. The item enters at its carried leftover distance (a full `v` when it comes out of a drill or machine), cut down if needed to stay `S` units behind the rearmost item. It never enters at exactly `0`, so a stalled cell holds exactly 2 items, and a lane of any Level carries one item per `S` units.

Recompute lane processing order whenever the layout changes. The order must be a deterministic function of the layout only (break cycles at the first building by floor, then `z`, then `x`) and must not depend on table iteration order.

Throughput check: a lane with `v = 24` carries 2 items per second (120 per minute).

### 2.2 Handoff targets and feeders

The **target** of a lane is whatever occupies the cell its exit faces: another lane's entry, a machine, a seller, or nothing (items wait at the end and never fall off). When several feeders compete for the same entry in one tick, the receiver serves them **round-robin** with a persistent pointer so no feeder starves.

### 2.3 Building types

| Type | Footprint | Behaviour |
| --- | --- | --- |
| **Belt** (`belt`) | 1 x 1 | One lane, `L = 240`, exit faces `rot`. Accepts entries from the three other sides (back and both sides; side-loading is how belts merge). Speed by tier: Level 1 `24`, Level 2 `48`, Level 3 `96` units/tick. |
| **Splitter** (`splitter`) | 1 x 1 | One lane, `L = 240`, entry at the back. At the exit it chooses among front, left, and right outputs that have a valid target, round-robin, skipping targets that refuse this tick. If none accepts, the item waits. Shares belt tiers and speeds. |
| **Sorter** (`sorter`) | 1 x 1 | A splitter with a filter: an item id (or `any_variant`), stored as an id in saved layouts. Without one, it works as a Splitter. Matching items go front; others go left and right round-robin. If a required side has no target, the item waits. Shares belt tiers and speeds. |
| **Bridge** (`bridge`) | 1 x 1 | Two independent crossing lanes: lane A runs along `rot` and lane B runs perpendicular. Lane B's direction is inferred at layout time from which perpendicular neighbour feeds it (default `rot + 1` if ambiguous; Bridges that feed only each other take the default in reading order, and each one decided points those in line with it). Shares belt tiers and speeds. |
| **Item Lift** (`lift`) | 1 x 1 on floor `f` and the same cell on floor `f + dir` (`config` bit 0: `0` = down, `1` = up); both cells must be free | One lane, `L = 1200`, entry at the back on the source floor, exit at the front on the destination floor. Shares belt tiers and speeds. The `1200`-unit length across a 48-stud floor gap is intentional: lifts read as fast elevators (items move about 2.4x belt speed on screen). |
| **Tube Launcher** (`tube_in`) | 1 x 1 | Cargo Tube entrance, on a channel `1..8` set through `Configure` (`1` if it has none). One lane that accepts entries from all four sides, `L = 240` plus ten ticks of its speed, so that the part past `240` is the tube and takes `10` ticks (`1 s`) whatever the tier. At the end, the item goes to a **Tube Catcher** on the same channel on any floor. Launchers and Catchers of a channel each take turns, with persistent pointers (in order of floor, `z`, `x`), skipping any Catcher that can't take the item this tick. If none can, the item waits in the Launcher, and the items behind it wait too. A Catcher takes at most one item a tick. Shares belt tiers and speeds. |
| **Tube Catcher** (`tube_out`) | 1 x 1 | Cargo Tube exit, on a channel `1..8` like a Launcher. One lane, `L = 240`, exit faces `rot`. Nothing but a tube feeds it. Shares belt tiers and speeds. |
| **Drill** (`drill`) | 2 x 2, on a node | Every `period` ticks produces one `oreItem` (or the next item in a node's `cycle`) into a 1-item output buffer, then pushes it to a target along its front edge (see Ports). Behind a full buffer it keeps working until one more item is ready, then waits without loss. `period` by tier: Level 1 `20`, Level 2 `10`, Level 3 `5`; a rich node halves `period` (round up). |
| **Seller** (`cash_portal` and Core Drill, `core`) | 2 x 2 (Core Drill 4 x 2) | Accepts any item from any adjacent feeder, always. See [Selling and counters](#4-selling-and-counters). |
| **Machine** (Forge (`forge`), Crafter (`assembler`), Geode Cracker (`cracker`), ...) | Per content data | See [Machines and recipes](#3-machines-and-recipes). |
| **Generator** (`generator`) | 2 x 2 | Burns fuel items to add a fixed plot-wide speed boost. Takes only fuel, from any side, and has no output. See [Plot modifiers](#5-plot-modifiers). |

**Logistics tiers:** Belt (`belt`), Splitter (`splitter`), Sorter (`sorter`), Bridge (`bridge`), Item Lift (`lift`), and Cargo Tubes (`tube_in`, `tube_out`) all share the belt tiers and speeds (Level 1 `24`, Level 2 `48`, Level 3 `96` units/tick) and change together, with the Belt Speed upgrade (see [Content v1](content-v1.md#7-upgrade-tracks)).

**Ports:** A Drill or processing machine pushes its output along its whole front edge: the target in front of any front-row cell is a valid output (two cells for a 2 x 2 building, three for a 3 x 3). When several front targets exist, the building serves them round-robin with a persistent pointer, skipping targets that refuse this tick. Each front cell has a roller spout with an outward chevron. A Generator takes fuel from every side and has no output. A centred chute on an even-width building cannot line up with a cell, and letting any front cell work is more forgiving for new players. Machines and sellers accept input from any Belt, Splitter, Sorter, Bridge, Item Lift, or Tube Catcher exit that faces any other perimeter cell. This keeps hooking machines up forgiving.

## 3. Machines and recipes

Content data defines recipes with the shape `{machineType, inputs = {{item, n}, ...}, outputs = {{item, n}}, ticks, boosted}`. The player never needs to choose a recipe on a machine.

- **Boosted recipes:** a recipe with `boosted = true` is off until the `UnlockRecipe` command turns it on for the plot. Each plot's unlocked recipes are in its snapshots and hashes. A machine ignores the ones that are still off, in every rule below.
- **Input buffers:** each item type that an unlocked recipe of the machine uses has a buffer of its own, holding `3` crafts' worth (`CRAFTS_HELD`): `3 x` the most that any of those recipes needs of it. Items in the buffers keep the order they came in. A pile of one input never takes the room of another.
- **Accepting an item:** a machine takes an incoming item only if one of its unlocked recipes uses it and that item's buffer has room. Otherwise it refuses, and the feeder waits. Nothing goes through a machine unchanged: a belt carrying something that the machine can't use stops there, and so does the line behind it, back to the Drills, which then show `BlockedOutput`. The fix for a machine that can't keep up is a Splitter and a second machine, or a higher Level. A Sorter takes out what the machine can't use.
- **Refusal marking:** when an item waits for a machine that has no use for it, and it has nowhere else to go, the machine records the item so that the view can name it. That is when a lane ends at the machine, or when every exit of a Splitter, Sorter or building's front that the item may use refuses it. An item that a Splitter sends another way has jammed nothing, so it marks nothing. The mark is cleared every tick and set again while the item still waits.
- **Starting a craft:** when idle and its output buffer has room, the machine starts a recipe whose inputs are all present. A boosted one goes first. Otherwise, when several could start, it takes the one that uses the item that has waited longest in its buffers, so that no input sits there while others come and go. Inputs are consumed at the start, the oldest first.
- **Mixed belts:** one belt can carry all of a recipe's inputs, from a Drill on a mixed vein or from belts merged together. It keeps moving as long as the machine keeps up with it and, over three crafts, the belt brings the inputs in the recipe's ratio: the buffers absorb the rest, at 1:1, 2:1 and 5:1 alike. Its limit: if the belt brings more of one input than the recipe uses, or the machine is too slow for it, that input's buffer fills, the next one waits at the head of the belt, and the other inputs behind it can't get in. The machine stops, idle and needing what is stuck behind. This is not a deadlock in the rules: the belt starts again once the machine has room. The view names the missing input, and the fix the guide suggests is to bring each input in from a side of its own.
- **Progress:** each tick adds the plot's current speed in per-mille (see [Plot modifiers](#5-plot-modifiers)) to the work counter; a craft completes at `ticks x 1000`. Leftover work carries into the next craft if it starts right away. The building's tier scales its speed, whatever the recipe: Level 1 x1, Level 2 x2, Level 3 x4.
- **Output buffer:** capacity `2` items, or one more than the recipe makes if that is larger, first in first out; pushed to the output target one per tick when accepted.
- **Variants carry through:** the output's variant is the highest variant among the consumed inputs.
- **Random outputs (Geode Cracker):** a recipe may list a weighted table instead of fixed outputs. The roll is made when the craft starts, which is also when its inputs are used up, and is kept with the craft until it is done. So nobody can see a roll and then choose what to spend on it: a Cracker that is removed, moved or emptied halfway loses its Geode and its roll. The roll is a hash of `(luck, plotSeed, rollCount)`, where `rollCount` counts every roll on the plot. Weights are fixed content data.
  - **Luck:** a random 32-bit number for each tick, given to `step`. The server draws a new one for every tick and clients are only sent it afterwards, so a client can't know a roll before the server has made it (see [runtime-architecture](runtime-architecture.md#21-tick-loop)). `plotSeed` is no secret there: it is the plot's number, and only keeps two plots from rolling the same on one tick.
  - **Without luck:** the hash is of `(plotSeed, rollCount)`, so tests and the balance tools get the same rolls every run from a seed. Only a world made as live (`Sim.new(content, true)`), as the server's and clients' are, treats missing luck as not known yet: the roll stays open, and `settle` fills it in when the luck comes. As nothing uses a roll before its craft is done, the plot is then exactly as if it had been known from the start. If the craft is done first, it makes the likeliest item, and `hasGuessed` says that the plot can't be trusted.
- **Status flags (for the view):** `Working`, `IdleNoInput`, `BlockedOutput` (idle behind a full output buffer), `WrongItem` (idle, with an item it has no use for marked as waiting), and `Paused`. The view also gives an item: the one marked as refused, even while the machine works, or else, for an idle machine, the input it is short of for the recipe it is closest to starting.

## 4. Selling and counters

When a seller accepts an item, the item disappears and the sim records:

- `soldCount[item][variant] += 1`
- `soldValue += baseValue(item) x variantMultiplier(variant)` (integer cash units; global multipliers are applied by the server outside the sim)
- A per-tick event `{sellerId, item, variant, value}` for client effects.

The sim also increments `produced[item][variant]` whenever a drill or machine creates an item (used for the Collection).

The server drains these counters, which sets them back to zero; clients ignore money. They are not part of the plot's state, so hashes and snapshots leave them out.

## 5. Plot modifiers

Plot-level integers are changed only by commands:

- `speedPermille` (default `1000`): scales drill and machine progress only (belts and other logistics lanes do not change speed). Drills accumulate effective speed permille per tick and emit at `period x 1000`.
- **Power:** each Generator (`generator`) that currently holds fuel adds its tier's `boostPermille` to the plot's power boost; fuel burns for `burnTicks` per item. Building more of the factory never lowers the boost, and power never slows anything below normal.
  - `powerBoostPermille = min(powerBoostMaxPermille, sum of fuelled generators' boostPermille)` (with `powerBoostMaxPermille` set to `1000`, i.e. `+100%`).
  - **Generator tiers and fuel:** `boostPermille` is set for each tier in content data (Level 1 `50`, Level 2 `100`, Level 3 `150`). A content table, `fuels`, gives the `burnTicks` of each item that burns (`magma_cell = 200`, `bolt_crystal = 400`). A Generator holds 2 items of fuel besides the one burning, and refuses everything else.
- **Timed boosts:** `Boost {buildingIds, permille, untilTick}` (`permille` is at least `1000`) multiplies specific buildings (for hand-triggered overcharge and events). Timed boosts stack multiplicatively with each other, with `speedPermille`, and with the power boost, capped at x8 total (`8000` permille):
  - Effective speed = `min(8000, speedPermille x (1000 + powerBoostPermille) / 1000 x product(activeBoostPermille / 1000))` (integer arithmetic).
- **Next-item variants:** `SetNextVariant {drillId, variant}` makes that drill's next produced item the given variant. If one is already pending, the drill keeps the rarer of the two. Moving the drill to a node with the same ore, or turning it, keeps the variant (and, on a mixed vein, the drill's place in the cycle); moving it to another ore drops the variant from that drill, so that a player can't choose a dearer ore for it. The server decides when (time-based luck), and which drill a dropped variant goes to next; the sim only obeys. A find the player was told of is never lost this way: the server puts it on another running drill, one on the same ore if there is any, or else one on the same layer, or else any.

## 6. Commands

All state mutations go through tick-stamped commands applied at the start of the tick, in the order received (the server puts each tick's `ClearBelt` commands first: see [Command intake](runtime-architecture.md#22-command-intake)). They name building types, items, and variants by content id:

- `Place`
- `Remove`
- `Move {id, floor, x, z, rot}`
- `SetTier {id, tier}` (upgrades only; downgrades do not exist; keeps the current craft or drill progress)
- `Configure {id, config, filter}` (`filter` sets a Sorter; `config` sets an Item Lift's direction or a Cargo Tube's channel `1..8`)
- `UnlockFloor {floor}`
- `UnlockRecipe {recipeId}` (lets the plot's machines use a boosted recipe, for good)
- `SetSpeed {permille}`
- `Boost`
- `SetNextVariant`
- `ClearItems` (rebirth)
- `ClearBelt {id, whole}` empties the lanes of a belt-type building (Belt, Bridge, Item Lift, Splitter, Sorter, Cargo Tube). With `whole`, it empties the whole run: every plain lane (not a Splitter, Sorter or Tube) joined to it through lane links, front and back. The items are deleted, never sold. A building with no lanes is refused.
- `Pause {id, paused}` pauses or resumes a Drill, machine or Generator; a seller is refused. A paused building accepts nothing, starts no new craft, drill step or fuel, and still finishes and outputs what it had started. Its status is `Paused`. Paused is part of the plot's state (a bit in the cell word of snapshots and hashes) and of saved layouts, and a `Place` can carry it, as an undo's does. The wire carries it too: a `paused` flag on each building of a `Place` or `LoadLayout`, and a bit in the cell word of a packed layout, so a saved factory put back on rejoin keeps its paused machines.
- `LoadLayout {buildings}` (join and blueprint restore; adds to what is already there, skips each building that does not fit, and reports it)

Removing or moving a building deletes the items inside it. The server refunds nothing for lost items; building refunds are handled outside the sim (current price at `owned - 1` for scaling-price types, flat price for flat-priced types, plus every Level upgrade price paid on that building; no downgrades). Items on other lanes are untouched.

## 7. API

The [simulation README](../../src/shared/sim/README.md) is the reference for every call, command, and type. In short:

- `Sim.new(content)` makes a world that holds plots. `apply` queues a command for a plot, and `step` runs one tick, with its luck if it has any.
- `drainStats` returns the counters from [Selling and counters](#4-selling-and-counters).
- `forEachItem` and `view` give clients what they draw.
- `snapshot` and `restore` copy a plot's whole state, and `hash` tells whether two copies match. Hashes leave out building ids, which depend on placement order.
- `Placement.canPlace` is the shared placement check.
- `Sim.measureRate` measures what a layout earns.

`measureRate` builds a throwaway plot from a layout, runs it for `ticks` (default `6,000`), and reports the average of the last half. It is for balance tooling only: it is too slow to run when a player leaves, so offline earnings use the measured live rate described in [runtime-architecture.md](runtime-architecture.md).

## 8. Budgets

- **Tick time:** 500 buildings and 3,000 items on one plot must run in under 1 ms per tick on a desktop CPU under Lune (measure and report).
- **Snapshot size:** a snapshot of one full floor (500 buildings, 3,000 items) must stay under 20 KB; a full three-floor plot is about 35 KB.
- **Implementation guidance:** use struct-of-arrays and `--!native` where it helps. Start with the plain per-cell lane model; merge straight belt runs into longer lines only if the budget is missed.

## 9. Required tests

All tests run under Lune:

1. **Throughput:** one Level 1 drill into a belt into a seller sells exactly 1 item per 20 ticks in steady state; four drills side-loaded onto one Level 1 belt sell 2 per 10 ticks, and the belt never exceeds 2 items per cell.
2. **Back-pressure:** a belt with no target fills to exactly 2 items per cell and then stalls the drill without losing or duplicating items.
3. **Conservation:** over a long random run, `produced = sold + consumed by machines + in flight` (per item type, counting recipe ratios).
4. **Determinism:** two worlds fed the same 1,000 random commands produce identical hashes on every tick.
5. **Order independence:** building the same layout in a different placement order gives the same hash after the same ticks (with Geode Crackers placed first, so their ids match).
6. **Snapshot:** snapshot at tick N, restore into a fresh world, and run 500 ticks; the hash matches the original.
7. **Round-robin fairness:** two feeders into one belt alternate; a three-way splitter distributes within one item of even.
8. **Machines:** auto-recipe selection, output back-pressure, variants (highest wins), and deterministic Geode Cracker rolls. Backing up: a machine refuses what no recipe of it uses and the belt waits; it holds `3` crafts' worth of each input and none of anything else; a generator takes only fuel, and the Core and Cash Portals take everything. A mixed belt in the recipe's ratio keeps moving at 1:1, 2:1 and 5:1; inputs from different sides run at full speed; what comes in can switch the recipe, keeping what can't be used yet; with an input and the item that has waited longest, the oldest decides. A Drill line into a machine that is too slow backs up to the Drill, and a Splitter with a second machine clears it. A jam names what the machine can't use, or the input it needs, and an item a Splitter sends another way marks nothing.
9. **Item Lifts and Bridges:** items change floor correctly; crossing lanes never mix.
10. **Power and boosts:** speeds match the formulas in [Plot modifiers](#5-plot-modifiers) exactly.
11. **Loops:** a closed belt loop neither crashes nor loses items.
12. **Mixed veins:** a Drill gives a node's cycle in order, through upgrades and snapshots.
13. **Boosted recipes:** never used while locked, take in nothing of their own until unlocked, and are preferred once unlocked. A Crafter fed Prism Crystals, Prism Ore and Sun Bars from three sides, the Sun Bars through two Item Lifts from two floors up, makes Double Solar Crowns at full speed and never jams.
14. **Cargo Tubes:** one second at every tier, across floors, with channels kept apart; Launchers and Catchers take turns, full Catchers are skipped, and nothing is lost while all of them are full.
15. **Fuzz:** random valid layouts and commands for 10,000 ticks with invariants checked every tick (spacing, bounds, buffer caps).
    - **Random factories:** [factorykit](../../tests/factorykit.luau) builds a factory from a seed, with the game's own content. It places Drills on nodes and lines of every logistics building, with turns, merges, loops and dead ends, and machines that may have nothing to do. Then it runs a few thousand ticks of random commands: place, remove, move, turn, upgrade, pause, clear, configure, buy, claim, break through and Recore, plus commands that must be refused.
    - Every command takes the server's path: packed and unpacked as the network sends it, checked by the Draft, and paid for through Intake at the economy's prices. A client's world gets the same commands off the wire, and so does a world restored from a snapshot part way through.
    - At the tick it takes the snapshot, it also saves and loads the plot the way a rejoin does (SavedLayout, then each building as a Place through the wire) and checks that the same buildings come back. It compares the copies' hashes every 25 ticks (two long sessions, which between them do everything a player and the server can, compare the hash and the whole snapshot on every tick), and checks cash after anything was done or every 10 ticks. After every tick it checks the other rules: the same layout placed in another order gives the same hash; per item, what is on the plot equals what is made less what is sold, used and burned; each craft makes its recipe's outputs; no command makes items, and only those that empty or remove something lose them; capacity; a machine with every input and room starts, and a generator with fuel lights it; a paused building takes nothing and finishes its craft; a cleared run is empty; a refused request changes nothing; no command the server took and charged for is refused by the simulation; cash plus what the buildings would pay back equals what was earned and given less what upgrades cost; Sparks add up; a quest's count only goes down for a `have` goal, and a claim pays once.
    - A failure is played again from what was recorded and cut down to the fewest actions that still fail. `tests/unit/sim/Random.spec.luau` runs 120 seeds of 300 ticks; `node scripts/sim.mjs random` runs 5,000 seeds of 2,000 ticks, can be stopped and carries on, and writes each small case to `build/random/`.
16. **Clearing and pausing:** a whole run clears through corners, Bridges and Lifts and stops at machines; one cell clears alone; cleared items are not sold; a paused Drill lets its line drain, a paused machine finishes its craft, a paused Generator lights no new fuel; paused survives snapshots and saved layouts. Two Level 2 Drills merged into a Level 2 Forge sell `120` a minute on Level 1 and Level 2 belts.
