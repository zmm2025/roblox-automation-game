# Known issues

What is still open in v1, as of December 2026. Remove an entry when it is fixed or tested.

## Open

- **Server falls behind now and then:** the server logs a few "fell behind" warnings in a session, each skipping 1 to 13 simulation ticks. They were seen at startup and around a Recore and a Shop click. The cause is not known.
- **Layer 3 balance has no slack:** active play on layer 3 earns exactly the 1.30x over idle that `node scripts/balance.mjs check` requires. A small tuning change there can fail the check.
- **Notices in Build mode sit mid-screen:** with Build open, lane notices still appear around the middle of the screen.
- **Small label overlaps:** the quest panel can clip the Item Lift's "Exit blocked" sign at one angle, and floating hit counts can overlap on a Geode.
- **One unit test may be flaky:** `play/Server > the pickaxe > can't hit what it can't reach` failed once and passed on the next run.
- **Rare gem chances are rounded:** a gem's page says its chance from a Geode to the nearest 0.1%, at least 0.1%, so Ruby (0.09%) and Opal (0.01%) both read 0.1%.
- **Three icons are drawn in code:** the star, meteor and sparkle icons are not in the icon atlas yet.

- **Returning players land on their deepest layer:** the floor a player was last on isn't saved, so the arrival after the title takes a returning player to their deepest layer instead.

## Planned, not built

- Server leaderboards.

## Not tested

- **Sound by ear:** levels were set from measurements. Nobody has listened to the game.
- **Gamepad and touch input,** including Play on the title with gamepad A and a tap.
- **Real multiplayer play:** only scripted two-player event tests have run.
- **Saving between sessions:** real saving is off until the place is published privately, which needs the owner's approval. The steps are in [pull request 20](https://github.com/zmm2025/roblox-automation-game/pull/20).
- **The last round of fixes in play:** each fix in [pull request 34](https://github.com/zmm2025/roblox-automation-game/pull/34) was checked in Studio by its author, but no separate playtest has confirmed them.
