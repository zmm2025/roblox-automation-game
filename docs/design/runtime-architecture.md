# Deepbelt runtime architecture (v1)

This document defines how the pure simulation (`src/shared/sim`) is hosted on the server, mirrored on clients, rendered, paid out, and saved, forming the contract between server services, the network layer, and client systems. Read it when implementing server services, Blink network messages, client rendering, build mode, or player persistence.

Related docs: [Vision](../vision.md), [Game design](game-design.md), [Simulation spec](sim-spec.md), [UX spec](ux-spec.md), [Content v1](content-v1.md).

Factory rules live in [Simulation spec](sim-spec.md); item, building, quest, and tuning data live in [Content v1](content-v1.md).

## 1. Principles

1. **The server owns truth.** Cash (`cash`), Sparks (`sparks`), Core Shards (`shards`), unlocks, Core Quest progress, the Collection, variants, and every command that changes a factory are decided on the server.
2. **Clients draw, never decide.** A client runs the same simulation from the same commands only to know where items are. Nothing a client computes is trusted.
3. **Commands, not state.** After the initial snapshot, only tick-stamped commands cross the wire for factories. Item positions are never replicated.
4. **Cheap by default.** Six players per server; a client simulates its own plot always and other plots only while near them.
5. **Every gameplay number lives in content or tuning tables.** Services read those tables; they do not embed gameplay numbers.

## 2. Server services (`src/server`)

| Service | Owns | Notes |
| --- | --- | --- |
| `PlotService` | Plot assignment, floor geometry, unlock reveal | Exposes `onAssigned` and `onReleased` signals |
| `SimService` | The single `Sim` world, the tick loop, command intake, snapshots, hash broadcast | Plot id equals plot index `1..6` |
| `EconomyService` | Wallet, prices, purchases and refunds, multipliers, drained sale stats | The only writer of Cash |
| `ProgressService` | Core Quest progress, unlock set, breakthrough, Collection discoveries | Consumes drained stats |
| `RecoreService` | Recore (rebirth), blueprint saving, and floor rebuilds | Handles `Recore` and `RebuildFloor` |
| `BeaconService` | Star Beacon monuments and Core Drill crowns on the Top Level | Broadcasts `BeaconLit` |
| `VeinService` | Each plot's Hyper Vein timer, its hits, and the overcharge | Its owner and neighbours hit it through `MiningService` |
| `MiningService` | Pickaxe hits, backpack, auto-sell near sellers | Not part of the sim. Also hits for `EventService`'s meteors and Giant Geode |
| `RushService` | Each player's Rush Quests: what their factory sells, the offer, and its payout | Counts belt and hand sales from `EconomyService.sold` |
| `EventService` | The server's event schedule and effects, meteors, the Giant Geode, a new player's meteor, and the rare-find ticker and banner. Holds back a new player's meteor, Hyper Veins and event banners until layer 1 quest 4 is claimed, and spaces them out for each player (`rules/Calm`) | Overdrive goes through `SimService.issue` as `SetSpeed` |
| `LuckService` | Per-plot variant clock, `SetNextVariant` commands | Luck multipliers from Collection, Friend Boost, and server events |
| `SettingsService` | Saved sound volumes, the Visual FX level, hiding other players' items, and what the game remembers of how a player plays (`rules/Remembered`) | Handles `SetVolumes` and `SetRemembered`, and sends `Volumes` and `Remembered` on join |
| `PlayerData` | Each player's data: loading, saving, letting go | Fires `loaded`, `saving` and `released`. `src/server/save` decides where saves are kept |
| `FactoryService` | Puts a returning player's factory back, and keeps it in their data | Pays back buildings that no longer fit |
| `OfflineService` | The Offline Vault | |
| `LeaderboardService` | The live figures behind the Top Level's three leaderboards (`rules/Leaderboards`) | Broadcasts `Leaderboards` |
| `Friends` | How many of a player's friends are in the server, and their names | For Friend Boost, on cash and luck |

Services are plain modules exposing `init()` then `start()`, wired in `Main.server.luau` in dependency order. Cross-service calls go through each module's public functions and signals; no service reaches into another service's tables.

### 2.1 Tick loop

- `SimService` advances the world at exactly `10` ticks per second from `RunService.Heartbeat` using an accumulator. At most `5` catch-up ticks run per frame; any remainder is dropped and logged so the server never runs the simulation faster than real time for long. When ticks are dropped, a `Clock` goes out at once, so clients don't run on ahead.
- Execution order inside one server tick `T`:
  1. Apply queued commands stamped `T` in their exact packed form, and broadcast them in `PlotCommands` to subscribers of the plot when applied.
  2. Draw the tick's luck from `Fresh` and call `world:step(luck)`. If a plot rolled anything (which gem a Geode holds), send the luck to its subscribers in `TickLuck`. Never before the step: see [Rolls](#26-rolls).
  3. For each plot, call `drainStats` and fire `SimService.statsDrained` so `EconomyService` and `ProgressService` consume those stats.
  4. Broadcast `PlotHash` every `50` ticks, staggered to a different tick per plot to spread the work.
- Any command accepted during tick `T` (anywhere in the frame) is stamped `T + 1`. Other server services queue commands through `SimService.issue`, open floors through `SimService.unlockFloor`, and read a plot's compact layout through `SimService.layout`.

### 2.2 Command intake

Client build requests arrive as `BuildRequest`, an ordered list of up to `500` actions applied all-or-nothing for one rate-limit token. Unlocks, prices, and charging are handled through `BuildPolicy`, which gameplay services replace with `BuildPolicy.set` (its functions must not yield). The server handles requests in order of arrival per player:

