// Plays the game with a simulated player, to see how well it is paced.
//
//   node scripts/balance.mjs [--seed 1]
//   node scripts/balance.mjs check [--seeds 5]
//   node scripts/balance.mjs coverage [--seeds 5]
//   node scripts/balance.mjs layouts [--seed 1]
//   node scripts/balance.mjs compare --with <folder> [--seeds 5]
//
// The first prints when everything happened for each persona, and puts reports and charts in build/balance. `check`
// fails if the pacing misses a target in tools/balance/targets.mjs. To keep it quick, only the first seeds play the
// whole game, and the rest stop after layer 3. It also lists what is in the game that no player ever uses, and
// `coverage` lists everything there is and how often each does. `layouts` draws the factories that the player ends up
// with. `compare` draws this version next to the reports in a folder, such as a copy of an earlier version's
// build/balance. The plans it follows are in tools/balance/plans.luau.
//
// The active and casual players go for Hyper Veins and Rush Quests and mine event meteors, and the active one goes up
// for the Giant Geode; tools/balance/settings.luau says how much of each. The one who only builds does none of it. Each
// plays alone, so a real player with friends earns a little more.

import { existsSync } from "node:fs";
import path from "node:path";

import { chart, tables } from "../tools/balance/charts.mjs";
import { cashChart, gapChart, goalChart, layerChart, questChart, shareChart } from "../tools/balance/compare.mjs";
import { table } from "../tools/balance/format.mjs";
import { rasterise, save } from "../tools/balance/image.mjs";
import * as report from "../tools/balance/report.mjs";
import { FOLDER, PERSONAS, load, playAll } from "../tools/balance/run.mjs";
import { GAP_LIMITS, GOAL_LIMITS, LAYER_LIMITS, SHORT_LAYERS, judge } from "../tools/balance/targets.mjs";
import { ScriptError, main } from "./lib.mjs";

const USAGE = "usage: node scripts/balance.mjs [check | coverage | layouts | compare --with FOLDER] [--seed N] [--seeds N]";
const SEEDS = 5;
/** How many of the seeds play the whole game. */
const WHOLE = 2;

function print({ title, heads, rows, words }) {
	console.log(`\n${title}\n`);
	console.log(table(heads, rows, words));
}

/** Stops if a plan did something the rules don't allow. */
function mustBeClean(reports) {
	const errors = reports.flatMap(({ persona, seed, errors }) => errors.map((error) => `${persona}, seed ${seed}: ${error}`));
	if (errors.length > 0) throw new ScriptError(`The plans have mistakes:\n${errors.join("\n")}`);
}

/** Plays every persona on each seed: the whole game on the first few, and the first layers on the rest. */
async function measure(seeds) {
	const numbers = Array.from({ length: seeds }, (_, i) => i + 1);
	const options = (seed) => (seed <= WHOLE ? {} : { lastLayer: SHORT_LAYERS });
	// The whole games take longest, so they start first.
	const reports = await playAll(numbers.flatMap((seed) => PERSONAS.map((persona) => [persona, seed, options(seed)])));
	mustBeClean(reports);
	const games = numbers.map((seed) => ({
		...Object.fromEntries(reports.filter((each) => each.seed === seed).map((each) => [each.persona, each])),
		whole: seed <= WHOLE,
	}));
	return { judged: judge(games), games, reports };
}

async function show(seed) {
	const reports = await playAll(PERSONAS.map((persona) => [persona, seed]));
	const { judged } = await measure(SEEDS);
	const timeline = report.timeline(reports);
	const layers = report.layers(reports);
	const pace = report.pace(reports);
	const results = report.results(judged);
	const claims = report.claims(reports[0]);
	const earlier = report.earlier(reports);
	const opening = report.opening(reports.filter(({ persona }) => persona !== "idle"));
	for (const each of [timeline, layers, pace, opening, claims, earlier, ...reports.map(report.waits), results]) print(each);
	console.log("");
	for (const each of reports) await save(path.join(FOLDER, `${each.persona}.svg`), chart(each));
	// Most of the game comes after layer 3.
	const deep = reports.find(({ persona, layers }) => persona === "active" && layers.some(({ layer }) => layer === 4));
	if (deep) await save(path.join(FOLDER, "active-deep.svg"), chart(deep, 4));
	await save(path.join(FOLDER, "tables.svg"), tables([timeline, layers, pace, results]));
	mustBeClean(reports);
}

/** The reports of an earlier version, for as many of the seeds as it has. One it may not have had is left out. */
function saved(folder, persona, seeds, { optional = false } = {}) {
	const files = Array.from({ length: seeds }, (_, i) => path.join(folder, `${persona}-${i + 1}.json`)).filter(existsSync);
	if (files.length === 0 && !optional) throw new ScriptError(`There are no reports for ${persona} in ${folder}`);
	return files.map(load);
}

async function compare(folder, seeds) {
	const { games: all } = await measure(seeds);
	const games = all.filter(({ whole }) => whole);
	seeds = games.length;
	const versions = [
		{
			name: "Before",
			reports: saved(folder, "active", seeds),
			casual: saved(folder, "casual", seeds, { optional: true }),
			idle: saved(folder, "idle", seeds),
		},
		{
			name: "After",
			reports: games.map(({ active }) => active),
			casual: games.map(({ casual }) => casual),
			idle: games.map(({ idle }) => idle),
		},
	];
	await save(path.join(FOLDER, "gaps.svg"), gapChart(versions, GAP_LIMITS));
	await save(path.join(FOLDER, "layers.svg"), layerChart(versions, LAYER_LIMITS));
	await save(path.join(FOLDER, "shares.svg"), shareChart(versions));
	await save(path.join(FOLDER, "cash.svg"), cashChart(versions));
	await save(path.join(FOLDER, "quests.svg"), questChart(versions));
	if (versions.every(({ casual }) => casual.length > 0)) {
		await save(path.join(FOLDER, "goals.svg"), goalChart(versions, GOAL_LIMITS));
	}
}

await main(async () => {
	const args = process.argv.slice(2);
	const command = args[0]?.startsWith("--") ? undefined : args.shift();
	const options = { seed: 1, seeds: SEEDS };
	let folder;
	for (let i = 0; i < args.length; i += 2) {
		const name = args[i].replace(/^--/, "");
		if (name === "with" && args[i + 1]) {
			folder = args[i + 1];
			continue;
		}
		if (!Object.hasOwn(options, name) || !/^[1-9]\d*$/.test(args[i + 1] ?? "")) throw new ScriptError(USAGE);
		options[name] = Number(args[i + 1]);
	}

	if (command === undefined) {
		await show(options.seed);
	} else if (command === "check") {
		const { judged, reports } = await measure(options.seeds);
		print(report.unused(reports));
		print(report.results(judged));
		const missed = judged.filter(({ met }) => !met).map(({ name }) => name);
		if (missed.length > 0) throw new ScriptError(`Missed: ${missed.join(", ")}`);
	} else if (command === "coverage") {
		const { reports } = await measure(options.seeds);
		print(report.coverage(reports));
		print(report.unused(reports));
	} else if (command === "layouts") {
		await playAll([["active", options.seed, { layouts: true }]]);
		for (const floor of [1, 2, 3, 4, 5, 6]) {
			console.log(`Wrote ${await rasterise(path.join(FOLDER, `active-${options.seed}-floor${floor}.svg`))}`);
		}
	} else if (command === "compare" && folder) {
		await compare(folder, options.seeds);
	} else {
		throw new ScriptError(USAGE);
	}
});
