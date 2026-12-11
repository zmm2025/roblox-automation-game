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
- **Core Drill:** a giant drill column on the shaft-side edge of the plot that runs down through every floor the player has unlocked. On every floor it has an intake that buys anything fed into it. It serves as the seller, the milestone counter, and the plot's signature landmark in one object. Extra sellers, called Cash Portals (`cash_portal`), can be bought later for convenience.
- **Floors and layers:** floor N is layer N. Each layer has its own biome, palette, ore, and node layout. Before a floor is unlocked it is solid rock; the cracked floor under the Core Drill glows with the next layer's colour.
- **Getting around:** a player lift pad on every floor (instant, with a whoosh) and jump pads back up from the shaft bottom. Falling into the shaft is harmless and fun: a glowing pool and a geyser launch sit at the bottom.
- **Top Rim (formerly the Rim):** a public ring around the top of the shaft joining the plots. It holds the spawn point of last resort, server leaderboards (Deepest Mine, Richest Miner, Rarest Find), the event stage, and the Codex monument. Keep it small; the plots are the game.
- **Public ledges:** each layer depth has a public ring ledge joining the plots at that depth, open to players who have unlocked that layer. Meteor events and hand-minable rare veins appear there. This is the "explore" space.

Buildings are drawn by each client from plot state; the server does not create building instances. Other players' factories are visible (buildings and scrolling belts always, moving items when close).

## 3. Layers

Version 1 ships six layers. Every layer keeps machines the same colours; only the cave changes. Player-facing layer, ore, and building names live in `src/shared/content/Strings.luau`.

| # | Layer name | Palette (walls / glow / accent) | Ore | New idea |
| --- | --- | --- | --- | --- |
| 1 | Sunstone Caves (formerly Sunstone Shaft) | violet / gold / cyan | Sunstone (`sunstone_ore`) | Dig, drill, belt, sell; Forge (`forge`) |
| 2 | Glowcap Hollow (formerly Mushroom Hollow) | teal / mint / pink | Glowspore (`sporeglass_ore`, formerly Sporeglass), Geodes (`geode`) | Splitter (`splitter`); Geode Cracker (`cracker`) for random gems |
| 3 | Prism Rift (formerly Crystal Deep) | cobalt / cyan / hot pink | Prism Ore (`prism_ore`, formerly Prism) | Crafter (`assembler`, formerly Assembler) with two inputs; Item Lifts (`lift`, formerly Lifts) |
| 4 | Magma Falls (formerly Magma Works) | plum / lava orange / yellow | Emberstone (`ember_ore`) | Power (boost only) |
| 5 | Storm Vault | indigo / electric yellow / white | Voltite (`voltite_ore`) | Sorter (`sorter`); alternate recipes |
| 6 | Star Core | indigo / magenta / mint-white | Stardust (`stardust`) | Cargo Tubes (not yet specified); finale |

