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
| `Sim.new(content)` | A world with no plots. |
| `Sim.measureRate(content, layout, floors, ticks?)` | `{ cashPerTick, soldPerTick }` for a layout, averaged over the second half of `ticks` (default 6,000). Only for balance tools: a big plot takes over a second. |

## World

| Call | Result |
| --- | --- |
| `addPlot(plotId, seed)`, `removePlot(plotId)` | Adds an empty plot with floor 1, or removes one. |
| `apply(plotId, command)` | Queues a command for the start of the next tick. |
| `step()`, `stepPlot(plotId)` | Runs one tick, on every plot or on one. |
| `tick(plotId)` | Ticks run so far. |
| `floors(plotId)` | Floors unlocked. |
| `hash(plotId)` | 32-bit hash of the plot's state. |
| `snapshot(plotId)`, `restore(plotId, snapshot)` | The plot as a buffer, and back. Only for the same version of the game. Commands still queued aren't included. |
| `layout(plotId)` | The plot's buildings as a list to save. `LoadLayout` and `measureRate` take it. |
| `drainStats(plotId)` | `{ soldCount, soldValue, produced, events }` since the last call. |
| `building(plotId, id)`, `buildingAt(plotId, floor, x, z)` | A building, or nil. Don't change it. |
| `forEachBuilding(plotId, visit)` | Calls `visit(building)` for each building, in no particular order. |
| `view(plotId, id)` | `status, progress, inputs, outputs`: progress is out of 1,000, and the rest are item counts. |
| `inputCount(plotId, id, itemId)` | How many of an item a machine has waiting. |
| `forEachItem(plotId, floor?, visit)` | Calls `visit(lane, pos, item, variant, uid, side)` for each item on a lane. |
| `itemId(item)`, `variantId(variant)` | The ids of the numbers `forEachItem` gives. |
| `placement(plotId)` | What `Placement.canPlace` needs. |

The Core counts as a building on each floor, with the id `-floor`. `layout` and `forEachBuilding` leave it out.

`status` can be wrong for a single tick between crafts, so wait a moment before showing it.

### Items

- `lane` is the same table for as long as the lane is unchanged, so it can be a key for a cached path.
- `pos` runs from 0 to `lane.length`.
- `side` is the side of the cell the item came in from, for drawing corners and merges.
- `uid` stays with an item from lane to lane. A machine gives what it makes a new one, and so does restoring a snapshot.
- A lift's items are listed on the floor they came from.

## Commands

| `kind` | Other fields |
| --- | --- |
| `Place` | `typeId, floor, x, z, rot, tier?, config?, filter?` |
| `Remove` | `id` |
| `Move` | `id, floor, x, z, rot` |
| `SetTier` | `id, tier`. Only goes up. Keeps the work done so far. |
| `Configure` | `id, config?, filter?` |
| `UnlockFloor` | `floor`. Unlocks any floors above it too. |
| `SetSpeed` | `permille`. 1,000 is normal. |
| `Boost` | `buildingIds, permille, untilTick`. `permille` is at least 1,000. Boosts multiply each other, the plot's speed and power, up to 8 times in all. |
| `SetNextVariant` | `drillId, variant` |
| `ClearItems` | |
| `LoadLayout` | `buildings`. Adds each building that fits. |

Cost, unlocks and ownership aren't checked. A command that can't be done changes nothing and leaves a `Rejected` event
with a reason from `Placement.Reason`. The others leave `Placed`, `Changed` or `Removed` events with the building's id.

`config` is 1 for a lift that goes up. A sorter is set with `filter`: an item id, or `"any_variant"`.

## Placement

| Call | Result |
| --- | --- |
| `canPlace(view, typeId, floor, x, z, rot, config?, ignoreId?)` | `ok, reason`. `ignoreId` is a building to look through when moving it. |
| `outputs(def, x, z, rot)` | The cells items come out of: a drill's or machine's front edge. |
| `liftFloor(floor, config?)` | The other floor of a lift. |
| `at(view, floor, x, z)` | The building on a cell, or nil. |

## Files

| File | Holds |
| --- | --- |
| `Sim` | The functions above. |
| `Step` | One tick. |
| `Links` | What feeds what, and the order things take their turns in. |
| `Commands` | The commands. |
| `State` | Hashes and snapshots. |
| `Model` | A plot's state. |
| `Catalog` | Content, turned into numbers. |
| `Version` | Goes up whenever the same commands would give a different result. |
