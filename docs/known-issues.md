# Known issues

What is still open in v1, as of December 2026. Remove an entry when it is fixed or tested.

## Open

- **Server falls behind now and then:** the server logs a few "fell behind" warnings in a session, each skipping 1 to 13 simulation ticks. They were seen at startup and around a Recore and a Shop click. The cause is not known.
- **Layer 5 can run out of things to buy:** once machines stopped passing items on, the pacing check's active player earned more on layer 5 and bought every Core Boost level before its last goal, then had nothing to buy for up to 98 s (the limit is 20 s). Layer 5's third quest now puts ten more levels on sale (up to 121), and the check passes. With quests claimed 2 s after they're met rather than 3 s, it once had nothing to buy for 89 s; that case hasn't been run again.
- **One shared belt can stop a two-input machine:** a Crafter fed both its inputs on one belt stops if the belt brings more of one than the recipe uses, or more than the Crafter can keep up with. The extra fills its room, waits at the head of the belt, and keeps out the other input. The Crafter says what it needs, and the guide suggests bringing each input in from a side of its own. This is the rule working as designed: see [sim-spec](design/sim-spec.md#3-machines-and-recipes).
- **Factories built before machines backed up can stop:** saves load without changes. A line that relied on a machine passing on what it couldn't use now stops at that machine, which says what it can't use.
- **Casual layer 3 has a slow goal:** the casual simulated player's third quest on layer 3 takes up to 261 s, so the pacing check allows 270 s deeper than layer 1, up from 240 s. Taking a few seconds to claim each quest changes the order it builds in, and it builds the Assemblers before enough Forges.
- **Faint lines in a belt drag's preview:** each green belt ghost still shows the dark roller bar at one end of the belt model, so a dragged run has a faint line between cells. The plate under it is one piece. A lighter roller in the belt model, or a ghost-only belt look, would remove it.
- **The part card can cover the edge of a ghost on a phone:** in build mode on the phone layout, the card sits between the tools and the middle of the screen, so a ghost right in the middle can sit partly behind its right edge. It never covers the HUD.
- **Small label overlaps:** the quest panel can clip the Item Lift's "Exit blocked" sign at one angle.
- **Three unit tests may be flaky:** `play/Server > the pickaxe > can't hit what it can't reach`, `play/Server > a factory > earns by itself and counts towards quests` and `play/Server > the Codex > can be given a variant to find, for testing` have each failed once in CI and passed on the next run. The last expected `Ok` and got `NotUnlocked`: it places a Drill 0.3 seconds after completing a quest, so the unlock may not have landed yet.
- **The guide's first-time notes come back each session:** what the guide has explained once (the first Sparkling item, Hyper Vein, layer travel) and its once-a-quest suggestions are only remembered for the session, so a returning player sees the layer-travel note again.
- **Rare gem chances are rounded:** a gem's page says its chance from a Geode to the nearest 0.1%, at least 0.1%, so Ruby (0.09%) and Opal (0.01%) both read 0.1%.
- **Ore nodes sit in the same pattern on each layer:** each layer now dresses, turns and sizes its nodes its own way, but the nodes stand where they always did, in a mirrored pattern around the middle that is much the same from layer to layer. Moving them means re-laying that layer's factory in `tools/balance/plans.luau` and passing the balance check again. The pacing rework of December 2026 left them where they are, so that its numbers could be measured on the factories the check already builds; a layout for each layer is its own follow-up.
- **Rebuilding after a Recore follows the old build order:** "rebuild as it was" places every Level 1 building in the order it was first built, then the Level 2s. A Crafter built late on a layer comes back late too, so a goal that needs it, such as the second visit's Solar Crown goal, waits on every Drill and Forge placed before it. The pacing check's player builds the crown Crafter early on layer 3 for this reason.
- **Pacing is measured by simulated players only:** the slower climb of December 2026 (about $10K at 6 minutes, $100K at 27 and $1M at 57, against 5, 16 and 32 before) comes from the pacing check. No person has played it through yet.
- **Some icons are still drawn in code:** the meteor, crown, coin, Collection, backpack, clock and the build tools are drawn from rounded shapes rather than art. They are flat and outlined like the art, but have no highlight or shade.

- **Build closing by itself (unconfirmed cause):** in the 18 December playtest Build backed out two steps in half a second while the camera was being turned. Quick right-drags of the camera are no longer taken for right-click taps (the mouse's own movement is measured, since Roblox holds the pointer still while the right button is down), but this is the likely cause, not a confirmed one: scripted input in Studio can't make a real right-drag.
- **Only some event cash is told apart:** the Giant Geode's prize and meteor ore sold count as the event's, on its chip and in what it paid. What Gold Rush (more rare finds) and Overdrive (a faster factory) add comes through the factory's sales and is not split out, and meteor ore still in the bag when its event ends pops as the event's when sold but isn't in the total already said.
- **"Away" is a guess:** rewards in the notices wait while the game's window is in the background or nothing has been pressed, moved or touched for 15 s. A player who watches without touching anything for longer sees them wait until they do, and a scripted Studio playtest with no input holds them for good unless the `presence` test command says the player is there.
- **Returning players land on their deepest layer:** the floor a player was last on isn't saved, so the arrival after the title takes a returning player to their deepest layer instead.

## Planned, not built

- Server leaderboards.

## Not tested

- **Sound by ear:** levels were set from measurements. Nobody has listened to the game.
- **The card's Upgrade button by touch and gamepad:** it was pressed by mouse and by F in Studio, and laid out in the phone layout with `pretend`, but no real tap or D-pad Right press has been tried.
- **Gamepad and touch input,** including Play on the title with gamepad A and a tap.
- **Real multiplayer play:** only scripted two-player event tests have run. The title on joining has only been seen with one player in the server. The Giant Geode's crew line, and the pink glow and "+1" over others hitting it, have only been seen with stand-ins made by the `crew` test command, not with real players.
- **Saving between sessions:** real saving is off until the place is published privately, which needs the owner's approval. The steps are in [pull request 20](https://github.com/zmm2025/roblox-automation-game/pull/20).
- **The last round of fixes in play:** each fix in [pull request 34](https://github.com/zmm2025/roblox-automation-game/pull/34) was checked in Studio by its author, but no separate playtest has confirmed them.
