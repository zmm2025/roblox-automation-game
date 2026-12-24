# Contributor guide

Deepbelt is a Roblox factory and tycoon game. Players build conveyor-belt factories on stacked floors of a plot in a shared six-player vertical shaft, sell into the Core Drill, and break through to deeper layers.

Read [docs/vision.md](docs/vision.md) first for the project's taste and goals, then [docs/design/README.md](docs/design/README.md) for the rules and numbers. [docs/known-issues.md](docs/known-issues.md) lists what is still open or untested.

## Hard rules

1. **Stay private:** nothing is published or made public without the owner's explicit prior approval. The game stays unpublished, and uploaded assets stay private. The owner has made the repo public, so anyone can read everything pushed or posted to it: no email addresses, real names, or pictures of the owner's desktop.
2. **No tool attribution:** never include credits, trailers, or mentions of coding tools, automation, or generators in commit messages, PR titles or bodies, branch names, code comments, or docs.
3. **No paid cash, luck, or gambling:** never sell in-game cash or luck for Robux, and never add gambling mechanics. Paid random rewards are regulated on Roblox; unpaid random rewards (such as Geodes) are fine.
4. **Protect the Roblox account:** anything uploaded to Roblox must be plainly benign and accurately named.
5. **Keep secrets out:** secrets such as the Roblox Open Cloud API key must never enter the repo, logs, PRs, or command output. Scripts read the key from the file path in `ROBLOX_ASSETS_KEY_FILE`.

## Workflow

