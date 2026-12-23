// Turns the factory from tools/perf/factory into a server script for a Studio playtest: it opens every layer for the
// first player, puts the factory on their plot and starts an event. It returns how many buildings did not fit, which
// should be 0. tools/perf/measure.luau moves the character to the floor it measures.
//   node tools/perf/args.mjs <factory.json> <out.luau>
import { readFileSync, writeFileSync } from "node:fs";

const [input, output] = process.argv.slice(2);
const buildings = JSON.parse(readFileSync(input, "utf8"));
const rows = buildings.map((b) => {
	const fields = Object.entries(b).map(([key, value]) => `${key} = ${JSON.stringify(value)}`);
	return `\t{ ${fields.join(", ")} },`;
});
writeFileSync(
	output,
	`-- Made by tools/perf/args.mjs.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local debug = ServerStorage:WaitForChild("PlayDebug")
local player = Players:GetPlayers()[1]
local factory = {
${rows.join("\n")}
}
-- Layers 5 and 6 open only after a Recore, once layer 4 is done. Asking for layer 5 before that finishes layer 4's quests
-- and stops there.
debug:Invoke("layer", player, 5)
local recored = debug:Invoke("recore", player)
task.wait(3)
local opened = debug:Invoke("layer", player, 6)
task.wait(3)
-- 50 at a time, so Studio keeps answering while it builds.
local left = 0
for first = 1, #factory, 50 do
	left += debug:Invoke("place", player, table.move(factory, first, math.min(first + 49, #factory), 1, {}))
	task.wait()
end
debug:Invoke("event", player, "meteorShower")
-- "place" answers with how many it could not place, which should come to 0.
return string.format("recored=%s opened=%s left=%d placed=%d", tostring(recored), tostring(opened), left, #factory)
`,
);