Layers 5 and 6 require the first rebirth (see [Rebirth](#8-rebirth-recore)).

**One new verb per layer.** New items are free; new concepts are rationed.

## 4. What the player does

At every moment the player must have something to **buy**, something to **do**, and something **about to happen**. Players should never feel stuck waiting.

- **Build and rearrange:** Belts (`belt`), Splitters (`splitter`), and Bridges (`bridge`) are free. Removing a building refunds its price (for scaling-price buildings like Drills, the current price of the last unit owned, at `owned - 1`, so remove-then-rebuy is always free; for flat-priced buildings, the flat price) plus every Mk upgrade price paid on that building. No per-building price paid is stored. Downgrades do not exist; upgrades are refunded only by removing the building. Any building can be moved with its tier and settings. Drawing belts takes one drag. Machines pass along anything they cannot use, so a line never jams. Adding more machines along a belt processes more of what it carries.
- **Hand-mine:** a pickaxe is always in hand. Hitting any ore node on your plot pops ore into a small backpack (10 slots at start, upgradable); walking near the Core Drill sells it. Hand-mining is the first thing a new player does and stays useful: every few minutes a node on your plot becomes a **Hyper Vein** (formerly Rich Vein). Hitting it pays a burst of ore, and the fifth hit overcharges every drill on that floor (x3 for ~40 s). Active play should earn about 1.5x passive at every stage~.
- **Crack Geodes:** from layer 2, drills on geode nodes mine Geodes (`geode`) for the Geode Cracker (`cracker`), which breaks them into a random gem with a rarity beam. Hitting a geode node by hand cracks a geode on the spot every third hit and puts a random gem (same weights as the Geode Cracker) straight into your backpack with the full rarity reveal; hand-mined geodes never enter the backpack as geodes, and there is no cracking at the Core Drill. This is the game's "lucky block".
- **Chase quests:** the Core Drill always shows the current **Core Quest** (formerly Core Order): sell N of item X. Completing it unlocks something, awards Sparks (`sparks`), and charges the Core Drill. Completing a layer's last quest triggers the breakthrough.
- **Rush Quests (formerly Rush orders):** every ~5 minutes an optional timed quest appears (sell N of X in 3 minutes) for bonus Cash (60 s of current income) and 3 Sparks.
- **Server events:** triggered every 10 minutes (see [Server events](#9-server-events)).
- **Collect:** the Codex records every item and variant; each discovery has a claimable reward.
- **Upgrade:** Drills (`drill`), Belts, and machines have Mk tiers bought in place; Pickaxe Power (pickaxe), Bigger Bag (backpack), and the Offline Vault (formerly offline bank) have upgrade tracks.
- **Visit:** walk into neighbours' plots, view their rare finds on display pedestals, and ride their lifts.

## 5. First five minutes

| Time | Moment |
| --- | --- |
| 0:00 | Spawn on your own floor 1 (starting Cash is 0) facing the tutorial Sunstone node and the Core Drill. One arrow, no menus. |
| 0:15 | Five pickaxe hits sold at the Core Drill: **first sale**, Core Quest 1 complete, **Drill** and **Belt** unlock. Cash is exactly the price of the first Drill (10). |
| 0:35 | Place the first Drill on the highlighted node. |
| 1:00 | Drag the first Belt to the Core Drill: **first automatic sale**, fanfare, "+$/s" appears. |
| 1:30 | Core Quest 2 complete (25 Sunstone sold): **Forge** unlocks. |
| 2:00 | Place the first Forge; Sunstone becomes Sun Bars (`sunstone_bar`) worth 4x, visibly. |
| 2:15 | **Guaranteed first Shiny:** forced onto the next ore when Core Quest 3 reaches 5 of 20 Sun Bars, so the player sees it ride through the Forge and keep its shine. |
| 3:00 | Core Quest 3 complete (20 Sun Bars): **Bridge** and **Bigger Bag +10** unlock. |
| 4:30 | Core Quest 4 complete (60 Sun Bars): the Core Drill fires, the floor splits, and layer 2 floods the screen with a new colour. |
| 5:00 | A personal mini-meteor on the plot if no server event is due. Three goals are visible. |

The tutorial covers all four layer-1 Core Quests through the breakthrough and the 5:00 personal mini-meteor.

Targets with unaided new players: 90% reach first sale by 0:30, 80% own an automatic line by 1:30, and 70% are still playing at 5:00.

Unlock cadence: at least 10 purchases in the first 5 minutes; something meaningful every 60-90 s until minute 15, and every 2-3 minutes until minute 60. Layer 2 opens at ~4:30, layer 3 at ~15 min, layer 4 at ~35 min, and the first rebirth becomes available at ~60-75 min.

## 6. Economy

- **Currencies:** Cash (`cash`, starting at 0; buys everything in the factory), Sparks (`sparks`, earned only by play through Codex claims, quests, and server events; spent on Offline Vault upgrades and future convenience and cosmetics), and Core Shards (`shards`, earned from Recore).
- **Item values:** each layer has a headline product worth about 4x the previous layer's. Processing always at least doubles the value of what goes in. Raw ore always sells, so no layout earns zero.
- **Costs:** Drills scale x1.15 per drill owned of that layer; machines have flat prices; logistics are free. Mk upgrades cost about 8x base for 2x speed.
- **Throughput:** Mk 1 (formerly Mk1) Drill runs at 30/min; Mk 1 Belt carries 120/min (four drills fill a belt); machines match one drill at Mk 1. Belt, Splitter, Sorter, Bridge, and Item Lift all share the belt tiers and speeds (Mk 1 24, Mk 2 48, Mk 3 96 units per tick) and unlock together with the belt tier. Ratios are only ever 1:1, 2:1, or 4:1.
- **Core Quests:** paid in items sold, not cash, so money alone never skips a layer. Quest size is about 0.5-2.5 minutes of the target output for that stage.
- **Rare variants:** rolled on a **time basis per plot**, not per item, so big factories do not make them worthless. At base luck: Shiny every ~90 s (x10 value), Golden every ~10 min (x50), Prismatic every ~100 min (x500), Voidheart every ~17 h (x5,000). The chosen drill's next ore carries the variant, and it survives every machine (highest input wins). Luck multiplies the rates and comes from the Codex (+1% variant luck per 10 Codex entries claimed, unlocked at layer 2 quest 4), friends, and events, never from purchases.
- **Gems from Geodes:** separate items with their own rarity ladder (Common to Secret) that can be sold or used in late recipes.
- **Offline earnings:** when a player leaves, the server measures the factory's steady rate and banks `rate x 50% x min(time away, 8 h)`. The return screen opens the Offline Vault and counts it up. Offline Vault upgrades (bought with Sparks) raise it to 60% / 10 h and 75% / 12 h. No variants and no quest progress happen offline.
- **Monetisation:** no monetisation in v1. Never sell cash or luck in any future version.

## 7. Progression inside a layer

Each layer has 4-6 Core Quests. The first one or two can be met by hand-mining and one drill; the last needs a real production line. Each completed quest unlocks exactly one thing (a building, a Mk tier, or a plot upgrade) with its own fanfare, and the Core Drill's Core Charge meter visibly fills.

The final quest of a layer starts the **breakthrough**: rumble, the floor doors split, the next layer's glow floods upward, a 3-second ride down plays, the palette cross-fades, and the layer title slams in. This is the trailer moment; overspend on it.

## 8. Rebirth (Recore)

- **Unlock:** available after completing layer 4. Layers 5-6 require Recore 1 (the rock is too hard for the first Core Drill); later content adds two layers per Recore.
- **Resets:** Cash, all placed buildings on every floor (clearing building ownership counts), floors below layer 1 (re-locked), Core Quest progress, and Cash-bought upgrade tracks (Pickaxe Power and Bigger Bag).
- **Keeps:** every floor's layout as a **blueprint** (one tap rebuilds a whole floor for its Cash price once you can afford it), building and Mk tier unlocks already earned (so blueprints can always be rebuilt), the Codex, Sparks (`sparks`) and everything bought with Sparks (including Offline Vault upgrades), and cosmetics.
- **Gives:** Core Shards = `floor(10 x cbrt(lifetime cash / K))`, each granting +5% sell value; a visibly bigger Core Drill; and a new toy (such as bigger blueprints, starting with layer 2 open, or a pet drone that auto-collects Hyper Veins).
- **Pacing:** rebuilding must feel like a victory lap: minutes, not an hour.

## 9. Server events

Server events trigger every 10 minutes, last 60-90 s, and keep a countdown visible at all times. Events never pause factories, are joinable midway, and award 5 Sparks for taking part.

1. **Meteor Shower:** glowing meteors land on public ledges and plots; hand-mine them for ore bursts and geode gems.
2. **Gold Rush:** variant luck x5 for everyone.
3. **Overdrive:** doubles drills and machines only (sets `speedPermille` to `2000`); belts do not change speed.
4. **Giant Geode:** appears on the event stage in the shaft; everyone hits it against a shared meter, with rewards for everyone who took part.

## 10. Social

- **Rare finds:** Shiny plays a local beam and sting only. Golden triggers a local flash and camera push-in for the owner, plus one line in a small server ticker for everyone else (no banner). Prismatic and Voidheart show a full server banner (not chat).
- **Friend Boost:** +10% cash per friend in the server, up to +30%.
- Server-local leaderboards sit on the Top Rim.
- **Help drill:** hitting a neighbour's Hyper Vein benefits both players.
- No theft and no trading in v1.

## 11. Scope order

Ship a polished vertical slice of layers 1-3 first (the first 30 minutes), then add layers 4-6, rebirth, and events.

If scope must be cut, cut in this order: Cargo Tubes (not yet specified), alternate recipes, Rush Quests, Friend Boost, leaderboards. Never cut sections 4 through 7.
