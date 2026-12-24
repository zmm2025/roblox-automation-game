<img src="assets/icon.svg" width="64" height="64" alt="">

# Deepbelt

A Roblox factory and tycoon game set in a glowing six-player vertical shaft. Drill deeper, build wilder multi-floor belt factories, sell into the Core Drill, and smash through to richer layers.

## Docs

- [Vision](docs/vision.md): goals, audience, and look and feel.
- [Design docs](docs/design/README.md): game design, simulation spec, UX spec, v1 content data, art style, and runtime architecture.
- [Before publishing](docs/before-publishing.md): what Roblox asks for before the game could be made public, and what is left to do.
- [Contributor guide](AGENTS.md): rules, workflow, architecture, and tool quirks.
- [Studio CLI reference](tools/studio/README.md): commands for driving Roblox Studio.

## Development

Needs [Rokit](https://github.com/rojo-rbx/rokit) and Node 20 or newer. Run `rokit install` once to get the tools.

| Command | What it does |
| --- | --- |
| `node scripts/build.mjs` | Builds `build/Deepbelt.rbxl`. |
| `node scripts/dev-open.mjs --show` | Builds the place and restarts Studio on it, on screen and with sound. Without `--show`, Studio stays muted and off screen, which is how automated tests use it. |
| `node scripts/test.mjs` | Lints and runs the unit tests. |
| `node scripts/check.mjs` | Runs everything CI runs. `quick` leaves out the pacing check. |
| `node scripts/assets.mjs all` | Uploads and imports 3D models and icons. See [its reference](assets/README.md). |
| `node scripts/pr-evidence.mjs <pr> <files...>` | Adds screenshots or clips to a pull request. |
| `node scripts/balance.mjs` | Plays the game with a simulated player, and charts how it is paced. |
| `node scripts/balance.mjs check` | Checks the pacing against its [targets](tools/balance/targets.mjs). |
| `node scripts/balance.mjs coverage` | Lists everything in the game, and how often the simulated players use each. |
| `node scripts/balance.mjs compare --with <folder>` | Charts the pacing next to an earlier version's reports. |
| `node scripts/sim.mjs bench` | Times the factory simulation. |
| `node scripts/sim.mjs render <scenario> <out.png>` | Draws a [test factory](tools/sim/scenarios.luau) as a PNG, GIF or SVG. |
| `node scripts/sim.mjs random [--seeds 5000] [--from 1]` | Runs random factories through the server's command path and checks the simulation's rules on every tick. It can be stopped and carries on where it got to. |
| `node tools/studio/cli.mjs <command>` | Controls Studio. See [its reference](tools/studio/README.md). |
