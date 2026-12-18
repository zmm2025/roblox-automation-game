# Deepbelt UX spec

This document specifies controls, build interactions, HUD layout, onboarding, feedback effects, visual standards, and audio for Deepbelt v1. Read it when building client UI, input handling, VFX, lighting, or sound.

Related docs: [Vision](../vision.md), [Game design](game-design.md), [Simulation spec](sim-spec.md), [Content v1](content-v1.md), [Runtime architecture](runtime-architecture.md).

Design mobile-first: every action must work with one thumb. Use Roblox's Input Action System (`InputContext` and `InputAction`) for all input and `UserInputService.PreferredInput` to choose layouts and prompts.

## 1. Controls

| Action | Keyboard and mouse | Touch | Gamepad |
| --- | --- | --- | --- |
| Move, jump, camera | Roblox defaults | Defaults | Defaults |
| Swing pickaxe / interact | Left click on target, or **E** | Tap target | X |
| Toggle build mode | **B** | Build (hammer) button beside jump | D-pad Up |
| Menus | Left rail buttons (**Shop**, **Collection**, **Recore**); **M** opens the last menu used, the Shop at first (**Q** or **Esc** closes) | Left rail | Select (**B** closes) |
| Collection | **C** opens and closes it (**Q** or **Esc** also closes; in build mode **C** copies instead), or click the Core Quest or Rush Quest card to open it at how to make what the quest asks for | Collection button on the rail, or tap a quest card | Y opens and closes it (**B** also closes; in build mode **Y** upgrades instead) |
| Settings | **P** opens and closes it (**Q** or **Esc** also closes), or the gear button | Gear button | D-pad Down opens it (**B** closes) |
| **In build mode** | | | |
| Choose part | **1-7** (pinned slots), click hotbar | Tap hotbar | L1 / R1 |
| Open build menu | **8** or click slot 8 (**More**) | Tap **More** (slot 8) | Select slot 8 (**More**) |
| Place | Left click | Tap moves the ghost, **tick** places | R2 |
| Draw belts | Hold and drag | Drag from the ghost | Hold R2 and move |
| Rotate | **R** | Rotate button | X |
| Cancel / deselect | **Q** or right-click tap | Cross button | B |
| Remove | **X** toggles Remove Mode; click a building, or drag a box | Bin button, then tap or drag | Hold L2 + R2 |
| Upgrade | **F** on hovered building shows the price and what changes; **F** again buys it (then hold to sweep) | Tap building, then Upgrade | Y, then Y again |
| Move building | **G** on hovered building | Tap building, then Move | D-pad Right |
| Copy building type | **C** or middle click | Tap building, then Copy | D-pad Down |
| Undo | **Ctrl+Z** | Undo button | D-pad Left |

Input rules:

- The character walks freely in build mode. Never lock movement or the camera.
- One-finger drag on empty space is always the camera. Touches on UI never reach the world.
- After placing, keep the same part and rotation selected.
- Disable the default Backpack so number keys are free. Set `DevEnableMouseLock = false`. Base WalkSpeed is ~22, with no sprint.
- Reserved keys never used: `Esc`, `F9`, `F11`, `F12`, `/`, `I`, `O`, arrow keys.
- `ProximityPrompt`s are hidden while in build mode.

## 2. Build flow

