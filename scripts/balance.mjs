// Plays the game with a simulated player, to see how well it is paced.
//
//   node scripts/balance.mjs [--seed 1]
//   node scripts/balance.mjs check [--seeds 5]
//   node scripts/balance.mjs layouts [--seed 1]
//
// The first prints when everything happened for each persona, and puts reports and charts in build/balance. `check`
// fails if the pacing misses a target in tools/balance/targets.mjs. `layouts` draws the factories that the player
// ends up with. The plans it follows are in tools/balance/plans.luau.

import path from "node:path";

import { chart, tables } from "../tools/balance/charts.mjs";
import { table } from "../tools/balance/format.mjs";
import { rasterise, save } from "../tools/balance/image.mjs";
import * as report from "../tools/balance/report.mjs";
import { FOLDER, PERSONAS, playAll } from "../tools/balance/run.mjs";
import { judge } from "../tools/balance/targets.mjs";
import { ScriptError, main } from "./lib.mjs";

const USAGE = "usage: node scripts/balance.mjs [check | layouts] [--seed N] [--seeds N]";
const SEEDS = 5;

function print({ title, heads, rows }) {
	console.log(`\n${title}\n`);
	console.log(table(heads, rows));
}

/** Stops if a plan did something the rules don't allow. */
function mustBeClean(reports) {
	const errors = reports.flatMap(({ persona, seed, errors }) => errors.map((error) => `${persona}, seed ${seed}: ${error}`));
	if (errors.length > 0) throw new ScriptError(`The plans have mistakes:\n${errors.join("\n")}`);
}

/** Plays both personas that the targets are about, on each seed. */
async function measure(seeds) {
	const numbers = Array.from({ length: seeds }, (_, i) => i + 1);
	const reports = await playAll(numbers.flatMap((seed) => [["active", seed], ["idle", seed]]));
	mustBeClean(reports);
	return judge(numbers.map((_, i) => [reports[2 * i], reports[2 * i + 1]]));
}

async function show(seed) {
	const reports = await playAll(PERSONAS.map((persona) => [persona, seed]));
	const judged = await measure(SEEDS);
	const timeline = report.timeline(reports);
	const layers = report.layers(reports);
	const results = report.results(judged);
	for (const each of [timeline, layers, ...reports.map(report.waits), results]) print(each);
	console.log("");
	for (const each of reports) await save(path.join(FOLDER, `${each.persona}.svg`), chart(each));
	await save(path.join(FOLDER, "tables.svg"), tables([timeline, layers, results]));
	mustBeClean(reports);
}

await main(async () => {
	const args = process.argv.slice(2);
	const command = args[0]?.startsWith("--") ? undefined : args.shift();
	const options = { seed: 1, seeds: SEEDS };
	for (let i = 0; i < args.length; i += 2) {
		const name = args[i].replace(/^--/, "");
		if (!Object.hasOwn(options, name) || !/^[1-9]\d*$/.test(args[i + 1] ?? "")) throw new ScriptError(USAGE);
		options[name] = Number(args[i + 1]);
	}

	if (command === undefined) {
		await show(options.seed);
	} else if (command === "check") {
		const judged = await measure(options.seeds);
		print(report.results(judged));
		const missed = judged.filter(({ met }) => !met).map(({ name }) => name);
		if (missed.length > 0) throw new ScriptError(`Missed: ${missed.join(", ")}`);
	} else if (command === "layouts") {
		await playAll([["active", options.seed, { layouts: true }]]);
		for (const floor of [1, 2, 3]) {
			console.log(`Wrote ${await rasterise(path.join(FOLDER, `active-${options.seed}-floor${floor}.svg`))}`);
		}
	} else {
		throw new ScriptError(USAGE);
	}
});