- **One change, one pull request:** work in an isolated git worktree on its own branch. Changes reach `main` through a pull request, and the repo only allows squash merges.
- **Checks:** the check passes locally and CI is green before a pull request merges. A change to balance (content numbers, quests, prices, recipes, tuning, or `tools/balance`) runs the full `node scripts/check.mjs`. Any other change runs `node scripts/check.mjs quick`, which leaves out the pacing check: that step takes most of the time, and CI runs it on every pull request anyway. CI does not run on a draft pull request, so open unfinished work as a draft and mark it ready only when the check passes locally; marking it ready runs CI.
- **Back to draft for rework:** a ready pull request that needs more work goes back to a draft (`gh pr ready <pr> --undo`) before anything is pushed to it, and is marked ready again only when the check passes locally. As a backstop, the pre-push hook checks format, lint and types before a push to a ready pull request, and stops the push if one fails. Never skip it with `--no-verify`.
- **Few Studio streams at once:** there is one Studio, and each turn in it takes minutes. When work is split across parallel sessions, plan for about four to six that need Studio, and give any others work that does not.
- **Research first:** before any major decision, do current research (Roblox platform rules and APIs change often) and record what you learned in the PR `Notes` or the relevant doc.
- **Keep the docs true:** a pull request that changes gameplay, UX or numbers updates the matching [design doc](docs/design/README.md), and [docs/known-issues.md](docs/known-issues.md) when it fixes or finds something.
- **Line things up by layout:** icons and labels are centred by layout (a centred `UIListLayout`, or a centre anchor with no offset), never by a pixel nudge. A change that adds or moves anything in the UI runs `node tools/studio/cli.mjs align` on the screens it touched and reports the result in `Testing`.
- **Keep everything easy to see:** text needs `4.5` to 1 against what is behind it, and `3` to 1 when it is `24 px` or more or has the dark outline; an icon's marks need `3` to 1 (see [Contrast](docs/design/ux-spec.md#6-look)). Use colours from `Theme.luau`. `check.mjs` works the pairs out from the code and fails on one that is too faint, and on a place it can't read that isn't in `scripts/contrast/unread.mjs` with a reason; a change that adds or recolours anything in the UI also runs `node tools/studio/cli.mjs contrast` on the screens it touched and reports the result in `Testing`.
- **Big enough for a thumb:** on a touch screen, anything a player can tap takes touches over at least 44 by 44 points. `Pressable` sees to it by itself; any other button uses `ui/components/TouchArea`. A change to a button or a screen runs `node tools/studio/cli.mjs phone` and reports the result in `Testing`.
- **Leave room for outlines:** an outline draws outside its frame, so anything that clips cuts off the outline of what is at its edge. Every list that scrolls is made with `ScrollBox` (`src/client/ui/components`), which leaves the room; `check.mjs` fails on a bare `ScrollingFrame`, a `CanvasGroup` or `ClipsDescendants` without a `-- clip:` comment saying why nothing in it is cut off, and `align` lists any outline that is cut off or that a list's fade is painted over.
- **Show the work as it happens:** on a long task, post screenshots or short clips in the conversation at each milestone, not only at the end, so the owner can look in at any time and see where things stand.
- **Stay out of the owner's way:** the owner uses this PC while work runs. Do not open new windows, take keyboard or mouse focus, or play sound when there is another way. A Studio on the owner's screen is the owner's: the tools leave it alone and exit with code 4, and the turn stops there (see [The owner's Studio](tools/studio/README.md#the-owners-studio)). Studio work follows [Taking turns](tools/studio/README.md#taking-turns) and [Keeping Studio quiet](tools/studio/README.md#keeping-studio-quiet).

### Pull requests

The title is one plain sentence saying what changed, with no prefix. The body has these sections, in this order:

1. **`Summary`:** what changed and why, as a numbered list when there are several changes, in priority order. Say what was left out on purpose.
2. **`Preview`:** visual evidence of the change.
   - Anything a player sees or hears needs screenshots or clips from the real game in Studio, not mock-ups.
   - Show before and after wherever there was a before. Caption each file with what to look at, such as "2 before: the pointer looked like the Delete button", numbered to match `Summary`.
   - A change with nothing to see (docs, scripts, balance) shows rendered output instead: the rendered page, a command's output, a chart.
   - Add the files with `node scripts/pr-evidence.mjs <pr> <files...> --caption "..."`. It stores them outside the branch, so never commit evidence images. A GIF plays inline; a video becomes a link.
3. **`Testing`:** the exact commands you ran and their real results, including failures and how they were fixed. For a Studio playtest, say what you did and what you saw. End with what was not checked.
4. **`Notes`:** research and sources, decisions a reviewer might question, and follow-ups.

[Pull request 34](https://github.com/zmm2025/roblox-automation-game/pull/34) is a good example.

## Commands

Needs [Rokit](https://github.com/rojo-rbx/rokit) and Node 20 or newer. Run `rokit install` once to install the tools. Run `node scripts/pre-push.mjs install` once per clone to install the pre-push hook, and again when that file changes.

| Command | What it does |
| --- | --- |
| `node scripts/build.mjs` | Builds `build/Deepbelt.rbxl`. |
| `node scripts/dev-open.mjs` | Builds the place and restarts Studio on it, muted and hidden. `--show` is for the owner: on screen, with sound. |
| `node scripts/test.mjs` | Lints and runs the unit tests. |
| `node scripts/check.mjs` | Runs everything CI runs. `quick` leaves out the pacing check. |
| `node scripts/assets.mjs all` | Uploads and imports 3D models. See [its reference](assets/README.md). |
| `node tools/heavy.mjs <command...>` | Runs a heavy command, such as the check, when its turn comes: one at a time on this PC, first come, first served. |
| `node scripts/pr-evidence.mjs <pr> <files...>` | Adds screenshots or clips to a pull request. |
| `node tools/studio/cli.mjs <command>` | Controls Studio. See [its reference](tools/studio/README.md). |

## Architecture rules

- **Pure simulation (`src/shared/sim`):** pure Luau, integer-only, deterministic, 10 ticks per second, no Roblox APIs. Must run under Lune as well as in Roblox.
- **Server authority, client rendering:** the server is the sole authority for money and progress. Clients run the same simulation from the same commands only to draw things. Each client draws buildings and items; the server creates no building `Instance`s.
- **Data-driven content (`src/shared/content`):** items, buildings, recipes, floors, quests, and tuning numbers live in plain data tables, not code.
- **Centralised copy:** every piece of player-visible text comes from the strings table (`src/shared/content/Strings.luau`), never hard-coded in systems.
- **Art and audio:** models use vertex colours only (no textures, no `SurfaceAppearance`) and go through the asset pipeline in `assets/`. Audio comes from Roblox's licensed library; nothing is uploaded.

## Known tool quirks

- Lune 0.11.2 cannot parse `if local`.
- Rojo silently drops `Position` on parts; use `CFrame`.
- The place is built as `.rbxl`.
- Keep `Lighting.Technology = Unified` in the project file; changing it triggers a Studio migration dialog.
- Only one Roblox Studio runs on the dev PC and it is shared. Take the lock before driving it and mute it before any playtest (see [Taking turns](tools/studio/README.md#taking-turns) and [Keeping Studio quiet](tools/studio/README.md#keeping-studio-quiet)). Stop playtests when finished, and do not leave unsaved edits you care about in the open place: `dev-open.mjs` restarts Studio, which discards them.
- Never close a place from inside Studio or answer its "Save changes?" prompt by script: that has frozen the whole PC. The tools restart Studio instead, and kill it if it hangs for 20 seconds, or 60 on a busy PC, and longer if its window still answers Windows (see [Opening and closing](tools/studio/README.md#opening-and-closing) and [Hangs](tools/studio/README.md#hangs)).
- More Studio pitfalls, and the chat commands that skip ahead in a playtest, are in the [Studio CLI reference](tools/studio/README.md#testing-shortcuts).

## Design principles

Hold every change to these goals from [docs/vision.md](docs/vision.md):

- **Mass appeal over niche cleverness:** readable within ten seconds by a typical Roblox player.
- **Satisfying money loop:** keep a clear, punchy drop-and-sell money loop at the centre.
- **Saturated colour and generous VFX:** bold high-contrast look with strong visual and audio feedback, never drab.
- **Always active:** give the player something to do now instead of waiting on cash.
- **Real automation depth:** intermediate parts, splitters, lifts, power, and logistics underneath the approachable loop.
- **Great first minute:** money starts flowing almost immediately after joining.