- **Ghost:** snapped to the grid, green when valid, red with a short reason when not (occupied: "Spot is taken"; not on a node: "Needs an ore node"; locked: "Unlock this first"; cannot afford: "Not enough cash"). Shows flow arrows for inputs and outputs before paying.
- **Belt drag:** press on a cell and drag. The path follows the cursor with automatic corners (shortest L-shaped path, re-planned as the cursor moves) and places a **Bridge** (`bridge`) automatically where it crosses an existing straight belt once Bridge is unlocked. Before Bridge is unlocked, a belt drag cannot cross an existing belt; the ghost turns red at the crossing cell with the normal blocked feedback ("Unlock Bridge to cross belts"). Release to place the whole run. Ending a drag on a machine, the Core Drill (`core`, also called the Core), or another belt connects to it.
- **Auto-orient:** a machine placed next to a belt end turns its output away from that belt. A Drill (`drill`) placed on a node faces the nearest belt or the Core Drill. Stops once the player rotates the part, until they choose another.
- **Placing over belts:** a machine or other part placed on top of belts replaces them, in one step. Drills and belts don't.
- **Remove Mode:** hovered building gets a red outline; drag a box to remove everything in it. A popup shows the refund.
- **Move:** pick a building up with its tier and settings (items inside are lost) and place it like a new one.
- **Upgrade in place:** upgrade directly on the placed building, including dragging a box over buildings to upgrade several at once. Upgrades what there is cash for. The upgrade tip says what changes when the buildings picked are all the same kind and Level ("30 to 60 a minute", or a Power Generator's boost). An upgraded building shows its Level: a glowing band round its base and one gem over its top per Level, in that Level's colour. Belts and other logistics are upgraded together through Belt Speed in the Shop, never one by one.
- **Status icons:** float over machines only when something is wrong: **Needs input** or **Output jammed**. As a gentle, non-error hint, when a machine has passed items through in the last few seconds, a small "passing through" marker shows on its tray so players can see that adding another machine down the line would process more. Belts tint slightly by fullness.
- **Selection panel (tap a building):** shows building name, what it is doing, rate in items/min, recipe pictures, and buttons for Upgrade, Move, Copy, and Remove.
- **Sorter filter picker:** tapping a placed **Sorter** (`sorter`) opens a filter picker of item icons (plus "Any Rare" and "Clear") so one thumb chooses which item goes straight ahead.
- **Cargo Tube channel picker:** tapping a placed **Tube Launcher** (`tube_in`) or **Tube Catcher** (`tube_out`) opens a picker with eight colour channels (**Red**, **Orange**, **Yellow**, **Green**, **Cyan**, **Blue**, **Purple**, **Pink**). Each channel also has a number from `1` to `8`, so colour-blind players can match ends: the number is on every swatch, and in build mode it floats over every Tube Launcher and Tube Catcher. The ring on the tube model takes the chosen channel colour so matching ends read across floors at a glance. While a tube is picked, the numbers of its channel grow and the others fade. Cargo Tubes look like launch and catch with no pipe drawn between them: the Tube Launcher sucks an item up its glass tube with a whoosh, and it drops out of a matching Tube Catcher's tube `1 s` later.
- **Recipes live in the Collection:** there is no separate Recipes screen. Each item's page in the Collection starts with how to get it, as big picture tiles read left to right: what goes in (with how many, and a **Layer N** tag on anything from another layer), the machine, then what comes out, over a line that says it in words ("Make it in a Crafter", "Mine or Drill it on Layer 1", "Crack Geodes: 6% chance"). Under that are what it goes into, then its variants. Tapping an ingredient or a use opens that item's page, and **Back** returns. Tapping the Core Quest or Rush Quest card opens the Collection on what the quest asks for (the first gem for "any Gem"). It fits one thumb on a phone (843 by 428).
- **Recipes are never a secret:** an item shows its recipe, with the real pictures and names of what goes in, once it has been found, when its layer has been reached, or when the Core Quest or a Rush Quest asks for it, on any layer (`RecipeBook.seen`). Until it is found it stays a dark shape, so finding one is still a moment, but it is named. Only a gem keeps its name a secret until it is found; how to get gems (crack Geodes) always shows. An item on a layer not reached yet says which layer to reach.
- **Undo:** reverts the last placement, removal, move, or upgrade batch (at least 20 steps).

## 3. HUD

```
[Roblox] [ event | Hyper Vein | overcharge | power | fuel ]  [Core Quest ] (gear)
 $ 12.3M                                                     [next step  ]   |
 +4.5K/s                                                     [Rush Quest ] layer
 [bag ###..]                                                 [ notices   ] buttons
 [Shop]                                                      [ one at a  ]   |
 [Collection]            (clear centre)                      [ time      ]   |
 [Recore]                                                               [charge]
                                                                        [Build]
 (thumbstick)        [ tools | build hotbar 1-8 ]                        (JUMP)
```

- **Layout rule:** the middle of the screen is for short-lived things only, one at a time. Everything that stays up keeps to the edges and to the free part of Roblox's top bar. Nothing that stays up at the top centre ends lower than `12%` of the screen's height (`18%` on a phone), and nothing that stays up overlaps anything else that does, at any screen size (`ui/HudLayout`, checked by its tests at 1528 by 546, 1920 by 1080, 1366 by 768, 1280 by 720, 844 by 390 and 667 by 375).
- **Regular and compact:** the layout is picked by input and width, never by height alone. The compact (phone) layout is for screens under `768 px` wide, and for touch screens under `600 px` tall. A mouse or gamepad gets the regular layout at any window height, scaled down to fit (`ui/Scaling`).
- **Cash:** the largest text on screen; income per second sits directly under it.
- **Depth gauge (right edge):** the signature HUD element, drawn as a glowing vertical shaft with a marker per layer, your current position, and the layer's Core Quests toward the next breakthrough ("Quest 3/7", with a thin bar; "Ready!" once the next layer can be opened). Tapping that count says "Finish all 7 Core Quests to break through to the next layer", the same words as its tooltip. Each open layer's button rides there; when the next layer is ready, its button pulses and pressing it breaks through.
- **Core Quest card:** shows the current Core Quest with item picture, progress bar, and reward. While the quest is on, tapping it opens the Collection at how to make what it asks for (its tooltip says "Tap: how to make it"); the Rush Quest card does the same for its item. When the target is met the card turns gold and breathes, says "Quest done!", and shows a green **Claim!** button with what it pays; tapping anywhere on the card claims it. The guide points at the first two claims and no others. Once a layer's last quest is claimed the card says "Layer done!", "Down to" the next layer, with a pink **Break through!** button; pressing it closes any open screen and build mode, then plays the breakthrough. While building, the card is in its slim form, which turns gold and shows **Claim!** or **Break through!** in place of its bar and does the same when tapped; a notice says the quest is ready to claim too.
- **Home button:** away from your own mine (the Top Rim, a public ledge, a neighbour's plot), the event chip's button becomes a blue Home button that takes you back to the floor you were last on. During an event it stays Go until you are there.
- **Lift pad signs:** over each floor's lift pad hang real buttons, one per floor next to it ("Up to Layer 1", "Down to Layer 3"). Standing on the pad does nothing by itself. Item Lift signs are plain coloured words, not buttons. The yellow pad on the Top Rim is a teleporter home, with a "To my mine" button over it, and standing on it for a moment takes you home too.
- **Power meter:** once the player has built a Generator (`generator`), shows the current plot power boost against the cap (e.g. `+0%` to `+100%`), with a hint when no Generator has fuel. Building more of the factory never lowers it.
- **Bag:** a readout under the cash, always visible: a bag icon, how much ore is carried out of how much fits, and a fill bar. Mined ore flies into it. When full it turns red, pulses and says so, with no pop-up.
- **Top strip:** the event chip (the event running, or how long until the next), the Hyper Vein and overcharge chips, the power meter and the fuel hint sit side by side in the free part of Roblox's top bar, between Roblox's buttons and the Core Quest card. They never stack down the middle of the screen. Where there isn't room a chip shrinks, last chip first, to a shorter form and then to its icon and number, and its full words move to a tooltip. Only on a phone, when even the smallest forms don't fit one row, a second row starts from the very top edge (`ui/TopRow`). Countdowns use fixed-width digit cells so a chip never changes width as its time ticks.
- **Guide line:** the guide's one-line prompt hangs from the bottom of the Core Quest card as a slim tab, never across the middle of the screen. Long prompts shrink to fit and then cut off. While the Shop is open the line moves to the top centre, above the Shop's window, so the row the guide's hand is on is named; a toast takes that place while it shows.
- **Notices lane:** toasts, the reward summary, the "Look" chip and the "A line is stuck" chip share one lane on the right, under the Core Quest and Rush cards and beside the depth gauge, never over it. The lane shows one toast at a time, with `0.25 s` between them. A repeat of the toast showing or waiting merges into it with a count ("x3"). At most `3` wait; past that the least important is dropped, and a busy queue shows each for `1.7 s` instead of `2.8 s`. With a screen open, or where the lane has no room, the toast shows at the top centre under the top bar instead.
- **Reward summary:** a prize from an event, a Giant Geode or a Rush Quest shows as one card in the notices lane that says exactly what was earned (cash, gems, Sparks). It stays `7 s` or until tapped.
- **Banners and cards:** an event's start shows a slim banner under the top bar for `2.6 s` (never more than `3.5 s`). Banners, unlock cards and rare-find cards wait their turn, so two never show together. The lowest rare variant (Sparkling) never gets a centre card or banner: a toast in the lane at most. Coins and Sparks flying to the HUD draw under an open screen's panel.
- **World cues:** a stopped line shows its cause once: a loud red marker with a label sits on the broken cell, drawn over everything (through buildings and the Core) and never smaller than `34 px` on screen, while the machines that only stop because of it show a small icon with no words. When the break is off screen an arrow at the edge of the screen points to it. Labels in the world (status words, break labels, lift and pad signs) are never smaller than `26 px` on screen and never larger than a cap, in design pixels times the UI scale: `36` for the break label, `28` for signs and status badges, `30` for icons. Only the `3` status badges and break labels nearest the camera, and the one under the pointer, show their words; the rest show their icon or their ring alone. The buttons over a lift pad are each at least `26 px` and at most `40` design pixels high. A label that would cover the top strip, the cash or the bag hides until it is clear of them. Labels stack instead of overlapping. In build mode, every building of Level 2 or above has a small Level badge over it; a Generator with nothing to burn has a pulsing fuel icon over it, on the same floor and within the same reach; a Sorter shows the item it's set to over it, for every Sorter on the floor in build mode and for those within 20 studs otherwise.
- **Stuck chip:** when a line on the current floor has been stuck for `4 s`, a chip in the notices lane says "A line is stuck: tap to see"; pressing it points the guide's arrow at the break and puts the chip away while it does, so it never covers the break. It stays away for `10 s` after the player builds within `6` cells of the break, so it doesn't nag mid-build.
- **Upgrade with F:** the first press on a building shows its upgrade price and what changes, and spends nothing; a second press on the same building buys it. Each press shows exactly one message, and placement messages never show while upgrading.
- **Build hotbar and menu:** slots 1 to 7 hold pinned buildings; slot 8 is always **More**, which opens the full build menu (a grid grouped as **Logistics**, **Production**, and **Special**). Default pins fill in unlock order; once more than seven buildings are unlocked, Bridge leaves the default pins first (belt drags place bridges automatically), then Cash Portal. Pins can be rearranged by dragging in the build menu.
- **Build bar:** one row at the bottom edge: the tools (Rotate, Move, Upgrade, Remove, Undo and Done), then the hotbar. A status pill over it names the mode and how to leave it for the input in use ("Remove mode: right-click to leave"). A tool looks plain until it is on. Remove turns its button, the pill and a tag at the cursor red; Upgrade and Move do the same in their own colours. On a phone the tools take the menu's place on the left edge.
- **Build mode transition:** the hotbar and build tools appear only in build mode; the left rail slides away, and the Core Quest card shrinks to a slim form (icon, progress bar and count) that stays in the top right.
- **Depth gauge:** each layer is a button that looks pressable. The current layer has a bright highlight and an arrow beside it. A layer not reached yet shows a padlock and "Locked", never its name.
- **Count badges:** a red count badge is a circle for one digit and a pill for more, on the rail and on Claim All.
- **Screen panels:** a screen's panel is centred in the room under Roblox's top bar and scaled down to fit it, so no panel is cut off by a short window.
- **Screen-size limits:** the rail has three buttons, in one row on phones so the thumbstick has the room under it. The gear that opens Settings is in the top right corner in both layouts.
- **Safe layout:** every ScreenGui uses `DeviceSafeInsets`, and the HUD reads the free part of Roblox's top bar from `GuiService.TopbarInset` so the cash sits under Roblox's buttons and the chips beside them. Design at phone size first, using `Scale` with constraints.
- **Roblox CoreGui:** hide the default Roblox player list. Chat stays in the bottom left, closed at the start, at `0.7` of its default width and `0.6` of its height, so it never covers the cash or the menu.
- **Number format:** full digits below 1,000; then three significant figures with `K`, `M`, `B`, `T`, `Qa`, `Qi`; always round down.
- **Visual style:** dark 3-4 px outlines, two-stop vertical gradients, rounded corners, a darker bottom lip on buttons, oversized icons, white numerals with a dark stroke. Use one chunky display font for numbers and titles, and Builder Sans for body text. Buttons the player can afford gently breathe.
- **Rarity ladder (colour plus symbol, always both):**
  - Common: grey circle
  - Uncommon: green triangle
  - Rare: blue diamond
  - Epic: purple hexagon
  - Legendary: gold star
  - Mythic: red burst
  - Secret: white with rainbow edge and a crown
- **Screens:** the left rail opens **Shop**, **Collection**, and **Recore**; only the gear (or **P**) opens **Settings**, slot 8 opens the **Build Menu**, and returning with stored earnings opens the **Offline Vault**.
- **Collection:** every item, a row for each layer, ordered as families (an ore, then what it is made into, then the Geode and its gems). Each card shows the variants found as small symbols in their colours (a sparkle, a star, a burst, a heart), faint and dark until found. Locked layers show only how many things there are to find. Claiming what has been found pays Sparks, and from layer 2 Core Quest 5 ("Luck from your Collection") every 10 claims also raise luck for rare finds.
- **Settings:** Music, Sound FX, and Machines volume in steps of `0` to `10`, Mute All, **Visual FX** (Full, Reduced, Minimal), and **Hide other players' items** (draws only the player's own plot's items), all saved with the player's data.
- **Shop:** rows keep a fixed order, so a row never jumps when something is bought. The Max button says what it will do ("Max +12" over "$34K"), buying at most 500 levels at once.

## 4. Onboarding

- **Title on joining:** the game opens on a title, not on a floor with a prompt already up. The name, big and gold (one chunky letter at a time, bobbing in a slow wave) over a slow drift high in the shaft looking down past the glowing layers and the six plots, a belt of finds rolling under it, one line that says what you do ("Dig. Build. Sell. Break through."), and one big **Play** (click, tap, Enter, Space or gamepad A). It shows as soon as the client can draw; Play says "Loading..." until the player's save and plot are ready. The HUD, the guide, cards, notices and the Offline Vault all wait for it, and the player's controls are off.
- **Arrival:** Play sweeps the camera down the shaft to the player's plot and round beside them to settle behind their character (`2.6 s`), with the title fading and a gold "Your mine!" marker popping up over them as it lands (it goes `0.8 s` after control, before the guide's first prompt takes that part of the screen). Then the HUD and the guide's first prompt appear. A second press skips the rest. A returning player (anything earned, a quest done, a deeper layer or a Recore) gets a `1.4 s` arrival onto their deepest layer, in front of its Core. With reduced motion the screen fades to dark and back instead (`0.5 s`). The first-minute targets count from control, so the title adds nothing to them.
- **Never stuck:** if the save hasn't arrived after `25 s`, or an arrival runs `3 s` over, or anything in it fails, the game goes straight to play. The title shows once per join, not on respawn or after travelling between floors. A breakthrough ride or finale that comes due during it waits for it to finish. Tooling skips it (see [the Studio CLI](../../tools/studio/README.md#testing-shortcuts)).

The guide suggests the next useful thing, says why, shows where, and gets out of the way. It never orders the player to spend money on something the goal doesn't need.

- No text walls. A world arrow and a pulsing highlight point at one thing at a time; a one-line prompt names the action using the player's current input device, and says in a few words what it is for ("Put a Forge here: Sun Bars sell for 4x", "Sell 8 Gems: put a Drill on a Geode", "Press 2 to pick a Belt").
- Teach each feature the first time it is needed. There are two kinds of prompt:
  - **Lessons** show at once: the first sale, the first Drill, Belt and Forge on layer 1, an upgrade worth buying, and the Geode line for gem quests.
  - **Suggestions** show only once the player has stalled for about 8 s, and go away as soon as they do anything. "Belt this Drill to the Core" comes before anything new. Another Drill is suggested only when the current Core Quest will take over a minute at the rate it is going, everything built is joined up, and the player has three times its price; another Forge only where it would turn ore that sells raw into Sun Bars. Each of those two is made at most once a Core Quest.
- **One step at a time.** While the player has in hand the part the guide asked for, or is dragging a belt, the prompt doesn't change to something else. After they build something, the next prompt waits a beat (`1 s`). Asking them to close Build (to mine, or for the Shop) is only a suggestion, so building is never interrupted.
- **"Not now."** A prompt left on screen for `20 s` while the player gets on with other things goes quiet, and comes back only once they stall for about 8 s. A press on the Core Quest card brings back whatever there is to say at once.
- **Always show where.** A prompt to place something comes with its spot marked in the world, from the moment it asks for the part: the nearest free ore node for the first Drill, the best spot for a Forge or Geode Cracker (on a belt carrying what it works on, so its output goes on to the Core), or the cells a belt should go along. If it can't work out a spot, it doesn't ask.
- **Follow through.** A prompt that points at the Shop names what to buy ("Open the Shop for Pickaxe Power"); with the Shop open it rings that row and says what it does ("Pickaxe Power: more ore every hit"). An upgrade a Core Quest puts on sale is pointed out like this only if the player can buy a level of it; otherwise the Shop just gets its dot. A new building isn't pointed at in the hotbar: an unlock isn't an order.
- **Drills.** With a Drill in hand on a floor with no Drill yet, the guide points at the nearest free ore node, with the edge arrow when it is off screen. After the first, where Drills go is up to the player: it doesn't lead them from rock to rock. A Drill with nothing to send its ore to says so on its own label ("Needs a belt"), which is a status, not a prompt.
- **Gem quests.** Once the Geode Cracker is unlocked, the guide teaches the line: a Drill on a Geode rock, a Geode Cracker on its belt (spot marked), and a belt on to the Core. It never sends the player to hit Geodes by hand for the quest. The first time a Drill on a Geode sends whole Geodes nowhere useful, a notice says once that a Geode Cracker, or six hits, is what turns a Geode into a gem. Before the Cracker is unlocked, the prompt says what hitting a Geode is for and how far along the quest is ("Gems 2/8: hit a Geode 6 times to crack one"), and stops once the player has cracked one.
- **First times**, one line each in the notices, said once a session: the first Sparkling item (with the guide's arrow following the item itself for a few seconds), the first Hyper Vein (what five hits do), a Rush Quest cleared (what it asked for and what it paid), and, the first time the guide has nothing to say once a second layer is open, an arrow at the layer numbers on the right: "Tap a layer number to travel there".
- Starting Cash (`0`) and early prices are arranged so the only affordable purchase is the right one.
- The tutorial covers all seven layer-1 Core Quests through the breakthrough and the 5:00 personal mini-meteor, not a separate mode. It can never soft-lock: every step is completable from any state, and a rejoin resumes at the right step.
- The guide keeps no record of steps. It works out the next one from how things stand: the quest and how fast it is going, the cash, what is built, and whether the belts reach the Core. So doing things out of order skips ahead. Only its pacing (patience, quiet, once a quest, once a session) remembers anything, and only for the session.
- It points in four ways: an arrow and glow on a thing, chevrons along the way to it, a bouncing arrow at a button, and an arrow at the edge of the screen for anything out of view. None of them take input.
- A finished Core Quest shows one card with everything it unlocked. The card goes after `2.6 s` or with a tap, cards queue so there is only ever one, and the guide waits for it. Unlock cards still waiting fold into one ("3 new unlocks").
- Screens that need an answer (the Offline Vault's claim, the Recore confirm) always sit above every notice and card, and cards wait while the Vault is open.
- The guide's bouncing hand only points at a button that is on screen and can be pressed: not clipped away, not under an open screen, and not while the Vault waits for an answer.
- Anything that comes between the camera and the player fades out: buildings and cave decorations. In a camera shot (the breakthrough ride, a rare find's push-in) it is whatever comes between the camera and what the shot looks at; the shots also pick, from a few angles, the one with the least in the way.

## 5. Feedback ("juice") in build order

Effect size is inverse to frequency: tiny effects for things that happen constantly, spectacle for rare moments. Everything below is client-side.

1. **Place a building:** scale `0.6` to `1.08` to `1` in `0.22 s`, dust puff, expanding base ring, thunk plus chime, light haptic; neighbours bounce 3%.
2. **Cash tick:** aggregate sales every `0.5 s`; the counter rolls for `0.4 s` and pops `1.06x` with a small sparkle.
3. **Sale at a seller:** at most one popup per seller per second (`+$1.2K`, rises and fades), item squashes into the intake, a few sparks, and a pitch-ladder tick that climbs with consecutive sales and resets after `1.2 s`.
4. **Upgrade:** `60 ms` local freeze, white-hot flash, 360-degree spin, `"Level 2!"` slam, rising note.
5. **Buttons and panels:** button press `0.08 s` to `0.92` scale, release `0.25 s` with overshoot; panels animate in `0.28 s` with overshoot and out in `0.15 s`.
6. **Living factory:** belts scroll, machines pulse on their work beat, each machine has one glowing "face" that blinks, and drills spin and spit chips.
7. **Variant item:** Sparkling plays a rarity-coloured beam and aura travelling with the item plus a sting, and a small banner for the owner. Each rarer variant's banner is bigger and in its own colour (Sparkling cyan, Golden gold, Prismatic pink, Cosmic purple). Golden adds a brief soft flash and a short skippable camera push-in for the owner, plus one line in a small server ticker for everyone else (no banner). Prismatic and Cosmic trigger a full server banner.
8. **Layer breakthrough:** the full sequence described in [Game design](game-design.md#7-progression-inside-a-layer), about `9 s` long. This is each layer's headline spectacle. It plays only when the player presses Break through, and the server opens the layer at that press, so the ride is only for show, and it ends with the player standing in front of the new floor's Core. Popups wait until it is over, then a notice says the floor above is still theirs and still earning, and to tap its number on the right to go back. With reduced motion the screen fades to dark and back instead.
9. **Core Quest met, then claimed:** when the target is met, a chime and the card turning to Claim. On the claim, a dozen coin icons arc to the counter, the quest count steps up, and the unlock card flips in.
10. **Geode crack:** shake, crack lines, burst, rarity beam, and the gem pops up and rotates.
11. **Remove:** quick shrink, and a refund popup flies to the counter.
12. **Offline earnings:** the Offline Vault door opens, the number counts up with acceleration, and tapping Claim explodes into coins.
13. **Collection discovery:** silhouette fills with colour, card flips, and a stamp sound plays.
14. **Recore:** machines lift off in a spiral into the Core Drill, followed by an implosion, a beat of silence, a white fade, and the bigger Core Drill rising.
15. **Power surge (capped boost):** Generators visibly rev up (flywheel spin speed and glow follow how close the plot boost is to the cap). When the power meter first hits the cap (`+100%`) in a session, a one-off surge effect sweeps the floor and every Drill and machine's glow steps up.
16. **Cargo Tubes:** a Tube Launcher sucks an item up its glass tube with a whoosh; `1 s` later it drops out of a matching Tube Catcher's tube with a soft pop. Nothing is drawn between them.
17. **Finale (Star Beacon):** completing layer 6's last quest lights the player's personal **Star Beacon** monument on the Top Rim (visible to everyone in the server), plays the biggest effect in the game, awards a large Sparks sum, and offers Recore 2. Each Recore after the finale raises the Star Beacon a tier (taller, brighter, new colour) for the whole server to see, alongside the bigger Core Drill.

**Comfort rules:** never show more than one full-screen flash per second, never flash red, and never strobe. Honour Roblox's reduced-motion setting. The `Reduced` Visual FX level removes screen shake, flashes, and freezes, and halves particles and confetti. `Minimal` also cuts particles to a fifth, drops confetti, and is motion-safe: everything that would move the camera or slide on screen happens at once, as with Roblox's reduced-motion setting.

## 6. Look

- Caves are never black: shadows use saturated indigo or teal. Glow comes from Neon materials so it survives low graphics settings; bloom is a bonus.
- Use three value bands: walls dark-mid, floor mid and flat so the grid reads clearly, machines and ore bright.
- Machines are chunky, bevelled, toy-proportioned, two or three colours each, with one trim colour per machine family and constant idle motion. Items are bright, simple shapes that change visibly at each machine.
- Lighting: `LightingStyle` Soft; ambient around `RGB(120, 100, 165)`; Atmosphere density `~0.28` tinted per layer; bloom `~0.5`; ColorCorrection saturation `+0.2`. Layer palettes cross-fade over `1.5 s` as the player changes floor.
- **Acceptance check:** at the lowest graphics level, a greyscale screenshot still shows the grid, machines, and ore clearly.

## 7. Audio

Use Roblox's licensed audio library only (no uploads). Group audio into three `SoundGroup`s: `Music`, `Effects`, and `Machines`. Layer short sounds (click, tone, sparkle tail) with `+/-6%` pitch variation and cap identical sounds at four voices. Give each layer its own music bed, and scale the factory hum with how much is running.

- **Where sounds come from:** only Roblox's own audio (creator `Roblox`) and its licensed partners' accounts (`ProSoundEffects` for effects, `APMOfficial` for music and stings). Other creators' audio can be private to them or taken down, and fails silently. Every sound is listed with its id, name, creator, and length in `src/shared/content/SoundAssets.luau`; `tests/studio/sounds.luau` checks in a playtest that each still loads and still belongs to that creator.
- **Cues** (`content/Sounds.luau`) are quietest for the money ticks (`Coin`, `Sale`, which climb a note per repeat), louder for mining and building, then the fanfares in rising size (`Bought`, `QuestComplete`, `Unlock`), with `Breakthrough` the loudest until the `Finale`. Build fanfares from chimes, sparkles, and coins, never brass music stings. A sting is a full mix and plays far louder than a sound effect at the same volume, and players hear a fanfare every minute. Keep gentler music-library stings (harp, chimes) at or under `0.3`, and keep every layer of `Breakthrough` at or under `0.7`.
- **Machines:** a quiet loop at each of the nearest running machines, at most `8` at once, plus one belt bed that grows with the belts in view and a soft tick when a heard machine finishes something. Stalled machines go quiet.
- **Ambience:** a looping cave bed for each layer that crossfades over `2.5 s` as the camera moves between layers. It plays in `Effects`, so turning music off keeps the cave.
- **Music:** a few partner tracks shuffled, quiet, with `45` to `110 s` of silence between them. Music and ambience duck under `Rumble`, `Breakthrough`, `Recore`, and `Finale`.
- **Settings:** Music, Sound FX, and Machines in steps of `0` to `10`, plus Mute All, saved with the player's data. The gear on the HUD, `P` on a keyboard, and d-pad down on a gamepad open it.
