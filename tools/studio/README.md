# Studio CLI

Controls the Roblox Studio running on this PC, through Studio's built-in MCP server. Windows only, no dependencies.

Needs Assistant > Manage MCP Servers > **Enable Studio as MCP server** turned on in Studio, once. The tools start Studio themselves.

```
node tools/studio/cli.mjs <command> [--studio <id|name>] [--timeout <ms>]
```

`--studio` is only needed when several places are open. Exit codes: 0 success, 1 failure, 2 wrong usage, 3 Studio hung and was killed (see [Hangs](#hangs)), 4 Studio is on the owner's screen and was left alone (see [The owner's Studio](#the-owners-studio)).

| Command | What it does |
| --- | --- |
| `studios` | Lists connected Studios as JSON. |
| `state` | Play mode and available datamodels. |
| `exec [--dm Edit\|Server\|Client] --file x.luau` | Runs Luau and prints what it returns. Also `--code "..."`, or `-` for stdin. `--dm` defaults to Edit; Server and Client need a playtest. |
| `play start` / `play stop` | Starts or stops a playtest. Returns once the mode has changed. `play start` skips the title on joining; `play start --title` keeps it. |
| `console [--tail N] [--grep regex]` | Prints the Output log. `--grep` ignores case and applies before `--tail`. The log spans every playtest and place since Studio started. |
| `capture --out x.png [--camera x,y,z --look x,y,z]` | Saves a screenshot of the viewport and prints its path. It captures the player's view in a playtest and the editor's otherwise; `--dm` picks another. |
| `key ...` / `mouse ...` | Sends input to the playtest. See below. |
| `navigate <x> <y> <z>` or `navigate <path> [--speed N]` | Walks the character somewhere. |
| `open <file.rbxl>` | Stops Studio and starts it again on this place, muted and hidden. Nothing in the old place is saved. |
| `close` | Stops Studio. Nothing is saved. |
| `window status` / `park` | Prints where Studio's window is and whether Studio is hidden. `park` also gives a hidden window its size again. Never takes focus. |
| `save` | Saves the place, like Ctrl+S. |
| `call <tool> [JSON \| @file \| -]` | Calls any Studio tool. `studio_id` is filled in. |
| `tools` | Lists the tools `call` can use. |
| `test-multiplayer --players N [--args JSON] [--title]` | Runs a server and N clients, hidden and silent. See [Multiplayer tests](#multiplayer-tests). |
| `align [--tolerance px] [--out x.json]` | Lists every icon and label in the playtest that is off the centre line it should share or draws past the edge of the button, card or panel it is on, every outline cut off by a list or anything else that clips, every outline a list's fade is painted over, every badge or keycap something else is painted over, and every two buttons whose outlines touch. See [Checking alignment](#checking-alignment). |
| `contrast [--out x.json]` | Lists every label and icon in the playtest that is hard to see against what is behind it, with both colours and their contrast. See [Checking contrast](#checking-contrast). |
| `phone [screens] [--size WxH] [--now] [--out x.json]` | Lists the buttons and words that are too small on a phone, screen by screen. See [Checking a phone](#checking-a-phone). |
| `hold [--stop]` | Keeps the connection to Studio open. Other commands start this in the background by themselves. |

Two more scripts sit beside the CLI: `lock.mjs` shares Studio between sessions, and `audio.ps1` mutes it. See below.

## The owner's Studio

The owner opens Studio on screen and plays, at any time and without warning, while tests run Studio hidden (see [Opening and closing](#opening-and-closing)). A test never restarts, drives or stops the owner's:

- **Every command checks first,** and again once it is connected, right before it does anything. While a Studio is on the owner's screen, `dev-open.mjs` and every `cli.mjs` command that would start, drive or stop Studio does nothing, prints `Studio is on the owner's screen: left alone` and exits with **code 4**. `--force` does not change that. A command that is already running when the owner opens Studio ends the same way.
- **On code 4, stop.** Release the lock, then ask for it again: `acquire` waits until the owner is done. A script needs no check of its own before each step, only to stop at the first command that fails.
- **Looking is allowed:** `studios`, `state`, `tools`, `console`, `window status` and `audio.ps1 status`.
- **The owner's button wins.** `dev-open.mjs --show` is the one exception. It stops any Studio, a test's hidden one without asking, and opens the owner's. Never run it from a test.
- **In doubt, Studio is the owner's.** A Studio that can't be placed on either desktop is left alone too, and so is every Studio when Windows can't be asked. Only the owner's button goes ahead then.

One function gives the answer for every script: `findStudios` in `desktop.mjs`. It asks Windows which desktop each Studio's windows are on, which takes about 0.6 seconds each time. It carries `desktop.ps1` and `native.ps1` along instead of reading them each time, so the `hold` process still gets an answer after the worktree it was started from is gone. `stand-in.mjs` replaces it in tests, along with everything else that starts a program, so the refusals are tested without a Studio.

`native.ps1` keeps the compiled part of these scripts in `%LOCALAPPDATA%\Deepbelt\native`, so PowerShell doesn't compile it again on every call. The folder can be deleted at any time. A script that has not answered after 60 seconds is given up on, and its command then prints nothing.

## Opening and closing

A place is never closed from inside Studio. Closing one with unsaved changes brings up Studio's "Save changes?" prompt, and a close request that met that prompt has hung Studio and frozen the whole PC, twice. So `open`, `close` and `scripts/dev-open.mjs` kill Studio's process tree and start Studio again. That takes about 15 seconds, and no prompt can appear. `call close_place` and `call open_place` are refused for the same reason.

Unsaved edits in the open place are lost, which costs nothing for a place built from source. `dev-open.mjs` refuses to go on if Studio has some other place open with work in it, or cannot be asked; a Studio that Windows calls hung twice, 5 seconds apart, is not checked, because nobody could save its work. `--force` skips that check, but not the one for [the owner's Studio](#the-owners-studio).

Studio starts muted and hidden. Windows can hold several desktops and shows one of them; tests start Studio on another one, of its own. There it runs, draws and answers as usual, and it keeps to 60 frames a second, but nothing it opens can reach the owner's screen or take the keyboard: not its start-up picture, not its window, not a dialog.

- **`window status`** prints `hidden=True`, where the window is and its size, and the title of anything else Studio has open there, such as a dialog nobody can see.
- **`window park`** gives the hidden window its size again (1920x1200, which makes a 1913x865 capture). Do not minimise Studio: a minimised Studio captures a blank picture.
- **A hidden Studio can't be brought to the screen.** To look at Studio, the owner starts it on screen.
- **If the launch fails,** because Windows would not make the desktop or the window never took its size, the Studio it started is stopped.

Moving Studio's windows off screen as they appeared was the way before, and it was not enough: a Studio that is loading does not act on a move for seconds, so its start-up picture stayed on the owner's screen.

The owner gets Studio on screen and with sound from `scripts/dev-open.mjs --show`, which is what the "Open in Roblox Studio" button runs. That Studio starts the ordinary way, on the owner's desktop; if the place it remembers does not fit on a screen, it is maximised on the main one. `audio.ps1 unmute` gives it its sound if it has none.

The editor that shows the button keeps its own copy of its command and does not read `t3.json` again, so a change to the command has to be made in the project's settings there too.

## Hangs

Nothing waits on a hung Studio. While any command runs, and between commands in the background `hold` process, Studio is sent a ping every 4 seconds. Once a Studio has left its pings unanswered for 10 seconds, Windows is asked as well: does Studio's window still answer a message within 5 seconds? The two answers together decide how long the silence may last:

| Studio's window | Quiet PC | Busy PC |
| --- | --- | --- |
| Does not answer Windows either: frozen | 20 s | 60 s |
| Windows can't say (there is no window) | 20 s | 60 s |
| Still answers Windows: slow, or waiting on a dialog | 60 s | 120 s |

A PC is busy when its processors were at least 85% busy over the silence. When processor time runs short, Windows calls a healthy Studio hung now and then, so its "hung" only counts when it is given twice in a row, at least 5 seconds apart. Until then Studio gets as long as one that answers. While the silence lasts, Windows is asked again every 12 seconds, so a Studio that freezes later is caught then. When the time is up, Studio is killed, the lock is released whoever holds it, and the command prints why and exits with code 3. Each hang is also written to `%TEMP%\deepbelt-studio-hangs.log`, with what Windows said and how busy the processors were.

Four cases get more time or are left alone:

- **The owner's Studio:** it is never killed, however long it is silent. The log says it was left alone. Whose Studio it is gets asked again right before a kill.
- **A Studio that is not connected yet:** only its window can be asked, and the same rule holds. It gets 20 seconds of not answering, or 60 on a busy PC.
- **A Studio that has just started, or just been told to start a playtest:** it gets 60 seconds to load before it is watched, whatever Windows says. `play start` itself waits up to 120 seconds for the playtest to begin.
- **A hung Studio that the lock's holder restarts:** when `dev-open.mjs` kills a hung Studio, the watchers see it vanish. They write the hang down and end, but they do not release the lock, so the holder keeps its turn.

The watch is cheap on purpose. While Studio answers, no program is started: the ping goes over the connection that is already open, and whether Studio is still running is asked of Windows directly. `tasklist` runs only on a watch's first look, and when a Studio has gone or a new one shows up. `desktop.ps1`, which asks about the window, runs only for a silent Studio, and every 12 seconds for one that is running but not connected.

After exit code 3, run `lock.mjs status`. If the lock is no longer yours, take it again, then open the place you built with `cli.mjs open`. Report a hang that keeps happening instead of retrying it.

A script that keeps Studio busy for 20 seconds without yielding looks the same as a hang and gets Studio killed. Put `task.wait()` in long loops.

## Input

Chain steps with `then`. Both commands also take Studio's own JSON action list, inline or as `@file`.

```
key press E
key hold W 1500 then press Space
key down LeftShift then wait 500 then up LeftShift
key type hello

mouse move 400 300
mouse click 400 300 right
mouse click LocalPlayer.PlayerGui.Hud.BuildButton
mouse drag 100 100 300 300
mouse scroll up 3
```

Key names are Roblox `KeyCode` names. Digits and `enter`, `esc`, `shift`, `ctrl`, `alt` work too. Mouse coordinates are
GUI pixels, the same as a `GuiObject`'s `AbsolutePosition`: they start under Roblox's top bar, so a button in the top
bar has a negative `y`. They are not the pixels of a `capture`, which is at the display's scale (1.25 times as big on
this PC). A click at `x y` often does nothing on a button the pointer
wasn't already over, so click an instance path instead: that works every time.

## Multiplayer tests

`test-multiplayer` starts a server and N clients, each a Studio of its own. It returns when a server script calls `game:GetService("StudioTestService"):EndTest(result)`, and prints that result. The server can read `--args` with `GetTestArgs()`. `--timeout` is the longest the test may take, 30 minutes unless given. The clients skip the title on joining; `--title` keeps it.

While the test runs, the server and each client are listed in `studios`, so they can be driven with `--studio <id>`. Ending one by hand:

```
node tools/studio/cli.mjs exec --studio <server id> --dm Server --code 'game:GetService("StudioTestService"):EndTest("done")'
```

The new Studios can't be seen or heard, and no extra step is needed for that. What keeps them unheard is the mute in the volume mixer, which the guard checks and enforces. The silent place is a second layer, for a Studio that starts unmuted:

- **Hidden:** Windows puts a program on the desktop of the one that started it, so what a hidden Studio starts is hidden too. `desktop.ps1` counts such a Studio as a test's from its first moment, so nothing here takes it for the owner's.
- **Silent:** before the test starts, `silence.luau` puts every sound in the place under a sound group at volume 0. The Studios load a copy of that place, with a script that does the same for every sound made later, a moment after it was made. The character sounds of Roblox's own scripts start before that moment, so the script also moves each client's listener a million studs away. Three sounds of Roblox's own menus (the volume slider's and the screenshot shutter's) are out of a script's reach. Nothing in a test plays them. So this layer makes the place silent as far as is known, but it is no guarantee: whatever gets past it is left to the mute. The open place gets its sound and title back afterwards, also when the test fails or runs out of time. First that Studio must say that its call to start the test is over, as until then it could still start a server. If it does not do both within 30 seconds, it is stopped and the command says so: open the place again.
- **Watched:** `guard.ps1` runs from before the start until every added Studio has closed and none can start any more. 20 to 28 times a second it looks for a window of the test's on the owner's desktop, and for a Studio of the test's that is not muted, on any output. At the first of either it stops every Studio of the test, the one that started it included, and the command fails and says what it saw. If the owner opens Studio meanwhile, the test is stopped the same way and the command exits with code 4. It goes on looking while it stops the added Studios after a failed test. If some are still there 5 seconds after it first told one to end, it stops the one that started the test as well.
- **Never unwatched:** the guard holds the Studio that starts the test in a Windows job object, and Windows puts everything that Studio starts into it too. When the guard ends, so does all that is in it, and the guard ends when the command does. So killing either one stops the whole test within about 2 seconds, and the Studio that ran it: open the place again. Only a guard that ends in the ordinary way leaves that Studio running.
- **Nothing else is touched:** the guard stops and mutes only what is in that job object. It never goes by a process id, which Windows gives to another program once its own has ended.

The guard sees only what the test's Studios start themselves. A window that Windows opens on their behalf, such as its error report after a crash, is another program's.

The guard's last line sums up the run: `summary looks=1469 every=45ms longest=182ms windows=0 mixer=4 peak=0.0000 peakUnmuted=0.0000`. `mixer` is how many of the Studios had a place in the volume mixer, and `peak` the loudest any of them played, read before the mute. Above 0, something got past the silent place: `peakBy` is the process id of the Studio that played it and `peakAt` the time, and nobody heard it as long as `peakUnmuted` is 0.

**"was not muted" on the first try:** Windows starts a program with the mute it had when it last ended. After the owner has used Studio with sound, the server and clients start unmuted, and the guard stops the test, silently. It has muted them by then, so run `dev-open.mjs` and the test again.

## Taking turns

Only one Studio runs on this PC. Take the lock before driving it, and release it when finished:

```
node scripts/build.mjs && node tools/studio/lock.mjs acquire <name> --wait-min 30 && node tools/studio/cli.mjs open build/Deepbelt.rbxl
node tools/studio/lock.mjs touch <name>
node tools/studio/lock.mjs release <name>
node tools/studio/lock.mjs status
```

`acquire` waits its turn: sessions get Studio in the order they asked, and `release` hands it straight to the next in line. While a Studio is on the owner's screen nobody gets a turn: `acquire` goes on waiting, and that time does not count towards `--wait-min`. `status` prints the holder and then the line, and while the owner has Studio it says so on the first line, above the holder. Add `--first` to `acquire` only for a turn that other sessions are waiting on.

- **Nothing runs without the lock:** chain `acquire` with your first Studio command using `&&`. In a script, run `status` before every Studio step, and stop if its first line does not name you. A session that restarts Studio without holding the lock breaks the turn of the one that does: the hang watchdog then kills Studio and frees the lock, and the next session does the same.
- **Keep it alive:** run `touch` every few minutes while working. A lock not touched for 12 minutes goes to the next in line. If the owner has opened Studio, `touch` says so and exits with code 4: stop and release.
- **Never wait for a heavy command while holding Studio:** build the place before asking for the lock, and open it with `open`, which needs no turn in [the line for heavy commands](../heavy.mjs). `dev-open.mjs` builds first, so it suits a PC that nobody else is using.
- **Have the turn ready:** write the whole run before asking for the lock, and keep a turn to about 12 minutes. Fix what it finds after `release`, not while holding Studio.
- **Finish cleanly:** stop the playtest before `release`.
- **After a hang:** if Studio hangs and is killed, the lock is released for you. Take it again before starting Studio.

## Keeping Studio quiet

The owner uses this PC while tests run, so Studio must be muted before any playtest. `open` and `dev-open.mjs` mute it when they start it; check with `status`. `mute` and `watch` leave the sound of a Studio on the owner's screen alone, and `mute` then exits with code 4:

```
pwsh -NoProfile -File tools/studio/audio.ps1 mute
pwsh -NoProfile -File tools/studio/audio.ps1 status
pwsh -NoProfile -File tools/studio/audio.ps1 unmute
pwsh -NoProfile -File tools/studio/audio.ps1 watch -Minutes 30
```

It mutes only Roblox Studio in the Windows volume mixer and prints one line per Studio, such as `12024 RobloxStudioBeta muted=True volume=1.00`. `test-multiplayer` sees to its own Studios (see [Multiplayer tests](#multiplayer-tests)); `watch`, which mutes every Studio again every 0.4 seconds, is for anything else that starts one. Leave Studio muted when finished, and tell the owner it is muted.

## Checking alignment

`align` looks at everything shown under the player's GUI in a running playtest and lists each icon or label that is more than `1.5` pixels (or `--tolerance`) off the centre line it should share, then how many pairs it measured. It exits with 1 when it finds any. Open the screen first, with the client commands below (`openScreen`, `quests`, `find`, `tip`, `pretend` for the phone layout), then run it.

```
node tools/studio/cli.mjs align
Modal.Window.TitleBar.Icon: centre y 37.6 vs 33.6 (+4 px), nudged in Modal.Window.TitleBar
1 fault in 412 pairs measured, 230 icons and labels in 96 containers.
```

It measures what is drawn, not the boxes: an icon drawn from shapes by the union of its shapes and their outlines, an icon from the art by where its art is drawn on its square (`content` in `IconAtlas.luau`), and text by its line of glyphs. Within one container it expects:

- an icon beside a label or another icon, overlapping it in height, to share its middle height (and likewise an icon over a label, both centred across, to share its middle across);
- an icon beside two lines of text, one over the other, to sit on the middle of the two together, whether they are beside it in the same frame or in a clear frame of their own;
- anything whose box is centred in its container to draw centred in it;
- anything big, anchored at its middle and within `6` pixels of its container's centre, with nothing beside it on that axis (such as a caption under an icon), to be centred: that is a pixel nudge.

Text aligned left or right is not expected to centre across. Coins, Sparks and ore in flight (`CoinBurst`) are left out: two that pass each other were never meant to line up. So are icons meant to lie over each other, such as the coins in the Offline Vault: their frame is marked in the code with `Heap.mark()` (`src/client/ui/components`), and only its icons' places beside each other are left out. Labels that a list has scrolled off the screen are left out too, as Roblox stops updating where those are.

It then looks for outlines that are cut off. An outline draws outside its frame, so anything that clips (a list that scrolls, a `CanvasGroup`, `ClipsDescendants`) cuts it off when the frame is too near its edge. For each visible outline it works out what the outline covers, with a button swollen as it is under the pointer, and lists the ones that pass an edge by more than half a pixel. The outline round what a gamepad has selected is left out, as Roblox draws that one whole whatever its button is in:

```
Screens.….UpgradesBox.Upgrades: cuts off 5 outlines at its left edge, by up to 3.8 px: pickaxe_power, bigger_bag, …
Outlines cut off at 1 edge, of 98 outlines in something that clips, with 1 list scrolled to both ends.
```

A list cuts rows at its ends while it is part way, so every list on the screen is scrolled to its start and to its end, where that end's edge counts, and is then put back. The sides always count. At both ends it also looks for a fade (`ScrollBox`'s `FadeTop` and `FadeBottom`) painted over an outline: past the rounded edge of a window it is in, or over anything outlined beside its list. Lists that scroll are made with `ScrollBox`, which leaves the room; `node scripts/ui-clips.mjs` (part of `check.mjs`) fails on one that isn't, and on anything else that clips without a `-- clip:` reason.

It lists every count badge and keycap (`Badge` and `KeyHint`) that something beside it is painted over by more than a pixel. They stand over the edge of their button, so they can reach the next one. One that is hidden whole is left out: that is a window over the HUD.

```
Hud.….Rail.shop.Body.Breathing.Badge: under Hud.….Rail.codex.Body.Breathing.Lip, by 5.3 px
1 of 4 badges and keycaps partly hidden.
```

It lists every two buttons (`Pressable`) whose outlines touch, or are less than a pixel apart. An outline is drawn outside its button, so two buttons that are `8 px` apart can look like one. Two that reach far into each other are left out: those are in different layers, such as a window over the HUD.

```
Screens.….core_boost.BuyMax: 0 px from Screens.….core_boost.Button
1 pair of buttons touching, of 12 buttons.
```

Last, it lists every word and icon that draws more than a pixel past the edge of what it is on: the nearest thing round it that has a fill or an outline, with a button's lip counted as part of the button. It goes by the ink, without outlines, and only by what a list shows of it. When it finds any it measures again a second later and keeps the ones still there, so that something popping up doesn't count:

```
Hud.….DepthGauge.Charge.Words.Icon: 1.7 px past the top edge of Hud.….DepthGauge.Charge
1 past the edge of what they are on, of 42 words and icons on something.
```

Something that is meant to stand over an edge is marked in the code with `OverEdge.mark()` (`src/client/ui/components`). A count badge or a keycap needs no mark: it has a fill of its own, so its words are on it.

[align.luau](align.luau) measures, inside Studio, and [align.mjs](align.mjs) decides; `--out` saves what was measured.

## Checking a phone

`phone` lays the UI out as a phone in a running playtest, opens one screen after another, and lists what is too small there. It does so at 667 by 375, the smallest phone the layout is drawn for, and at 780 by 360, or at one `--size`. A screen with something wrong is measured again a second later, so that coins flying past or a button still popping up do not count. It exits with 1 when it finds anything, and puts the layout back afterwards. The Sorter's and Cargo Tube's choices open only for one that is built, so where the plot has none it builds one on layer 1 and leaves it there.

```
node tools/studio/cli.mjs phone
node tools/studio/cli.mjs phone hud,layers,shop --size 667x375
== hud 667x375
SMALLBTN 60x22 EventChip.Row.Go
1 fault, 14 buttons and 31 lines of words measured.
```

| Fault | What it means |
| --- | --- |
| `SMALLBTN` | A button takes touches over less than `44` by `44` points, with the area round it (`ui/components/TouchArea`) counted. |
| `COVERS` | The area round a small button reaches over another button that it isn't drawn over. |
| `UNDER` | The area round a small button is under a button of another ScreenGui, which takes the touches there. |
| `SHARED` | The areas round two small buttons lie over each other. |
| `PASTLIST` | The area round a small button reaches past the end of the list it is in, or the button is mostly scrolled out of sight and still has one. |
| `SMALLTEXT` | Words drawn under `11` points. |
| `CUT` | Words that don't fit where they are, and don't end in dots either. |
| `OFFEDGE` | Something drawn past an edge of the screen. What a list has scrolled out of sight doesn't count. |

It does not scroll: each list is measured as it opens. To measure the rest of one, scroll it and use `--now`. A button that is only partly in its list may be smaller than 44 points there. What lies behind an open panel is not compared with what is on the panel.

For something that needs staging first (an event's chip, the stuck line's chip, a machine's card, long goals with `goals`), put it up with the client commands below after `pretend`, then measure what is there with `--now --size 667x375`. The screens it opens are listed in [phone.mjs](phone.mjs), which also decides what is a fault; [phone.luau](phone.luau) measures, inside Studio.

## Checking contrast

`contrast` looks at every label and icon shown under the player's GUI in a running playtest, and lists the ones that can't be told from what is behind them. It exits with 1 when it finds any. Open the screen first, as for `align`.

```
node tools/studio/cli.mjs contrast
Hud.Root.….Quests.Icon: icon shapes, 15 px: #59608f on #502eb5 is 1.46 to 1, needs 3
1 hard to see, of 212 labels and icons measured against what is behind them (64 more are covered up, and 0 can't be measured).
```

The ratios are in [Contrast](../../docs/design/ux-spec.md#6-look). It looks at 35 points across each one and works out what is painted there: every fill drawn before it, in order, with gradients taken at that point, see-through fills and groups blended, and anything clipped left out. A label or icon counts when at least a fifth of those points are too faint, so the edge of a bar passing under it doesn't. Over a picture, or with next to nothing painted behind it, only an outline of `2 px` or more will do. What is under an open window is left out as covered up, unless the window is more than half see-through, as while it fades in. What could be hidden by a picture is listed as not measured, and so are a picture that isn't one of the game's icons and words with rich text in them. Coins in flight and the title's own shadow are left out. Sizes and outlines are in design pixels, before the screen's own scale. It doesn't look at 3D models in a window or the marks over machines.

[contrast.luau](contrast.luau) measures, inside Studio, and [contrast.mjs](contrast.mjs) decides, with the same rules as `node scripts/ui-contrast.mjs` (part of `check.mjs`), which works the colours out from the code; `--out` saves what was measured. The two catch different things: the script sees every state the code can be in, and lists the places it can't read; this sees what only shows once drawn, on the screen that is open.

## Testing shortcuts

The game opens on a title, and nothing else (HUD, guide, cards) appears until Play. `play start` skips it for you by setting the `SkipTitle` attribute on the server's `workspace`; to skip it any other way (a playtest started from Studio's own button), set the same attribute from a server script, or call the client's command from a server script: `ServerStorage.SimDebug:Invoke("client", player, "skipTitle")`. The `pressPlay` command presses Play, and `title` returns where it is (`phase`: loading, title, arriving or playing) and its timings. Setting `SkipTitle` in Edit mode keeps it off for every playtest of that place until the place is reopened.

In a Studio playtest, chat commands skip ahead: `/quest` meets the current quest's target and leaves it waiting to be claimed (run it again to claim it; a quest that asks for buildings on the plot, such as "5 Generators at Level 2", is un-met again within a second unless the buildings are really there, so place them first with `place`), `/layer 3` finishes and claims quests and breaks through until layer 3 opens, `/event giantGeode` starts an event now, `/away 90` acts as if 90 minutes had passed. The full list is at the top of [PlayDebug.luau](../../src/server/play/PlayDebug.luau). They do nothing in a live server.

A script run with `exec` reaches the same commands, and a few more, through `ServerStorage.PlayDebug`:

```lua
local debug = game:GetService("ServerStorage").PlayDebug
debug:Invoke("layer", player, 3)
debug:Invoke("event", player, "giantGeode")
```

To skip typing, press K in a playtest or click the "Dev" tab in Roblox's top bar, just right of Roblox's own buttons (the HUD keeps clear of it there). The panel has buttons for cash and Sparks, quests and layers, events, rare finds, time away, and factories. It exists only in Studio and uses a Studio-only remote, so a live game has neither. "Hide tab" removes the tab until the next playtest (K still works), and setting the `DevPanelHidden` attribute on `workspace` to true hides it for clean screenshots.

Two client commands put up a card that is otherwise slow to reach: `SimDebug:Invoke("client", player, "discovered", "prism_ore")` shows a "New: Prism Ore" card as if the item had just been found (a variant id as the next argument makes it "New: Shiny ..."), and `"finaleReward", 50, 1, 20` shows the finale's reward card (Sparks, Star Beacon Level, seconds), which `/quest` cannot reach because Layer 6 asks for upgraded buildings.

`SimDebug:Invoke("client", player, "scene", "finale")` plays the finale's camera scene by itself, from wherever the player is, and `"scene", "recore"` the Recore's; nothing is given or changed. To capture the same moment of either every time, set the `SceneHold` attribute on `workspace` to a number of seconds from a client script: the scene stops there until the attribute changes. The finale's shots start at 0 s (the Core), 1.4 (the climb), 4 (the Beacon), 7.5 (held on it) and 9.7 (the way back, until 11.5); the Recore's at 0 s (the climb), 1.6 (the crown grows), 3 (held) and 4.4 (the way back).

The scripts in [tests/studio](../../tests/studio) run inside a playtest and print their results to the Output log. The first lines of each say how to run it: some with `exec --dm Server --file` or `--dm Client`, some with `test-multiplayer`.

## Gotchas

- `exec` prints only the first value returned. A table with both list items and named keys loses the named keys.
- `exec` gets its own copy of every module it requires, so reading or changing a service from `exec` does not touch the running game. Go through `ServerStorage.PlayDebug` or `SimDebug` instead.
- `exec` in a playtest sets the camera back to `Custom` when it returns, so a view that a script sets up is gone by the time `capture` runs. `capture` is a call of its own, not part of the script, so give it the view with `--camera` and `--look`, which set it for that frame.
- PowerShell treats a bare `@file` as splatting, so quote it: `'@args.json'`.
- `hold` keeps running the code it started with. After changing it, run `hold --stop`.
- `capture` takes about 2.8 seconds a frame, so a clip made from captures is a time-lapse. The follow camera often faces the character; use `--camera` and `--look`.
- `capture` does not draw labels set to show on top of everything, such as the break marker and the cash pop-ups. Those can only be seen in a Studio that is on screen.
- `/quest` on a layer's last quest leaves the next layer ready, and nothing moves the character until the Break through button is pressed. `/layer` presses it for you and plays the breakthrough scene, which ends by moving the character to the new floor. Wait for it to finish before placing a character.
- To see how a multiplayer test is getting on, read the server's Output with `console --studio <server id>` while it runs. It is gone once the test ends.
- "The server fell behind" warnings in a playtest are usually the client: Studio runs the playtest's client and server on one thread, so a slow client frame stalls the server too. To see where the server's own time goes, set `ProbeFrames` to true on `workspace` in Edit mode before `play start` (or invoke `ServerStorage.SimDebug` with `"probe", "start"`), then `"probe", "read"` lists each frame of 0.2 s or more with the time each server stage took in it.
