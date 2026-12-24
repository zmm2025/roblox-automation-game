# Factory simulation

Runs the belts and machines on each plot, ten ticks a second. The server and every client run it with the same commands
and get the same result. It uses whole numbers only and no Roblox APIs, so the tests run it under Lune.

```luau
local Content = require(Shared.content.Content)
local Sim = require(Shared.sim.Sim)

local world = Sim.new(Content)
world:addPlot(player.UserId, seed)
world:apply(player.UserId, { kind = "Place", typeId = "drill", floor = 1, x = 11, z = 17, rot = 2 })
world:step()
```

`plotId` is any number or string. Types are in [Types.luau](Types.luau).

## Sim

| Call | Result |
| --- | --- |
| `Sim.new(content, isLive?)` | A world with no plots. In a live one, as the game's are, rolls need the tick's luck: see [Luck](#luck). |
| `Sim.measureRate(content, layout, floors, ticks?)` | `{ cashPerTick, soldPerTick }` for a layout, averaged over the second half of `ticks` (default 6,000). Only for balance tools: a big plot takes over a second. |

## World

| Call | Result |
| --- | --- |
| `addPlot(plotId, seed)`, `removePlot(plotId)` | Adds an empty plot with floor 1, or removes one. |
| `apply(plotId, command)` | Queues a command for the start of the next tick. |
| `step(luck?)`, `stepPlot(plotId, luck?)` | Runs one tick, on every plot or on one. `luck` is the tick's own random number, any 32 bits. |
| `hasRolled(plotId)` | Whether anything was rolled on the last tick. |
| `settle(plotId, tick, luck)` | Gives a tick that ran without its luck the luck it had. |
| `needsNextLuck(plotId)` | Whether the next tick will roll something that could be made on that same tick, so that it needs its own luck. |
| `firstOpen(plotId)`, `needsLuck(plotId)`, `hasGuessed(plotId)` | The first tick whose luck is still missed, whether the next tick could need it, and whether one did and the plot may be wrong. |
| `tick(plotId)` | Ticks run so far. |
| `floors(plotId)` | Floors unlocked. |
| `hash(plotId)` | 32-bit hash of the plot's state. |
| `snapshot(plotId)`, `restore(plotId, snapshot)` | The plot as a buffer, and back. Only for the same version of the game. Commands still queued aren't included. |
| `layout(plotId)` | The plot's buildings as a list to save, in the order they were placed. `LoadLayout` and `measureRate` take it. |
| `drainStats(plotId)` | `{ soldCount, soldValue, produced, events }` since the last call. |
| `building(plotId, id)`, `buildingAt(plotId, floor, x, z)` | A building, or nil. Don't change it. |
| `forEachBuilding(plotId, visit)` | Calls `visit(building)` for each building, in no particular order. |
| `crossing(plotId, id)` | The way a bridge's second lane goes, or nil for anything else. |
| `view(plotId, id)` | `status, progress, inputs, outputs, item`: progress is out of 1,000, inputs and outputs are item counts, and `item` is the id of what the machine can't use, or else of what an idle one needs (see [Machines](#machines)). |
| `inputCount(plotId, id, itemId)` | How many of an item a machine has waiting. |
| `making(plotId, id)` | The id of the recipe a machine is making, or made last; nil for anything else. Only for showing. |
| `forEachItem(plotId, floor?, visit)` | Calls `visit(lane, pos, item, variant, uid, side)` for each item on a lane. |
| `itemId(item)`, `variantId(variant)` | The ids of the numbers `forEachItem` gives. |
| `hasRecipe(plotId, recipeId)` | Whether the plot's machines may use a recipe. False for a boosted one that isn't unlocked. |
| `power(plotId)` | `boost, max`: what generators add to the plot's speed now, and the most they can, in permille. |
| `speed(plotId)` | The plot's speed for drills and machines, in permille, as `SetSpeed` last set it. |
| `digs(plotId, id)` | The id of the item a Drill digs next. |
| `hasVariantNext(plotId, id)` | Whether `SetNextVariant` has given a Drill's next item a rare variant. |
| `run(plotId, id)` | The lanes of the belt run a belt is part of, as `ClearBelt` with `whole` clears it. |
| `fedFull(plotId, id)` | Whether a belt run that feeds a machine is backed up. |
| `placement(plotId)` | What `Placement.canPlace` needs. |

The Core counts as a building on each floor, with the id `-floor`. `layout` and `forEachBuilding` leave it out.

`status` can be wrong for a single tick between crafts, so wait a moment before showing it.

### Luck

What a Geode holds is rolled as its craft starts, from the tick's luck, the plot's seed and a count of its rolls. Without luck, the seed and the count decide, and the same seed always gives the same gems. In a live world a roll without luck stays open instead until `settle`, and changes nothing before its craft is done.

### Machines

A machine only takes an item that one of its recipes uses, and only while it has room for it: three crafts' worth of
each input. Otherwise it refuses, and the belt waits. A generator only takes fuel. The Core and Cash Portals take
everything. Nothing goes through a machine unchanged.

- `item` names an item that the machine or generator has no use for, while it waits for it with nowhere else to go. An
  item that a Splitter sends another way doesn't count. If it is idle as well, `status` is `WrongItem`.
- Otherwise an idle machine's `item` is the input it is short of, for the recipe it is closest to starting.

### Items

- `lane` is the same table for as long as the lane is unchanged, so it can be a key for a cached path.
- `pos` runs from 0 to `lane.length`.
- `side` is the side of the cell the item came in from, for drawing corners and merges.
- `uid` stays with an item from lane to lane. A machine gives what it makes a new one, and so does restoring a snapshot.
- A lift's items are listed on the floor they came from.
- A Tube Launcher's lane is longer than its cell. An item whose `pos` is over `Grid.CELL_UNITS` is in the tube, and takes
  10 ticks to get to the end. It next turns up on a Tube Catcher's lane, with the same `uid`, or stays at the end while
  there is nowhere for it to go. Items in a tube are listed on the launcher's floor.

## Commands

| `kind` | Other fields |
| --- | --- |
| `Place` | `typeId, floor, x, z, rot, tier?, config?, filter?, paused?` |
| `Remove` | `id` |
| `Move` | `id, floor, x, z, rot` |
| `SetTier` | `id, tier`. Only goes up. Keeps the work done so far. |
| `Configure` | `id, config?, filter?` |
| `UnlockFloor` | `floor`. Unlocks any floors above it too. |
| `UnlockRecipe` | `recipeId`, of a boosted recipe. |
| `SetSpeed` | `permille`. 1,000 is normal. |
| `Boost` | `buildingIds, permille, untilTick`. `permille` is at least 1,000. Boosts multiply each other, the plot's speed and power, up to 8 times in all. |
| `SetNextVariant` | `drillId, variant` |
| `ClearItems` | |
| `ClearBelt` | `id, whole`. Takes the items off one belt, or with `whole` off the run it is part of. |
| `Pause` | `id, paused`. For a drill, machine or generator. |
| `LoadLayout` | `buildings`. Adds each building that fits. |

Cost, unlocks and ownership aren't checked. A command that can't be done changes nothing and leaves a `Rejected` event
with a reason from `Placement.Reason`. The others leave `Placed`, `Changed` or `Removed` events with the building's id.

`config` is 1 for a lift that goes up, and the channel of a tube, from 1 to 8. A sorter is set with `filter`: an item id,
or `"any_variant"`.

## Placement

| Call | Result |
| --- | --- |
| `canPlace(view, typeId, floor, x, z, rot, config?, ignoreId?)` | `ok, reason`. `ignoreId` is a building to look through when moving it. |
| `outputs(def, x, z, rot)` | The cells items come out of: the front edge of a drill or machine. |
| `hasFront(def)` | Whether a building has any of those. Nothing goes in through them. |
| `liftFloor(floor, config?)` | The other floor of a lift. |
| `at(view, floor, x, z)` | The building on a cell, or nil. |

## Files

| File | Holds |
| --- | --- |
| `Sim` | The functions above. |
| `Step` | One tick. |
| `Placement` | What fits where. |
| `Links` | What feeds what, and the order things take their turns in. |
| `Commands` | The commands. |
| `State` | Hashes and snapshots. |
| `Model` | A plot's state. |
| `Catalog` | Content, turned into numbers. |
| `Version` | Goes up whenever the same commands would give a different result. |