1. **Rate limit:** token bucket of `20` burst and `10` per second (each `BuildRequest` consumes one token; belt drags and other batches send a single request; see [Build mode](#43-build-mode)).
2. **Ownership:** the target plot must belong to the sender.
3. **Unlock and cap checks:** verify `ProgressService.isUnlocked(typeId, tier)` via `BuildPolicy`, confirm the floor is unlocked, and enforce the per-floor building cap (`500`).
4. **Placement check:** run `Placement.canPlace` against the server's world **including commands already queued for the next tick** (validate against a scratch copy of occupancy or apply-then-rollback; the simulation's own deterministic rejection acts as the backstop).
5. **Price and refunds:** charge via `BuildPolicy` (backed by `EconomyService.tryCharge(player, cost)`). Removing a building refunds: for a type with scaling price (Drills, `drill`), the current price of the last unit owned (price at `owned - 1`), so remove-then-rebuy is always free; for flat-priced types, the flat price; plus every Level upgrade price paid on that building. No per-building price paid is stored. Downgrades do not exist; upgrades are refunded only by removing the building.
6. **Commit and reply:** queue the sim commands stamped `T + 1`, with every `ClearBelt` ahead of the rest (`Waiting`), and reply `BuildResult { requestId, ok, reason, tick }` to the sender. When tick `T + 1` runs, the server applies the packed commands and broadcasts them in `PlotCommands` to subscribers of the plot. With clears first, they use the links as the tick began, so a tick works out a plot's links once at most, on the server and on each client, however the requests mix clears and layout changes. A clear empties the run as it was when the tick began.

Batches (a belt drag, a blueprint paste, or an undo) are validated all-or-nothing for placement and charged as one sum. For example, dragging a belt across an existing belt submits a removal and a Bridge placement in one `BuildRequest`.

### 2.3 Money and progress

- Each tick, per plot: `SimService` calls `world:drainStats(plot)` and fires `SimService.statsDrained`. Cash earned equals the sum over sold items of `baseValue x variantMultiplier x count`, multiplied by the player's global multipliers (Core Boost, Core Shards (`shards`) and Friend Boost), rounded down and accumulated with a fractional carry so nothing is lost to rounding.
- The Cash wallet is a Luau number (`float64`). The simulation never sees it.
- `ProgressService` adds sold counts to the active Core Quest. Each quest has one goal. A `sell` goal with `by = "belt"` counts only factory sales, not what the player carries to a seller. A `have` goal is counted from the buildings on the plot every player tick, and can go down again until the claim. When its target is met it fires `Reward QuestMet` and counts nothing more until the player sends `ClaimQuest`. The claim grants the quest's unlocks and fires the reward (including the Sparks (`sparks`) reward). Claiming a layer's final quest makes the next layer ready (`Progress.ready`) without opening it; `BreakThrough` then pays the breakthrough's Cash and calls `SimService.unlockFloor` to issue `UnlockFloor` and open the floor in `PlotService`. Both are checked by `rules/Progress` and refused when the quest isn't met or no layer is ready.
- **Upgrade tracks:** `Upgrades.canBuy` checks the price, and that quests have put the level on sale. Core Boost is passed to `Wallet.earn` with the plot's levels. After buying Belt Speed, the server issues the `SetTier` commands from `Upgrades.beltCommands`; a new belt, bridge, splitter, sorter, lift, or cargo tube is placed at `Upgrades.placeTier`.
- **Live and offline rates:** `EconomyService` maintains two rings per plot, of what the belts earned: `60` one-second buckets, and `60` ten-second buckets that cover 10 minutes. Both count only lasting earnings: Core Boost and Core Shards are in, variant multipliers and Friend Boost are out. Time under an overcharge or a server event's speed-up, and the `30` seconds after it (`Tuning.boostTailSeconds`), when the extra goods on the belts sell, is also left out of the ten-second buckets. `cashPerSecond` shown on the HUD is the mean of the last `10` seconds. The **offline rate** saved on leave is the mean of the last 10 minutes, or of the last 2 if that is more, but at most `3` times the 10 (`Tuning.vault.mostOfLongPermille`; see [Offline earnings](game-design.md) for why). Each ten-second bucket also keeps the most the plot would have sold for in that time (`Wallet.standing`), and those that the last visit's rate fills keep what stood on joining. When the plot would sell for less now, only `value now / most then` of a bucket counts. So selling lowers the rate at once, and as much standing again, by an undo or a rebuild, brings it back, never to more than was earned. The most is forgotten with its bucket. A plot without a Drill can't earn, so it counts as worth 0, and if that is how it is on joining, the last visit's rate is dropped and the Vault pays nothing for it. Belts are free, so the goods on them go on selling once the rest is gone: after a sale, only as much sold counts, by value, as the plot has made since (`Wallet.madeSince`). The HUD's rate counts all of it. What is saved is the rate after this, so a factory that was sold before leaving stays at 0 on later visits. What stands is priced in full on joining and in a tick that sells something. Otherwise what was paid for building is added. `Sim.measureRate` is kept for balance tooling only; it is too slow to run when a player leaves.

### 2.4 Hand mining

- `MineHit { floor, node }`: the server checks the hit cooldown (`0.4 s`, with a small tolerance), confirms the node is on a floor the player has unlocked, and checks that the character is within reach (`10` studs of the node's bounding box, plus `4` for lag). Each hit that lands raises the player's `PickaxeSwings` attribute, which shows the swing to everyone else.
  - On an ore node, the backpack gains ore (`1`, or the Pickaxe Power upgrade amount; three times that on a Hyper Vein).
  - On a Geode (`geode`) node, every sixth hit cracks a geode on the spot and puts a random gem (using the same weights as the Geode Cracker (`cracker`)) straight into the backpack with the full rarity reveal. Hand-mined geodes never enter the backpack as geodes, and there is no geode cracking at the Core Drill (`core`).
- Every `0.25 s`, the server checks players with a non-empty backpack against their plot's sellers (Core Drill (`core`) intakes and Cash Portals (`cash_portal`)): being within `12` studs sells the entire backpack. Hand sales pay through `EconomyService` and count toward Core Quests exactly like belt sales.
- **Hyper Vein:** `VeinService` keeps a per-plot timer (`240` to `360 s`, running only while the owner is in the server and has a floor with nodes; half that with layer 6's reward) that marks one node for `60 s`, on the floor the owner stands on if it has ore. The fifth hit issues a sim `Boost` through `SimService.issue` on every Drill (`drill`) and machine on that floor (`x3`, `600` ticks). A `Boost`'s `untilTick` counts the plot's own ticks. Anyone within reach of the vein may hit it with `MineHit { plot }`: their hits count towards the fifth, and they keep the ore. A Recore ends a vein or overcharge on a floor it shuts.
- **Meteors and the Giant Geode:** `StrikeHit { id }` is checked by `EventService` (it exists, it's the player's own or public, they've reached its layer, and they're within reach: `10` studs of a meteor's edge, `12` of the geode's, plus `4` for lag), then by `MiningService` for the pickaxe's cooldown and rate limit.

### 2.5 Variants

- `LuckService` keeps, per plot and per variant, a countdown drawn (with `Fresh`: see [Rolls](#26-rolls)) from an exponential distribution using the content mean divided by the player's luck (combining Collection luck at `+1%` per `10` found Collection entries, claimed or not, once unlocked, Friend Boost or other luck sources, and server events). No countdown runs before the guaranteed first Shiny.
- When a countdown fires and the plot has an active Drill (`drill`) (one whose status is `Working`), `LuckService` issues `SetNextVariant` through `SimService.issue` on a random active Drill. If no Drill is active, the roll is held until one is. A Drill gets one at a time: with more due than there are free Drills, the rest wait. A variant is given only once it is dug. If its Drill is removed first, it goes on another: a running one on the same ore if there is any (it waits if those have one already), else one on the same layer, else any. If that happens within `6 s` of `Reward Variant`, before the client has shown the find's card, `Reward VariantOff` takes the card back until the next Drill has it. If it is later, the player is told once more with the next Drill, and never a third time. A Recore drops the ones not dug, but for a first Shiny still owed. Rolls never run for offline players.
- During layer-1 onboarding, the guaranteed first Shiny (`shiny`) is forced onto the next ore when layer-1 Core Quest 3 reaches `5` of `10` Sun Bars (`sunstone_bar`).

### 2.6 Rolls

- **What a client may know:** a client can be changed, and it has all the code and everything it is sent. So nothing it is sent may say what will be rolled, only what has been.
- **`Fresh`** (`src/server/sim/Fresh.luau`) makes the server's random numbers: SHA-256 hashes of a counter and a secret made of four of Roblox's random GUIDs. Neither the secret nor any other GUID from there may be sent to a client. `math.random` won't do: its next numbers follow from a few of its last ones. Nor will hashes of one seed: a seed of 32 bits can be found on a PC by trying them all against what it gave.
- **Every gem and rare variant** is rolled with a new number from `Fresh`: Geode Crackers through the tick's luck, and hand-mined, meteor and prize gems, the waits between variants, and the Drill each goes on in `MiningService` and `LuckService`.
- **Timers** (Hyper Veins, Rush Quests and server events) still follow from one seed each, drawn from `Fresh`.

## 3. Network contract (`src/shared/net`, generated with Blink)

Generated network code is not committed; it is produced by the build, test, and check scripts (with the server half generated into `ServerScriptService`).

### Server to client

| Message | Reliability | Payload | When |
| --- | --- | --- | --- |
| `PlotState` | reliable | `plot, ownerUserId?, unlockedFloors, layout?` | On join and on change, to everyone; also sent with a layout in answer to `Unsubscribe` |
| `PlotSnapshot` | reliable | `plot, tick, snapshot (buffer)` | Answer to `Subscribe` and to a resync (sent together with a `Clock` message). Made once per plot and tick, however many ask |
| `PlotCommands` | reliable | `plot, tick, commands[]` | Every tick that has commands, when applied, to subscribers |
| `TickLuck` | reliable | `tick, luck` | After each tick on which something was rolled, once to each subscriber of any plot it was rolled on |
| `PlotHash` | unreliable | `plot, tick, hash` | Every `50` ticks (on a different tick per plot), to subscribers |
| `Clock` | unreliable | `tick, serverTime` | Once per second to everyone, at once when the server drops ticks, and with each snapshot |
| `Wallet` | reliable | `cash, cashPerSecond, sparks, shards, lifetime` | At most `5` per second, to the owner, only on change |
| `FriendBoost` | reliable | `permille, friend?` | On joining and on change, to the owner: what friends in the server add to every sale, from the same rule that pays it (`Wallet.friendPermille`), and the name of the one who came when it went up for one friend |
| `Progress` | reliable | `layer, quest, sold, count, coreCharge, met, ready`; `quest` is past the layer's last when they are all done; `met` says the quest waits to be claimed, and `ready` is the layer a break-through would open, or 0 | At most `5` per second, to the owner, only on change |
| `Unlocks` | reliable | `buildings[], tiers[], upgrades[], tracks[], codexLuck, codexFound, codexTotal, recipes[], recores, cleared, recoreReady, beacon` | On join and on change, to the owner |
| `Backpack` | reliable | `count, capacity` | On change, to the owner |
| `Reward` | reliable | One of `QuestMet { layer, quest }`, `Quest { layer, quest, sparks }`, `Finale { sparks, beacon }`, `Recored { shards, recores }`, `Breakthrough { layer, cash }`, `Variant { variant, item? }` (`item` is the one the Drill digs next), `Discovery { item, variant }`, `Claimed { sparks }` | To the owner, just before the `Progress` and `Unlocks` that go with it: drives fanfare |
| `Codex` | reliable | `items[]` of `{ item, found, claimed }`, with one bit per variant (`none` first) | On joining and whenever an entry is found or claimed, to the owner, at most once per server step. The HUD's unclaimed count comes from it |
| `MineResult` | reliable | `floor, node, hit` (`Ore`, `Crack`, `Gem`, or `BagFull`), `plot` when it was someone else's | Answer to a `MineHit` that landed |
| `StrikeResult` | reliable | `id, hit` | Answer to a `StrikeHit` that landed |
| `Rush` | reliable | One of `Offered { item, count, sold, endsAt, cash, sparks }`, `Progress { sold }`, `Won { cash, sparks }`, `Missed` | To the player whose Rush Quest it is. Times are `GetServerTimeNow()` |
| `BagSold` | reliable | `cash, items[], floor, x, z` | When the backpack sells, with the seller's first cell |
| `UpgradeResult` | reliable | `id, ok, reason, count` | Answer to `BuyUpgrade` |
| `BuildResult` | reliable | `requestId, ok, reason, tick` | Answer to `BuildRequest` |
| `Blueprints` | reliable | `layout (buffer)` | On joining and after a Recore, to the owner: the floors saved before the last Recore |
| `RebuildResult` | reliable | `floor, ok, reason, changes, cash` | Answer to `RebuildFloor`. With `CannotAfford`, `cash` is how much is missing; with `Waits`, `changes` is the floor that has to be built again first |
| `OfflineVault` | reliable | `cash, seconds, permille, capHours` | On joining with cash in the Offline Vault |
| `FactoryRefund` | reliable | `count, cash` | On joining, when some buildings no longer fit |
| `Volumes` | reliable | `music, effects, machines, muted, visualFx, hideOthers` | On joining: the player's saved sound volumes, in steps of `0` to `10`, the Visual FX level, and whether other players' items are hidden |
| `Remembered` | reliable | `hotbar[], told[], floor` | On joining: the Build bar by slot, the notes and tips already had, and the floor last on (0 when not known) |
| `Leaderboards` | reliable | `deepest, richest, rarest` | To everyone, when the live figures change |
| `WorldEvent` | reliable | One of `Vein { plot, floor, node, endsAt, hits }`, `VeinEnded { plot }`, `Overcharge { plot, floor, endsAt, helper? }` (`endsAt` 0 when it ends), `Helped { player }`, `Schedule { event?, startedAt, endsAt, nextAt }`, `Strikes { strikes[], all }` (each strike says whether it is a new player's own meteor, `mini`, and when it goes if it isn't mined, `endsAt`, 0 if never), `Struck { id, left, crew, hitters[] }`, `StrikeGone { id, mined }`, `BeaconLit { plot, from, tier, player }`, `RareFind { player, item, variant }`, `Prize { event, sparks, cash, gems[] }` (the Giant Geode's, to those who hit it when it cracks), `Thanks { event, sparks, cash, escaped }` (Sparks for taking part, and the cash the player's part earned, as an event ends), `EventCash { event, cash, total }` (cash the player's part in an event just earned: the Giant Geode's prize, or the meteor ore's share of a bag sold, by value; `total` is the running event's so far, 0 once it is over) | To everyone, but for `Helped`, `Prize`, `Thanks` and `EventCash` to the one they're for, and `RareFind` to everyone but the finder. Times are `GetServerTimeNow()`. A joining player gets the schedule, the strikes and everyone's veins |

### Client to server

| Message | Payload / Notes |
| --- | --- |
| `Subscribe` | `{ plot }` |
| `Unsubscribe` | `{ plot }`; answered with a `PlotState` carrying the plot's layout |
| `BuildRequest` | Ordered list of up to `500` actions, applied all-or-nothing for one rate-limit token |
| `RequestResync` | `{ plot }` |
| `MineHit` | `{ floor, node, plot? }`; `node` is its place in the floor's list, and `plot` is someone else's whose Hyper Vein it is. Dropped unless it's in reach and the pickaxe has cooled down |
| `StrikeHit` | `{ id }`: a meteor or the Giant Geode |
| `ClaimQuest` | Claims the current Core Quest once its target is met. Shares the claim rate limit with `ClaimReward` |
| `BreakThrough` | Opens the next layer once the last quest is claimed, and pays its Cash; the client plays the ride on the `Reward Breakthrough` |
| `ClaimReward` | `{ item, variant }`: a Collection entry |
| `ClaimAllRewards` | Claims every found, unclaimed Collection entry for one rate-limit token, answered with a single `Reward Claimed` |
| `BuyUpgrade` | `{ id, max }`: the next level of an upgrade track, or with `max` as many as can be paid for |
| `Recore` | Asks for a Recore |
| `RebuildFloor` | `{ floor }`: builds as much of a floor's saved blueprint as the player can pay for. `rules/Blueprints` works out what, with `rules/Flow` for what each step does to the income. On a large factory that takes a second or so of work, so the server spreads it over frames, at most 8 ms each, and checks the result against the plot as it is by then; the client works out the same for the button's price, at most 3 ms a frame, and keeps it until the plot or the cash changes it (`rules/RebuildPlans`) |
| `ClaimVault` | Collects what the Offline Vault holds |
| `SetVolumes` | `{ music, effects, machines, muted, visualFx, hideOthers }`: cleaned by `rules/Volumes` and saved in `settings`. The client sends it once the player stops changing them |
| `SetRemembered` | `{ hotbar[], told[], floor }`: cleaned by `rules/Remembered` and saved in `remembered`. The client sends it 2 s after it changes |
| `Arrived` | The player is past the title and sees their plot, once for each join. A first Shiny still owed from an earlier visit waits for it, and for the Offline Vault to be collected, but for no more than `60 s` of play. Until it comes, only seconds in which the player moves count as play |

### Validation and encoding

- A player may send `300` messages at once and `60` a second, of all kinds together (`MESSAGE_LIMIT`). The server drops the rest unread (`server/sim/Flood`), because even a message that its service refuses costs a few microseconds, and one packet can hold a hundred thousand. `generateNet` in `scripts/lib.mjs` puts this check into Blink's output, with one that drops anything that isn't a buffer, which counts as a message.
- Every client message is validated for type and range by Blink (which drops malformed messages before they reach handlers) and then checked by its owning service. Bad messages that reach a service are dropped and counted; nobody is kicked yet.
- **Command encoding:** `kind` (`u8`), followed by fixed fields (`floor` `u8`, `x` `u8`, `z` `u8`, `rot` `u8`, `tier` `u8`, `config` `u16`, `typeIndex` `u16`, `buildingId` `u32`), with batches encoded as arrays. Commands are sent when applied, and the server applies exactly the packed form so clients cannot diverge through rounding or defaults.

## 4. Client systems (`src/client`)

### 4.1 Mirror sim (`SimClient`)

- Keeps one local `Sim` world holding a plot for every active subscription. Each subscription begins with a `PlotSnapshot` (accompanied by a `Clock` message) and then applies incoming `PlotCommands` and `TickLuck` at their stamped ticks.
- **Signals and state:** exposes `plotAdded`, `plotRemoved`, `snapshotLoaded`, `ticked`, and `layoutChanged` signals, along with `SimClient.renderAlpha` for frame interpolation and `SimClient.layout` for unsubscribed plots. `layoutChanged` also fires when an unsubscribed plot opens a floor.
- **Clock:** the client estimates the server tick from `Clock` messages using a smoothed offset, which jumps instead when it is more than `4` ticks out, and simulates up to `serverTick - delay`. `delay` starts at `4` ticks and adapts between `3` and `8` ticks based on observed command lateness, rising at most `1` tick per second and ignoring the first `5` seconds after joining. A connection that is too slow for `8` goes on up to `20`, but only while messages have come too late for `8` in at least `3` seconds in a row, which a server stop or a burst of slow messages doesn't do. Once `10` seconds of messages have needed less, it comes straight back to what they needed, or to `8`. Below that it falls by `1` tick every `10` seconds. The client steps `0`, `1`, or `2` ticks per frame to converge (never more than `4` ticks in one frame, except right after loading a snapshot, when it may fast-forward in slices of `20` ticks per frame). A client more than `30` seconds behind resyncs instead of catching up. One more than `6` ticks ahead, as after a server stop of over a second, goes back to where it should be rather than wait there, and a plot that has run those ticks resyncs. A plot whose snapshot is newer than what is being played only waits.
- **Late luck:** a craft doesn't use its roll until it is done, so luck may come after its tick has run and be filled in with nothing to see. If a craft could be done on the next tick and its luck still hasn't come, that plot waits for it. So it does for the next tick's own luck when a Geode Cracker would start and end a craft on that tick, as an overcharged Mk 3 one can. If that Cracker first needs room for its gem, the client follows the belts in front of it, and waits only when they are sure to take one: where belts merge it can't tell, so there it guesses and resyncs. It waits for up to `10` ticks behind the others (`LUCK_TICKS`), and then catches up. The commands of the ticks it holds back wait too, so a build asked for meanwhile keeps showing as on its way until its tick has really run. Past that it guesses the commonest gem and resyncs. It doesn't wait at all if commands, luck or a snapshot of a later tick have come, because messages come in order. While luck is missed, hashes aren't checked. Late luck doesn't raise `delay`.
- **Resync:** on a late command (stamped tick already simulated), a `PlotHash` mismatch, or falling more than `30` seconds behind, the client sends `RequestResync`, keeps rendering the stale world until the fresh snapshot arrives, and then swaps it in. Resyncs are counted silently with nothing shown to the player. More than `3` resyncs in a minute raises `delay` to `8`, if it is less; those within a second of each other count as one, since one bad moment can put every plot out. For the same reason the server lets a client ask for `6` resyncs at once, one for each plot, and then one every `2` seconds. A build that the server has agreed to keeps showing as on its way until the copy has it: it ran that tick with its commands, or a snapshot or a matching hash of that tick or a later one came. Having passed the tick is not enough, as the commands may have come too late for it.
- **No answer to a build:** if the server is heard from for `10` seconds (`ANSWER_SECONDS`) without answering a `BuildRequest`, the client gives up on it (`BuildClient`): the ghost goes, Undo works again, the player is told to try again, and the plot is resynced. It is never sent again, so nothing is built or paid for twice. If the server does it late after all, it shows like any other build and joins the undo list, or, when it was itself an undo, takes its step off the list.
- **Subscriptions:** the client always subscribes to the local player's plot. Another player's plot is subscribed while the camera is inside it or within `160` studs of its bounds, and unsubscribed after `10` seconds outside `220` studs. A snapshot for a plot the client no longer mirrors (it changed hands as it was asked for) is answered with `Unsubscribe`, which brings its layout. Unsubscribed plots still render their buildings (from the last known layout sent with `PlotState`, including the layout returned on `Unsubscribe`; see [Factory renderer](#42-factory-renderer)) with scrolling belts, but no items.

### 4.2 Factory renderer

- **Buildings:** cloned models from `Assets`, one per building, parented under a per-plot, per-floor folder and positioned with `WorldConfig.cellToWorld`. The renderer listens to `SimClient` (`plotAdded`, `plotRemoved`, `snapshotLoaded`, `ticked`, `layoutChanged`), diffs applied commands, and never rebuilds a floor wholesale except on snapshot load. For unsubscribed plots, the server includes a compact layout in `PlotState` (sourced from `SimService.layout`) and updates it on change at most once every `2` seconds.
- **Belts:** moving arrow parts over a plate that covers the modelled arrow, driven by one shared clock, only for belts within `110` studs and up to the tier's cap.
- **Spin and Bob parts:** updated in one loop per frame via `BulkMoveTo`, only for buildings within `120` studs whose status is `Working`.
- **Items:** pooled parts (one mesh per item type; variants add a colour and a small attached effect) moved once per frame with `workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)` behind an `ItemMover` interface so the movement strategy can be swapped. Positions come from `world:forEachItem` and are interpolated between the last two ticks using `SimClient.renderAlpha`. A resync gives items new ids, so the renderer must not slide items across the floor after one.
- **Visible item caps:** capped by quality tier (`150` / `400` / `900`). Selection priority: the floor the camera is on, nearest lanes first, then adjacent floors. Items beyond the cap are simply not drawn. The tier adjusts automatically from measured frame time (drop a tier after `3` seconds under `40` fps; rise after `20` seconds over `55` fps). Players have no setting for it; a test can hold it still with the `FactoryQuality` attribute on `workspace`.
- **Effects:** sale coins, variant beams, and machine puffs are triggered from the local sim's per-tick events for subscribed plots, restricted to the camera's floor and budgeted per second.

### 4.2.1 Performance

Measured in a Studio playtest with `tools/perf` (see its [README](../../tools/perf/README.md)): the simulated player's end-of-game factory placed on one plot, a Meteor Shower running and quality fixed at tier 3. `src/client/FrameProbe.luau` times every per-frame loop of the client by name; it only runs in Studio when `workspace.FrameProbe` is set before the playtest. The other five plots were empty, because a Studio playtest simulates one player.

Where the client's script time goes, in order, on the busiest floor:

1. **Factory view** (`FactoryView` frame): moving the items is most of it, then the belt arrows and the machines.
2. **Hover card and picking** (`Inspect`): finding what the pointer is on, every frame the pointer is over the world. Since cut by more than half (see the end of this section), which puts it third.
3. **Local simulation and per-tick drawing** (`SimClient`): the simulation itself is cheap; placing the items for the new tick is most of it.
4. **World pulses** (`WorldEffects`): the glow running up every part tagged `WorldPulse`, 20 times a second.

What grows with the factory is items moved, belt arrows and machine glows, all already culled to the camera's floor and the ones next to it. Rules that keep the frame cheap:

- **Skip what can't be seen, when it catches up by itself.** Pulses, spinners and bobbers depend only on the time, so ones off the screen are not touched and are right again on the first frame they could be seen (`world/InView`, with `Eye.cone`'s margin for the camera turning). Pulses step 20 times a second, so after the camera cuts to another view (it moves over 16 studs or turns over 8 degrees between two steps), every pulsing part is given its colour once.
- **No CFrame where a position will do.** Searches over every item (what the pointer is on) lerp positions, not CFrames.
- **Budget the rest.** Items and belt arrows are capped by quality tier, and far or unseen items are moved less often (see above).

Before and after the three fixes, measured back to back in one Studio turn: the same code with and without them, the same scene (542 buildings on four floors, about 520 items drawn, 612 pulsing parts), Studio on a hidden desktop and the processors 20 to 31% busy from other work just before each run. The times are milliseconds of script a frame. Other work still came and went during the runs, so each change is given against the systems it did not touch (the load).

| On the busiest floor | Before (ms) | After (ms) | After / before, for the same load |
| --- | ---: | ---: | ---: |
| World pulses (`WorldEffects`) | 1.55 | 0.17 | 0.14 |
| Spinning and bobbing props (`Spinners`) | 0.27 | 0.04 | 0.17 |
| Items under the pointer (`Inspect`) | 0.62 | 0.40 | 0.79 |
| Everything else | 8.54 | 7.06 | 1 (the load, 0.83) |

An earlier pair of runs on a busier PC gave 0.15, 0.12 and 0.56 for the same three. Looking straight down the shaft from the Top Level, almost every pulsing part is on screen, and these did not change (1.00, 0.98 and 1.09). On the busiest floor with Visual FX on Minimal, the spinners (0.38) and the item search (0.68) got cheaper but the pulses hardly did (0.90, and 0.97 in the earlier pair); that is not explained yet. A Lua heap that went from 812 to 835 MB in five minutes, in one baseline run, is too little from one run to call a leak.

**The hover card and the search under the pointer.** The card's words are worked out again four times a second while it is up. It keeps what it shows when they say the same (`Facts.same`), and an icon is drawn again only when its name is another one, so a card resting on one machine makes nothing. The building under the pointer is searched for every frame, among boxes kept for each floor (`factory/Footprints`) and worked out again only when the plot's version goes up: a build, a removal, an upgrade or a floor opening. Measured the same way, before and after in one turn, with 828 buildings on all six floors (Layer 2 has the most, 146; Layers 5 and 6 have 143 and 141). Each figure is after / before for the same load, from everything but `Inspect`:

| | Hover card at rest, layer 2 | Walking layer 2 | Layer 5 | Layer 6 |
| --- | ---: | ---: | ---: | ---: |
| `Inspect`, all of it | 0.45 | 0.43 | 0.39 | 0.42 |
| Building under the pointer | 0.17 | 0.15 | 0.15 | 0.17 |
| Refreshing the card | 0.03 | 0.04 | 0.03 | 0.02 |
| Objects made in the card a second, before and after | 247 and 0 | 241 and 0.6 | 242 and 0 | 236 and 0 |

On Layers 5 and 6 the five costliest are the factory view, the local simulation, the hover card, the spinners and the world labels, in that order: the same systems as on the other floors, and nothing new stands out. With the HUD laid out for a 667 x 375 phone there is no pointer, so the hover card costs next to nothing and neither change shows.

### 4.2.2 Memory over a long session

Players leave the game running for hours, so nothing that comes and goes may leave anything behind.

- **Vide takes things out of the game but doesn't destroy them.** Roblox keeps an Instance for as long as one of its own listeners refers to it, or to something it is in, so an Instance like that has to be destroyed or have its listeners disconnected when its scope ends. `Modal` destroys its window and `Tooltip` disconnects its listeners, which covers every screen and button. Anything else that connects a listener by hand does the same in `Vide.cleanup`.
- **A pool keeps parts, not what they were used for.** A spare in `Items` lets go of its plot, as a plot that is sent again is a new one.
- **A cache of lines that players' numbers go into has a cap** (`ui/Measure`).

`tests/uikit.luau` runs the real UI under Lune on stand-in Instances that are kept and let go of by Roblox's rules. `ScreenLeaks`, `HudLeaks` and `LongSession` use it to open, close and repeat things, and fail if one Instance is left, or one function that still runs every frame or on input. A new screen goes in the list in `ScreenLeaks`, and a new thing that comes and goes on the HUD in `HudLeaks`.

### 4.3 Build mode

- The client runs `Placement.canPlace` against its mirror sim for instant ghost feedback, then sends a `BuildRequest` through `BuildClient`. Each `BuildClient` request exposes `onAnswer` (fired when `BuildResult` returns the server's decision and tick) and `onApplied` (fired when the mirror sim reaches that tick and applies the change). The ghost stays visible as a pending building until `onApplied` fires (normally `0.3` to `0.5 s`); a failed `BuildResult` in `onAnswer` removes it with a shake and displays the reason.
- A belt drag sends one batched `BuildRequest` containing an ordered list of actions, with Bridges (`bridge`) auto-inserted wherever the path crosses an existing straight belt once Bridge is unlocked (submitting the removal and Bridge placement together). Before Bridge is unlocked, crossing an existing belt is blocked and turns the ghost red at the crossing cell.
- The preview also knows how many buildings a floor may hold (`tuning.buildingsPerFloor`, 500): what would go over shows red with "This layer is full" before it is sent (`Quote.run`).
- Undo is client-side bookkeeping of the inverse requests (last `30` steps); the server simply receives normal build requests. `BuildClient` applies requests in the order the server did them, a late one too, so steps are kept in that order. `SimClient.plotReset`, fired when the plot's layers are shut again, clears them after a Recore.
- A press that is under way is called off just before the keys of build mode are turned off (`Input.onOff`): Roblox lets go of held keys as their `InputContext` goes off, and that must not count as the player letting go.
- What takes the camera from the player (a touch drag, a look at a find, the ride of a breakthrough, the finale) does it through `camera/CameraHold`. It goes back to the player, as wide as it was, only when nobody has it any more.
- Cash displayed while building equals the server's Cash minus the total cost of pending requests.

### 4.4 State store

Everything the HUD displays flows through `src/client/state/Store`. Network handlers write to the store; UI modules read from it. No UI module listens to the network directly.

`src/client/play` holds the client's side of mining, selling and quests: `PlayerState` writes the server's messages to the store, `Pickaxe` swings and reports hits, `Sales` shows what sells, and `Cues.played` fires for everything that should make a sound.

## 5. Saving

### 5.1 Where saves are kept

`src/server/save` hides this behind `SaveTypes.Keeper`, which opens one player's save in one server at a time. `Saves.choose` picks the keeper when the server starts:

| Where the server runs | Keeper | Data store |
| --- | --- | --- |
| The live game | `ProfileSaves`: ProfileStore on data stores. Never falls back to memory, as everything done would be lost | `Players` |
| Studio, published, with API access enabled | `ProfileSaves` | `StudioPlayers`, so testing can't touch players' saves |
| Studio otherwise, including an unpublished place | `MemorySaves`: kept until the playtest stops | none |

- **When it saves:** every 5 minutes, when a layer becomes ready to break through, at a Breakthrough, at the finale, after a Recore, when the player leaves, and when the server shuts down.
- **One server at a time:** a server that wants a save asks the one that has it to let go, and takes it after about 45 seconds without an answer. The player is made to leave the server that lost it, and nothing that server does can reach the save any more.
- **Coming back to the same server:** a last save that fails is tried again until it gets through, or another server has the save. If the player is back in the same server before then, they get what it would have written, as long as no other server has saved since, and it's written at once. (ProfileStore alone would open the older save and drop the newer one.) Every save has a `stamp` of its own, so the server can tell who wrote what it opens, even when Roblox stored a write and reported an error. A save that was opened but never played, because it couldn't be used or its player had gone, keeps its `stamp`. Two rare cases are left: see [Known issues](../known-issues.md#open). A save that is still open or opening for the player's last visit is waited for.
- **A save that won't open:** it's tried again for 2 minutes, while the player can't build or earn. Then they're told and made to leave. A save that can't be read, or that a newer version of the game wrote, makes them leave at once. None of these change the save.

### 5.2 What is saved

`SaveShape` has the shape, its version number, and the migrations that bring old saves up to date, in order. Anything missing from a save is filled in from a new player's, so adding a field doesn't need a migration. New content is the exception: see [An older server](#54-an-older-server).

- **Saved:** `wallet`, `progress`, `upgrades`, `codex`, `settings`, the `factory`, `blueprints` (the floors kept across a Recore, packed like the factory), the Offline Vault's contents, `offlineRate`, `offlineMean` and `offlineSeconds` (the ten-minute mean it came from, and how much of the ten minutes there was to measure), `seenAt`, when the save was last written, its `stamp`, and `remembered` (`rules/Remembered`): the Build bar's building ids by slot, the ids of the guide's notes and tips already had, and the floor the player was last on. The client sends `remembered` (`SetRemembered`) 2 s after it changes; the server keeps only building, note and tip ids from the content tables and a floor there is, and sends it back (`Remembered`) as they arrive.
- **The factory:** a list of buildings for each floor, in the order they were placed, as `{ typeId, x, z, rot, tier, setting }`. The setting is a Sorter's filter or another building's `config`, and left out when it's 0. Ids are strings, so the content tables can change order. 500 buildings take about 10 KB. The biggest save there can be, with 500 buildings on all six floors and as many again as blueprints, is under 300 KB; a data store takes about 4 MB for each player.
- **Not saved:** items on belts, machine buffers, timed boosts, the backpack's contents, and the variant clock. A returning factory starts empty and refills within seconds.

### 5.3 Coming and going

- **Join:** open the save, open the floors reached without the explosion, unlock the boosted recipes, then place each building with an ordinary `Place` command. Subscribers get a snapshot on that tick instead of the commands, so the factory is simply there. Buildings that don't fit any more are paid back at their price. To take a building out of the game, write a migration that removes it and pays for it, as its price goes with it.
- **Offline earnings:** `offlineRate x vaultRate x min(away, vaultCap)`, added to the Offline Vault, which keeps it until the player collects it or does a Recore, which counts it towards the Core Shards. Less than a minute away pays nothing. The saved `offlineMean` counts as the last `offlineSeconds` before the next visit, so a short visit doesn't undo it, and a first visit of 2 minutes doesn't weigh as much as 10. It is the mean and not the rate, because the rate can be 3 times the mean, and the next visit's could then be 3 times that. A save whose mean is missing, or can't have given its rate, was last written by a server from before the mean was kept, and starts from its rate once (`Wallet.carried`).
- **Leave:** bring the data up to date (`PlayerData.saving`), save it, then let go of it (`PlayerData.released`), which frees the plot. A factory that was never put back is never saved over. Commands waiting for the next tick count as done, because they've been paid for.

### 5.4 An older server

Servers from before an update keep running until they are restarted or empty, so a player can take a newer save to one. It would drop what it doesn't know: a building goes from the factory with nothing paid back, and a Level or an upgrade level is lowered. So such a save has a higher `SaveShape.VERSION`, and the older server turns it away:

- **What the player sees:** they are made to leave with "This server is out of date. Your save is safe. Rejoin to play." (`Strings.save.tooNew`). Nothing in the save changes.
- **Why a release needs a restart:** Roblox may put them back into the same old server, which turns them away again, until it is gone. So a release that raises `VERSION` restarts the old servers: see [Every update](../before-publishing.md#every-update).

**When to raise it:** a release that adds a building, a Level, an upgrade level, an item, a quest, ore somewhere new, room for more buildings or anything else in `tests/savedcontent.luau` raises `VERSION` by one, with a migration that may do nothing. That file lists what the current version can hold, and a test fails, saying what to do, when the game has more. One step covers a whole release. Taking content out needs no new version for this, though it may need a migration of its own. New Codex finds, notes and tips don't need one either: finds are kept, and a note or tip is at worst said again.

## 6. Security checklist

- No remote accepts a price, a reward amount, a plot id that does not belong to the sender (except `Subscribe`), or a tick.
- All remotes are rate limited per player.
- Position checks for hand mining, selling, and player lifts use the server's view of the character with generous tolerances; failures are dropped silently rather than kicking the player.
- The server never creates building or item `Instance`s, so nothing an exploiter deletes locally affects authority.
- Developer shortcuts (`PlayDebug` and `SimDebug`) exist only behind `RunService:IsStudio()` and have no remotes in live servers. In Studio, press K or click the "Dev" tab in the top bar to open the developer panel; it calls a Studio-only `DevPanel` RemoteFunction, and the server accepts only the commands and argument ranges in `shared/dev/DevCommands`. Chat commands in Studio: `/cash`, `/sparks`, `/quest`, `/layer`, `/recore`, `/rebuild`, `/away`, `/factory`, `/variant`, `/event` (including `/event end` and `miniMeteor`), `/hyper`, `/rush`, `/find`, `/leaders`, `/boards`, and `/friends`.

## 7. Test plan

- **Lune:** simulation tests ([Simulation spec](sim-spec.md#9-required-tests)), content validation, number formatting, world maths, and command encode/decode round trips.
- **Studio, one client:** build a starter line using scripted `BuildRequest`s; assert Cash rises at the expected rate and Core Quest completion unlocks the next building.
- **Studio, two or more clients (`test-multiplayer`):** client A builds while client B stands in A's plot; after `60` seconds both mirrors report the same hash as the server at the same tick; force a resync and verify recovery; verify A's plot clears for B when A leaves.
- **Soak:** a scripted load harness fills a floor (`500` buildings) and runs for `10` minutes; record server tick time, client frame time, resync count, and memory.
- **Balance simulator (Lune):** plays the content data through the real simulation as three kinds of player; reports time to each Core Quest and layer, and how often there is something to buy; fails CI if the pacing drifts outside the targets in [Game design](game-design.md#5-the-first-layer).
