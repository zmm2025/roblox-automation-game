# Studio CLI

Controls the Roblox Studio running on this PC, through Studio's built-in MCP server. Windows only, no dependencies.

Needs Studio open with Assistant > Manage MCP Servers > **Enable Studio as MCP server** on.

```
node tools/studio/cli.mjs <command> [--studio <id|name>] [--timeout <ms>]
```

`--studio` is only needed when several places are open. Exit codes: 0 success, 1 failure, 2 wrong usage.

| Command | What it does |
| --- | --- |
| `studios` | Lists connected Studios as JSON. |
| `state` | Play mode and available datamodels. |
| `exec [--dm Edit\|Server\|Client] --file x.luau` | Runs Luau and prints what it returns. Also `--code "..."`, or `-` for stdin. `--dm` defaults to Edit; Server and Client need a playtest. |
| `play start` / `play stop` | Starts or stops a playtest. Returns once the mode has changed. |
| `console [--tail N] [--grep regex]` | Prints the Output log. `--grep` ignores case and applies before `--tail`. The log spans every playtest and place since Studio started. |
| `capture --out x.png [--camera x,y,z --look x,y,z]` | Saves a screenshot of the viewport and prints its path. |
| `key ...` / `mouse ...` | Sends input to the playtest. See below. |
| `navigate <x> <y> <z>` or `navigate <path> [--speed N]` | Walks the character somewhere. |
| `open <file.rbxl>` | Opens a place. Close the current one first. |
| `close [--discard]` | Closes the place. With unsaved changes, Studio asks whether to save and waits for an answer. `--discard` answers Don't Save. |
| `save` | Saves the place, like Ctrl+S. |
| `call <tool> [JSON \| @file \| -]` | Calls any Studio tool. `studio_id` is filled in. |
| `tools` | Lists the tools `call` can use. |
| `test-multiplayer --players N [--args JSON]` | Runs a server and N clients. See below. |
| `hold [--stop]` | Keeps the connection to Studio open. Other commands start this in the background by themselves. |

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
pixels in the viewport.

## Multiplayer tests

`test-multiplayer` returns only when a server script calls `game:GetService("StudioTestService"):EndTest(result)`, and
prints that result. The server can read `--args` with `GetTestArgs()`. While the test runs, the server and each client
are separate Studios in `studios`, so they can be driven with `--studio <id>`. Ending one by hand:

```
node tools/studio/cli.mjs exec --studio <server id> --dm Server --code 'game:GetService("StudioTestService"):EndTest("done")'
```

## Gotchas

- `exec` prints only the first value returned. A table with both list items and named keys loses the named keys.
- PowerShell treats a bare `@file` as splatting, so quote it: `'@args.json'`.
- `hold` keeps running the code it started with. After changing it, run `hold --stop`.
