# Known issues

What is still open in v1, as of December 2026. Remove an entry when it is fixed or tested.

## Open

- **Server falls behind now and then:** the server logs a few "fell behind" warnings in a session, each skipping 1 to 13 simulation ticks. They were seen at startup and around a Recore and a Shop click. The cause is not known.
- **Layer 3 balance has no slack:** active play on layer 3 earns exactly the 1.30x over idle that `node scripts/balance.mjs check` requires. A small tuning change there can fail the check.
- **Layer 5 can run out of things to buy:** in the pacing check, when the simulated active player claims quests 2 s after they're met rather than 3 s, its second run reaches layer 5's last goal with every Core Boost level bought, and has nothing to buy for 89 s (the limit is 20 s). Before quests waited for a claim it was 6 s short of the same wait.
- **Casual layer 3 has a slow goal:** the casual simulated player's third quest on layer 3 takes up to 261 s, so the pacing check allows 270 s deeper than layer 1, up from 240 s. Taking a few seconds to claim each quest changes the order it builds in, and it builds the Assemblers before enough Forges.
- **Faint lines in a belt drag's preview:** each green belt ghost still shows the dark roller bar at one end of the belt model, so a dragged run has a faint line between cells. The plate under it is one piece. A lighter roller in the belt model, or a ghost-only belt look, would remove it.
- **The part card can cover the edge of a ghost on a phone:** in build mode on the phone layout, the card sits between the tools and the middle of the screen, so a ghost right in the middle can sit partly behind its right edge. It never covers the HUD.
- **Small label overlaps:** the quest panel can clip the Item Lift's "Exit blocked" sign at one angle.
- **Three unit tests may be flaky:** `play/Server > the pickaxe > can't hit what it can't reach`, `play/Server > a factory > earns by itself and counts towards quests` and `play/Server > the Codex > can be given a variant to find, for testing` have each failed once in CI and passed on the next run. The last expected `Ok` and got `NotUnlocked`: it places a Drill 0.3 seconds after completing a quest, so the unlock may not have landed yet.
- **The guide's first-time notes come back each session:** what the guide has explained once (the first Sparkling item, Hyper Vein, layer travel) and its once-a-quest suggestions are only remembered for the session, so a returning player sees the layer-travel note again.
- **Rare gem chances are rounded:** a gem's page says its chance from a Geode to the nearest 0.1%, at least 0.1%, so Ruby (0.09%) and Opal (0.01%) both read 0.1%.
- **Ore nodes sit in the same pattern on each layer:** each layer now dresses, turns and sizes its nodes its own way, but the nodes stand where they always did, in a mirrored pattern around the middle that is much the same from layer to layer. Moving them means re-laying that layer's factory in `tools/balance/plans.luau` and passing the balance check again; it is left to the economy and pacing work.
- **Two icons are drawn in code:** the star and meteor icons are not in the icon atlas yet.

- **Returning players land on their deepest layer:** the floor a player was last on isn't saved, so the arrival after the title takes a returning player to their deepest layer instead.

## Planned, not built

- Server leaderboards.

## Not tested

- **Sound by ear:** levels were set from measurements. Nobody has listened to the game.
- **Gamepad and touch input,** including Play on the title with gamepad A and a tap.
- **Real multiplayer play:** only scripted two-player event tests have run. The title on joining has only been seen with one player in the server.
- **Saving between sessions:** real saving is off until the place is published privately, which needs the owner's approval. The steps are in [pull request 20](https://github.com/zmm2025/roblox-automation-game/pull/20).
- **The last round of fixes in play:** each fix in [pull request 34](https://github.com/zmm2025/roblox-automation-game/pull/34) was checked in Studio by its author, but no separate playtest has confirmed them.
