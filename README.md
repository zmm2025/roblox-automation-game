<img src="assets/icon.svg" width="64" height="64" alt="">

# Roblox Automation Game

Created in [T3 Code](https://t3.codes).

## Development

Needs [Rokit](https://github.com/rojo-rbx/rokit) and Node 20 or newer. Run `rokit install` once to get the tools.

| Command | What it does |
| --- | --- |
| `node scripts/build.mjs` | Builds `build/Deepbelt.rbxl`. |
| `node scripts/dev-open.mjs` | Builds the place and opens it in the running Studio. |
| `node scripts/test.mjs` | Lints and runs the unit tests. |
| `node scripts/check.mjs` | Runs everything CI runs. |
| `node scripts/pr-evidence.mjs <pr> <files...>` | Adds screenshots or clips to a pull request. |
| `node scripts/sim.mjs bench` | Times the factory simulation. |
| `node scripts/sim.mjs render <scenario> <out.png>` | Draws a [test factory](tools/sim/scenarios.luau) as a PNG, GIF or SVG. |
| `node tools/studio/cli.mjs <command>` | Controls Studio. See [its reference](tools/studio/README.md). |
