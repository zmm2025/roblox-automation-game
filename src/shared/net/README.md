# Messages

Every message between the server and the clients is in [network.blink](network.blink).
[Blink](https://1axen.github.io/blink/) turns it into code that packs each one into a few bytes and checks what arrives.

| In the place | Built from | Used by |
| --- | --- | --- |
| `ServerScriptService.Net` | `build/net/Server.luau` | `src/server/sim`, `src/server/play` |
| `ReplicatedStorage.Net` | `build/net/Client.luau` | `src/client/sim`, `src/client/play`, the shop |

The generated code isn't committed. The scripts that build, test and check the place make it first. After changing
`network.blink`, run any of them to see the new messages in your editor.

```lua
Net.PlotHash.fire(player, { plot = 1, tick = 50, hash = hash })  -- on the server
Net.PlotHash.on(function(message) ... end)                       -- on a client
```

- **`Wire.luau`** turns the simulation's commands and layouts into what is sent, and back. Buildings, items and variants
  go as numbers: their places in the content tables. The server and its clients always have the same tables, so nothing
  may save these numbers.
- **`SyncConfig.luau`** has the timings and limits.
