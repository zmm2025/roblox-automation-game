# Measuring the client

What drawing a full factory costs the client each frame, measured in a Studio playtest.

1. `lune run tools/perf/factory build/perf/factory.json` writes the factory the simulated player ends the game with:
   about 140 buildings on each of the six floors.
2. `node tools/perf/args.mjs build/perf/factory.json build/perf/place.luau` turns it into a server script that opens
   every layer, places it and starts an event. It returns how many buildings did not fit, which should be 0.
3. In Edit mode, set `FrameProbe` and `FactoryQuality = 3` on `workspace`, then `play start`.
4. Run the server script with `exec --dm Server --file build/perf/place.luau`, wait a minute for the belts to fill, then
   `exec --dm Client --file tools/perf/measure.luau`. The views it measures are in `workspace.PerfViews`, such as
   `hover2,walk2,floor5`: the name, then the floor (see the top of that file). For `hover`, move the mouse to the middle
   of the screen first.

`FrameProbe` (`src/client/FrameProbe.luau`) times every per-frame loop of the client by name. It does nothing unless
the attribute is set before the playtest starts, and nothing outside Studio.

## Before and after in one turn

`bash tools/perf/before-after.sh <owner> <before commit> <after commit>` does all of the above for two commits back to
back, in one Studio turn of about ten minutes, so both are measured under the same load. It also measures the floors with
the HUD laid out for a 667 x 375 phone (the 3D view stays the size of the window) and captures a hover card and the
floors. `PERF_VIEWS`, `PERF_PHONE_VIEWS` and `PERF_SHOTS` choose which.

Then `node tools/perf/report.mjs` makes the tables and `node tools/perf/chart.mjs` the chart, given the systems the change
touched. The chart divides the after run by how much slower the systems the change did not touch got, so the bars compare
at the same load; on a quiet PC that factor should be close to 1.
