// Turns the factory from tools/perf/factory into a server script for a Studio playtest: it opens every layer for the
// first player, puts the factory on their plot, starts an event, and moves them to a floor.
//   node tools/perf/args.mjs <factory.json> <out.luau> [floor]
import { readFileSync, writeFileSync } from "node:fs";

const [input, output, floor = "2"] = process.argv.slice(2);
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
local opened = debug:Invoke("layer", player, 6)
local left = debug:Invoke("place", player, factory)
debug:Invoke("event", player, "meteorShower")
return { opened = opened, left = #left, placed = #factory, floor = ${Number(floor)} }
`,
);
