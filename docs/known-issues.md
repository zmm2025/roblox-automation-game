# Known issues

What is still open in v1, as of December 2026. Remove an entry when it is fixed or tested.

## Open

- **Pointing past a Drill can pick the Drill:** inspect tells which building is pointed at from each part's box, since building models can't be ray-tested as they look (their collision is a box). A building made of one mesh, such as a Drill, has a box wider than its legs and housing, so a Forge or Geode Cracker that shows round the edge of a Drill in front of it reads as the Drill there. The card and the glow always agree, so the player can see which one is meant; pointing at the part of the Forge clear of the Drill picks the Forge. A fix needs a closer hit shape for each model from the asset pipeline.
- **Hotbar slots are not saved:** a building keeps its slot for the whole session, but after rejoining the row is laid out again in unlock order. That is the same order unless a building was unlocked out of turn.

- **Server falls behind now and then:** the server logs a few "fell behind" warnings in a session, each skipping 1 to 13 simulation ticks. They were seen at startup and around a Recore and a Shop click. The cause is not known.
- **Layer 5 can run out of things to buy:** once machines stopped passing items on, the pacing check's active player earned more on layer 5 and bought every Core Boost level before its last goal, then had nothing to buy for up to 98 s (the limit is 20 s). Layer 5's third quest now puts ten more levels on sale (up to 121), and the check passes. With quests claimed 2 s after they're met rather than 3 s, it once had nothing to buy for 89 s; that case hasn't been run again.
- **One shared belt can stop a two-input machine:** a Crafter fed both its inputs on one belt stops if the belt brings more of one than the recipe uses, or more than the Crafter can keep up with. The extra fills its room, waits at the head of the belt, and keeps out the other input. The Crafter says what it needs, and the guide suggests bringing each input in from a side of its own. This is the rule working as designed: see [sim-spec](design/sim-spec.md#3-machines-and-recipes).
- **Factories built before machines backed up can stop:** saves load without changes. A line that relied on a machine passing on what it couldn't use now stops at that machine, which says what it can't use.
- **The player who only builds is barely slower on layers 1 and 2:** layer 2's build is held back by its unlocks and by how long placing takes, not by cash, so the simulated player who only builds makes the same purchases within a second of the active one and takes 1.02 to 1.06 times as long there. The pacing check asks for 1.2x from layer 3 only; on layer 2 it asks that the active player earns at least 1.3x as much a minute, which holds. Layer 1 asks for its only Level itself, so it has no target.
- **Cash piles up at the start of layer 3:** at most layer 3 and 4 claims the active simulated player holds under 3 times the price of the dearest thing it could buy, but at layer 3's first two claims it can hold up to 5.6 times, carried over from layer 2's end.
- **The part card can cover the edge of a ghost on a phone:** in build mode on the phone layout, the card sits between the tools and the middle of the screen, so a ghost right in the middle can sit partly behind its right edge. It never covers the HUD.
- **A long first trip still shows Needs input:** a new machine shows no Needs badge for its first 10 s, but on a long line its first item can take longer. In a playtest, a Forge six belts from a new Level 1 Drill showed "Needs input" for about 3 s before its first Sunstone arrived.
- **Pink kerb shimmer, not reproduced:** in the 2026-12-20 playtest, at 15:51, the owner saw a pink shimmer along a kerb on Layer 1. It has not been seen again since, and the kerb code has not changed.
- **Small label overlaps:** the quest panel can clip the Item Lift's "Exit blocked" sign at one angle.
- **The guide's first-time notes come back each session:** what the guide has explained once (the first Shiny item, Hyper Vein, layer travel) and the tips that were done or dismissed are only remembered for the session, so a returning player sees the layer-travel tip again.
- **Rebuilding after a Recore follows the old build order:** "rebuild as it was" places every Level 1 building in the order it was first built, then the Level 2s. A Crafter built late on a layer comes back late too, so a goal that needs it, such as the second visit's Solar Crown goal, waits on every Drill and Forge placed before it. The pacing check's player builds the crown Crafter early on layer 3 for this reason.
- **Pacing is measured by simulated players only:** the slower climb of December 2026 (about $10K at 6 minutes, $100K at 27 and $1M at 57, against 5, 16 and 32 before) comes from the pacing check. No person has played it through yet.
- **A rare find's camera push ends on any key:** the push for a Golden or better skips on any key press, movement keys included, so a player walking when it starts cuts it short. Input is never locked, as designed; the find card and the turning copy still show for their full time.
- **A toast and the reward card can show together:** the notices column has a row for each, so a toast pill can sit over a find or reward card. They never overlap, but two things can be up at once.
- **Settings volume rows read small on a phone:** at phone size the Settings panel is scaled down to fit the screen's height, so the volume names, the 6/10 counts and Mute All come out at about 10 pixels. The Visual FX and hide-items rows fit their words to their buttons and read fine.
- **Recipe pages have no picture of the node:** a dug item's source shows the Drill (with the pickaxe when it can be mined by hand) and a layer badge, but no node, since there is no node icon in the atlas.
- **A backed-up line stays backed up after an upgrade:** a line that queued while its machine was too slow keeps its queue once the machine only matches its feed (two Level 2 Drills into a Forge raised to Level 2 take in and sell 120 a minute, so the queue never shrinks). Pausing a Drill from its card, or clearing the belt, drains it. The first time a run into a machine running flat out stays full for 15 s, a tip says how to clear it; like the other tips, it is remembered only for the session.
- **Where a line stops can hide under a machine:** the soft glow on that cell is drawn on the floor, not over what stands in front of it: Studio draws nothing at all for a glow like this set to stay on top. When the cell is under or behind a machine, only the words over it show.
- **A Paused badge can hide behind a machine's own top:** seen once on a Forge, whose violet Paused badge was behind the lamp on its top from a low angle. The card's play button still showed it paused.
- **Clear has no gamepad button:** the Clear tool works by key, click and touch only.
- **Some icons are still drawn in code:** the broom, pause and play icons of the Clear tool and the Pause button, the meteor, crown, coin, Collection, backpack, clock and the build tools are drawn from rounded shapes rather than art. They are flat and outlined like the art, but have no highlight or shade.

- **Build closing by itself (unconfirmed cause):** in the 18 December playtest Build backed out two steps in half a second while the camera was being turned. Quick right-drags of the camera are no longer taken for right-click taps (the mouse's own movement is measured, since Roblox holds the pointer still while the right button is down), but this is the likely cause, not a confirmed one: scripted input in Studio can't make a real right-drag.
- **Only some event cash is told apart:** the Giant Geode's prize and meteor ore sold count as the event's, on its chip and in what it paid. What Gold Rush (more rare finds) and Overdrive (a faster factory) add comes through the factory's sales and is not split out, and meteor ore still in the bag when its event ends pops as the event's when sold but isn't in the total already said.
- **"Away" is a guess:** rewards in the notices wait while the game's window is in the background or nothing has been pressed, moved or touched for 15 s. A player who watches without touching anything for longer sees them wait until they do, and a scripted Studio playtest with no input holds them for good unless the `presence` test command says the player is there.
- **Returning players land on their deepest layer:** the floor a player was last on isn't saved, so the arrival after the title takes a returning player to their deepest layer instead.

- **Other layers' floors are flat from afar:** only the open floors of the layer the player is in are drawn with relief. Floors on other layers, glimpsed across or down the shaft, keep the server's flat floor and pattern.
- **Studio hung once with a playtest idle:** with every layer open, a factory on each and the relief drawn, Studio stopped answering for 20 s while nothing was being run, and the watchdog killed it. It did not happen again in the next playtest. The cause is not known.

## Planned, not built

- Server leaderboards.

## Not tested

- **Sound by ear:** levels were set from measurements. Nobody has listened to the game.
- **The card's Upgrade button by touch and gamepad:** it was pressed by mouse and by F in Studio, and laid out in the phone layout with `pretend`, but no real tap or D-pad Right press has been tried.
- **Clearing one cell by long press:** Shift-click empties one cell in Studio (one cell's 2 items, against 7 for the whole run); the long press goes through the same request but no real touch has tried it.
- **A paused Crafter's line draining in play:** its Pause button was pressed both ways in Studio, and a paused Forge's line drained and came back; that a paused machine finishes its batch and takes nothing more is tested in the simulation with a Forge, and a Crafter runs the same rule.
- **Gamepad and touch input,** including Play on the title with gamepad A and a tap.
- **Real multiplayer play:** only scripted two-player event tests have run. The title on joining has only been seen with one player in the server. The Giant Geode's crew line, and the pink glow and "+1" over others hitting it, have only been seen with stand-ins made by the `crew` test command, not with real players.
- **Saving between sessions:** real saving is off until the place is published privately, which needs the owner's approval. The steps are in [pull request 20](https://github.com/zmm2025/roblox-automation-game/pull/20).
- **The last round of fixes in play:** each fix in [pull request 34](https://github.com/zmm2025/roblox-automation-game/pull/34) was checked in Studio by its author, but no separate playtest has confirmed them.
