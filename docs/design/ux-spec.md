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
| Menus | Left rail buttons; **M** opens the last one (**Q** or **Esc** closes) | Left rail | Select (**B** closes) |
| Codex | **C** opens and closes it (**Q** or **Esc** also closes; in build mode **C** copies instead) | Codex button on the rail | Y opens and closes it (**B** also closes; in build mode **Y** upgrades instead) |
| Settings | **P** opens and closes it (**Q** or **Esc** also closes), or gear button | Gear button (or **More** on phones) | D-pad Down opens it (**B** closes) |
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
- **Upgrade in place:** upgrade directly on the placed building, including dragging a box over buildings to upgrade several at once. Upgrades what there is cash for. The upgrade tip says what changes when the buildings picked are all the same kind and Mk ("30 to 60 a minute", or a Power Generator's boost). An upgraded building shows its Mk: a glowing band round its base and one gem over its top per Mk, in that Mk's colour. Belts and other logistics are upgraded together through Belt Speed in the Shop, never one by one.
- **Status icons:** float over machines only when something is wrong: **Needs input** or **Output jammed**. As a gentle, non-error hint, when a machine has passed items through in the last few seconds, a small "passing through" marker shows on its tray so players can see that adding another machine down the line would process more. Belts tint slightly by fullness.
- **Selection panel (tap a building):** shows building name, what it is doing, rate in items/min, recipe pictures, and buttons for Upgrade, Move, Copy, and Remove.
- **Sorter filter picker:** tapping a placed **Sorter** (`sorter`) opens a filter picker of item icons (plus "Any Rare" and "Clear") so one thumb chooses which item goes straight ahead.
- **Cargo Tube channel picker:** tapping a placed **Tube Launcher** (`tube_in`) or **Tube Catcher** (`tube_out`) opens a picker with eight colour channels (**Red**, **Orange**, **Yellow**, **Green**, **Cyan**, **Blue**, **Purple**, **Pink**). Each channel also has a number from `1` to `8`, so colour-blind players can match ends: the number is on every swatch, and in build mode it floats over every Tube Launcher and Tube Catcher. The ring on the tube model takes the chosen channel colour so matching ends read across floors at a glance. While a tube is picked, the numbers of its channel grow and the others fade. Cargo Tubes look like launch and catch with no pipe drawn between them: the Tube Launcher sucks an item up its glass tube with a whoosh, and it drops out of a matching Tube Catcher's tube `1 s` later.
- **Recipes:** a grid of picture cards, one per item, with unknown ones as dark silhouettes. It opens on the current Core Quest's item. The page for an item shows each way to get it (dug from rocks, cracked from Geodes with its chance, or made: inputs, machine, and how many come out), what it sells for, and what it goes into. Tapping an ingredient or a use opens its page, and Back returns. An unknown item shows only a hint of where to find it. It fits one thumb on a phone (843 by 428).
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
- **Depth gauge (right edge):** the signature HUD element, drawn as a glowing vertical shaft with a marker per layer, your current position, and the Core Drill's Core Charge toward the next breakthrough.
- **Core Quest card:** shows the current Core Quest with item picture, progress bar, and reward; tapping it points a world arrow at the bottleneck.
- **Power meter:** once the player has built a Generator (`generator`), shows the current plot power boost against the cap (e.g. `+0%` to `+100%`), with a hint when no Generator has fuel. Building more of the factory never lowers it.
- **Bag:** a readout under the cash, always visible: a bag icon, how much ore is carried out of how much fits, and a fill bar. Mined ore flies into it. When full it turns red, pulses and says so, with no pop-up.
- **Top strip:** the event chip (the event running, or how long until the next), the Hyper Vein and overcharge chips, the power meter and the fuel hint sit side by side in the free part of Roblox's top bar, between Roblox's buttons and the Core Quest card. They never stack down the middle of the screen. Where there isn't room a chip shrinks, last chip first, to a shorter form and then to its icon and number, and its full words move to a tooltip. Only on a phone, when even the smallest forms don't fit one row, a second row starts from the very top edge (`ui/TopRow`). Countdowns use fixed-width digit cells so a chip never changes width as its time ticks.
- **Guide line:** the guide's one-line prompt hangs from the bottom of the Core Quest card as a slim tab, never across the middle of the screen. Long prompts shrink to fit and then cut off.
- **Notices lane:** toasts, the reward summary, the "Look" chip and the "A line is stuck" chip share one lane on the right, under the Core Quest and Rush cards and beside the depth gauge, never over it. The lane shows one toast at a time, with `0.25 s` between them. A repeat of the toast showing or waiting merges into it with a count ("x3"). At most `3` wait; past that the least important is dropped, and a busy queue shows each for `1.7 s` instead of `2.8 s`. With a screen open, or where the lane has no room, the toast shows at the top centre under the top bar instead.
- **Reward summary:** a prize from an event, a Giant Geode or a Rush Quest shows as one card in the notices lane that says exactly what was earned (cash, gems, Sparks). It stays `7 s` or until tapped.
- **Banners and cards:** an event's start shows a slim banner under the top bar for `2.6 s` (never more than `3.5 s`). Banners, unlock cards and rare-find cards wait their turn, so two never show together. The lowest rare variant (Sparkling) never gets a centre card or banner: a toast in the lane at most. Coins and Sparks flying to the HUD draw under an open screen's panel.
- **World cues:** a stopped line shows its cause once: a loud red marker with a label sits on the broken cell, drawn over everything (through buildings and the Core) and never smaller than `34 px` on screen, while the machines that only stop because of it show a small icon with no words. When the break is off screen an arrow at the edge of the screen points to it. Labels in the world (status words, break labels, lift and pad signs) are never smaller than `26 px` on screen and never larger than a cap, in design pixels times the UI scale: `36` for the break label, `28` for signs and status badges, `30` for icons. Only the `3` status badges nearest the middle of the screen, and the one under the pointer, show their words; the rest show their icon alone. A label that would cover the top strip, the cash or the bag hides until it is clear of them. Labels stack instead of overlapping. In build mode, every building of Mk 2 or above has a small Mk badge over it; a Generator with nothing to burn has a pulsing fuel icon over it, on the same floor and within the same reach; a Sorter shows the item it's set to over it, for every Sorter on the floor in build mode and for those within 20 studs otherwise.
- **Stuck chip:** when a line on the current floor has been stuck for `4 s`, a chip in the notices lane says "A line is stuck: tap to see"; pressing it points the guide's arrow at the break and puts the chip away while it does, so it never covers the break. It stays away for `10 s` after the player builds within `6` cells of the break, so it doesn't nag mid-build.
- **Upgrade with F:** the first press on a building shows its upgrade price and what changes, and spends nothing; a second press on the same building buys it. Each press shows exactly one message, and placement messages never show while upgrading.
- **Build hotbar and menu:** slots 1 to 7 hold pinned buildings; slot 8 is always **More**, which opens the full build menu (a grid grouped as **Logistics**, **Production**, and **Special**). Default pins fill in unlock order; once more than seven buildings are unlocked, Bridge leaves the default pins first (belt drags place bridges automatically), then Cash Portal. Pins can be rearranged by dragging in the build menu.
- **Build bar:** one row at the bottom edge: the tools (Rotate, Move, Upgrade, Remove, Undo and Done), then the hotbar. A status pill over it names the mode and how to leave it for the input in use ("Remove mode: right-click to leave"). A tool looks plain until it is on. Remove turns its button, the pill and a tag at the cursor red; Upgrade and Move do the same in their own colours. On a phone the tools take the menu's place on the left edge.
- **Build mode transition:** the hotbar and build tools appear only in build mode; the left rail slides away, and the Core Quest card shrinks to a slim form (icon, progress bar and count) that stays in the top right.
- **Depth gauge:** each layer is a button that looks pressable. The current layer has a bright highlight and an arrow beside it. A layer not reached yet shows a padlock and "Locked", never its name.
- **Count badges:** a red count badge is a circle for one digit and a pill for more, on the rail and on Claim All.
- **Screen panels:** a screen's panel is centred in the room under Roblox's top bar and scaled down to fit it, so no panel is cut off by a short window.
- **Screen-size limits:** phones show the menu as one row of at most four buttons, so the thumbstick has the room under it.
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
- **Screens:** the left rail opens **Shop**, **Codex**, **Recore**, and **More** (which links to **Recipes** and **Settings**); the gear opens **Settings**, slot 8 opens the **Build Menu**, and returning with stored earnings opens the **Offline Vault**.
- **Settings:** Music, Sound FX, and Machines volume in steps of `0` to `10`, Mute All, **Visual FX** (Full, Reduced, Minimal), and **Hide Other Items** (draws only the player's own plot's items), all saved with the player's data.
- **Shop:** rows keep a fixed order, so a row never jumps when something is bought. The Max button says what it will do ("Max +12" over "$34K"), buying at most 500 levels at once.

## 4. Onboarding

- No text walls. A world arrow and a pulsing highlight point at one thing at a time; a one-line prompt names the action using the player's current input device.
- Teach each feature the first time it is needed; show a hint only if the player stalls for ~8 s.
- Starting Cash (`0`) and early prices are arranged so the only affordable purchase is the right one.
- The tutorial covers all seven layer-1 Core Quests through the breakthrough and the 5:00 personal mini-meteor, not a separate mode. It can never soft-lock: every step is completable from any state, and a rejoin resumes at the right step.
- The guide keeps no record of steps. It works out the next one from how things stand: the quest, the cash, what is built, and whether the belts reach the Core. So doing things out of order skips ahead, and it points at the nearest ore, a free ore node, the best spot for a Forge, or the cells a belt should go along.
- It points in four ways: an arrow and glow on a thing, chevrons along the way to it, a bouncing arrow at a button, and an arrow at the edge of the screen for anything out of view. None of them take input.
- A finished Core Quest shows one card with everything it unlocked. The card goes after `2.6 s` or with a tap, cards queue so there is only ever one, and the guide waits for it. Unlock cards still waiting fold into one ("3 new unlocks").
- Screens that need an answer (the Offline Vault's claim, the Recore confirm) always sit above every notice and card, and cards wait while the Vault is open.
- The guide's bouncing hand only points at a button that is on screen and can be pressed: not clipped away, not under an open screen, and not while the Vault waits for an answer.
- With a Drill in hand, the guide points at the nearest free ore node, with the edge arrow when it is off screen. Then the new thing is pointed out in the hotbar or at the Shop.
- Anything that comes between the camera and the player fades out: buildings and cave decorations. In a camera shot (the breakthrough ride, a rare find's push-in) it is whatever comes between the camera and what the shot looks at; the shots also pick, from a few angles, the one with the least in the way.

## 5. Feedback ("juice") in build order

Effect size is inverse to frequency: tiny effects for things that happen constantly, spectacle for rare moments. Everything below is client-side.

1. **Place a building:** scale `0.6` to `1.08` to `1` in `0.22 s`, dust puff, expanding base ring, thunk plus chime, light haptic; neighbours bounce 3%.
2. **Cash tick:** aggregate sales every `0.5 s`; the counter rolls for `0.4 s` and pops `1.06x` with a small sparkle.
3. **Sale at a seller:** at most one popup per seller per second (`+$1.2K`, rises and fades), item squashes into the intake, a few sparks, and a pitch-ladder tick that climbs with consecutive sales and resets after `1.2 s`.
4. **Upgrade:** `60 ms` local freeze, white-hot flash, 360-degree spin, `"Mk 2!"` slam, rising note.
5. **Buttons and panels:** button press `0.08 s` to `0.92` scale, release `0.25 s` with overshoot; panels animate in `0.28 s` with overshoot and out in `0.15 s`.
6. **Living factory:** belts scroll, machines pulse on their work beat, each machine has one glowing "face" that blinks, and drills spin and spit chips.
7. **Variant item:** Shiny plays a rarity-coloured beam and aura travelling with the item plus a sting, and a small banner for the owner. Each rarer variant's banner is bigger and in its own colour (Shiny cyan, Golden gold, Prismatic pink, Voidheart purple). Golden adds a brief soft flash and a short skippable camera push-in for the owner, plus one line in a small server ticker for everyone else (no banner). Prismatic and Voidheart trigger a full server banner.
8. **Layer breakthrough:** the full sequence described in [Game design](game-design.md#7-progression-inside-a-layer), about `9 s` long. This is each layer's headline spectacle. The server has already opened the layer, so the ride is only for show, and it ends with the player standing in front of the new floor's Core. Popups wait until it is over. With reduced motion the screen fades to dark and back instead.
9. **Core Quest complete:** a dozen coin icons arc to the counter, the Core Charge leaps, and the unlock card flips in.
10. **Geode crack:** shake, crack lines, burst, rarity beam, and the gem pops up and rotates.
11. **Remove:** quick shrink, and a refund popup flies to the counter.
12. **Offline earnings:** the Offline Vault door opens, the number counts up with acceleration, and tapping Claim explodes into coins.
13. **Codex discovery:** silhouette fills with colour, card flips, and a stamp sound plays.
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
- **Settings:** Music, Sound FX, and Machines in steps of `0` to `10`, plus Mute All, saved with the player's data. The gear on the HUD, `More` on phones, `P` on a keyboard, and d-pad down on a gamepad open it.
