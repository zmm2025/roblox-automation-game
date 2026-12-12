# Contributor guide

Deepbelt is a Roblox factory and tycoon game. Players build conveyor-belt factories on stacked floors of a plot in a shared six-player vertical shaft, sell into the Core Drill, and break through to deeper layers.

Read [docs/vision.md](docs/vision.md) first for the project's taste and goals, then [docs/design/README.md](docs/design/README.md) for the rules and numbers. [docs/known-issues.md](docs/known-issues.md) lists what is still open or untested.

## Hard rules

1. **Stay private:** nothing is published or made public without the owner's explicit prior approval. The repo stays private, the game stays unpublished, and uploaded assets stay private.
2. **No tool attribution:** never include credits, trailers, or mentions of coding tools, automation, or generators in commit messages, PR titles or bodies, branch names, code comments, or docs.
3. **No paid cash, luck, or gambling:** never sell in-game cash or luck for Robux, and never add gambling mechanics. Paid random rewards are regulated on Roblox; unpaid random rewards (such as Geodes) are fine.
4. **Protect the Roblox account:** anything uploaded to Roblox must be plainly benign and accurately named.
5. **Keep secrets out:** secrets such as the Roblox Open Cloud API key must never enter the repo, logs, PRs, or command output. Scripts read the key from the file path in `ROBLOX_ASSETS_KEY_FILE`.

## Workflow

- Make every change in an isolated git worktree on its own branch, open a pull request against `master`, and squash-merge it (the repo only allows squash merges).
- Structure every PR body with these sections in order: `Summary`, `Preview`, `Testing`, `Notes`.
- Attach visual evidence in `Preview` (screenshots, clips, or rendered output for non-visual changes) using `node scripts/pr-evidence.mjs <pr> <files...>`. Do not commit evidence images to the branch.
- Run `node scripts/check.mjs` locally and wait for CI to be green before merging.
- In `Testing`, record the exact commands you ran and their real results, including any failures.
- Before any major decision, do current research first (Roblox platform rules and APIs change often) and record what you learned in the PR `Notes` or the relevant doc.

## Commands

Needs [Rokit](https://github.com/rojo-rbx/rokit) and Node 20 or newer. Run `rokit install` once to install the tools.

| Command | What it does |
| --- | --- |
| `node scripts/build.mjs` | Builds `build/Deepbelt.rbxl`. |
| `node scripts/dev-open.mjs` | Builds the place and opens it in the running Studio. |
| `node scripts/test.mjs` | Lints and runs the unit tests. |
| `node scripts/check.mjs` | Runs everything CI runs. |
| `node scripts/assets.mjs all` | Uploads and imports 3D models. See [its reference](assets/README.md). |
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
- Only one Roblox Studio runs on the dev PC and it is shared. Take the lock before driving it and mute it before any playtest (see [Taking turns](tools/studio/README.md#taking-turns) and [Keeping Studio quiet](tools/studio/README.md#keeping-studio-quiet)). Stop playtests when finished, and do not leave unsaved edits you care about in the open place (`dev-open.mjs` discards them).
- More Studio pitfalls, and the chat commands that skip ahead in a playtest, are in the [Studio CLI reference](tools/studio/README.md#testing-shortcuts).

## Design principles

Hold every change to these goals from [docs/vision.md](docs/vision.md):

- **Mass appeal over niche cleverness:** readable within ten seconds by a typical Roblox player.
- **Satisfying money loop:** keep a clear, punchy drop-and-sell money loop at the centre.
- **Saturated colour and generous VFX:** bold high-contrast look with strong visual and audio feedback, never drab.
- **Always active:** give the player something to do now instead of waiting on cash.
- **Real automation depth:** intermediate parts, splitters, lifts, power, and logistics underneath the approachable loop.
- **Great first minute:** money starts flowing almost immediately after joining.
