# Measuring the client

What drawing a full factory costs the client each frame, measured in a Studio playtest.

1. `lune run tools/perf/factory build/perf/factory.json` writes the factory the simulated player ends the game with:
   about 140 buildings on each of the six floors.
2. `node tools/perf/args.mjs build/perf/factory.json build/perf/place.luau` turns it into a server script that opens
   every layer, places it and starts an event. It returns how many buildings did not fit, which should be 0.
3. In Edit mode, set `FrameProbe` and `FactoryQuality = 3` on `workspace`, then `play start`.
4. Run the server script with `exec --dm Server --file build/perf/place.luau`, wait a minute for the belts to fill, then
   `exec --dm Client --file tools/perf/measure.luau` for each view (see the top of that file). The `floor` view moves
   the character to the floor in `workspace.PerfFloor` (2 by default, the floor with the most buildings).

`FrameProbe` (`src/client/FrameProbe.luau`) times every per-frame loop of the client by name. It does nothing unless
the attribute is set before the playtest starts, and nothing outside Studio.
