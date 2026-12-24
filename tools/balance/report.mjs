// Turns reports into tables: { title, heads, rows }.

import { cash, clock } from "./format.mjs";
import { gapsOn, goalTimes, layerOf, openingClaims, openingLongest, percentile, withChoice } from "./pace.mjs";

const NAMES = {
	sunstone_ore: "Sunstone", sunstone_bar: "Sun Bars", sporeglass_ore: "Glowspore", glowglass: "Glowglass",
	gem: "gems", prism_ore: "Prism Ore", prism_lens: "Prism Crystals", sun_prism: "Solar Crowns", glow_lantern: "Prism Lanterns",
	ember_ore: "Emberstone", ember_ingot: "Ember Ingots", heat_engine: "Blaze Engines", voltite_ore: "Voltite",
	bolt_crystal: "Bolt Crystals", volt_coil: "Volt Coils", storm_battery: "Storm Batteries", stardust: "Stardust",
	starsteel: "Starsteel", pocket_star: "Pocket Stars",
};

/** What a quest asked for, in a table. */
const goalName = (goal, count) =>
	goal.startsWith("have ") ? `Have ${count} ${goal.slice(5)}` : `Sell ${count} ${NAMES[goal] ?? goal}`;

/** A layer's name in a table: the second time round says so. */
const nameOf = ({ layer, run }) => (run > 1 && layer <= 4 ? `layer ${layer} again` : `layer ${layer}`);

/** When things happened, for each persona. */
export function timeline(reports) {
	const when = (pick) => reports.map((report) => clock(pick(report)));
	const rows = [
		["First sale", ...when((r) => r.firstSale)],
		["First automatic sale", ...when((r) => r.firstAutoSale)],
	];
	for (const { run, layer, quest, part, last, time, goal, count } of reports[0].quests) {
		// The layers done again after a Recore only say when they were reached.
		if (run > 1 && layer <= 4) continue;
		const unlocks = last ? reports[0].unlocks.filter((unlock) => unlock.time === time) : [];
		const gives = unlocks.map((unlock) => unlock.what.replaceAll("_", " ")).join(", ");
		rows.push([
			`${layer}.${quest}  ${goalName(goal, count)}${gives && ` > ${gives}`}`,
			...when((r) => r.quests.find((q) => q.run === run && q.layer === layer && q.quest === quest && q.part === part)?.time),
		]);
		if (last && gives.includes("recore")) {
			rows.push(["Recore", ...when((r) => r.recores[0]?.time)]);
			for (const again of [2, 3, 4]) {
				rows.push([`Layer ${again} again`, ...when((r) => layerOf(r, again, 2)?.start)]);
			}
		}
	}
	rows.push(["Cash earned in all", ...reports.map((report) => cash(report.lifetime))]);
	rows.push(["Purchases", ...reports.map((report) => report.purchases.length)]);
	return { title: "Timeline", heads: ["", ...reports.map((report) => report.persona)], rows };
}

/** The quests of the first time through, each with how long it took. */
const firstQuests = (report) =>
	report.quests
		.filter((quest) => quest.run === 1 || quest.layer > 4)
		.map((quest, i, all) => ({ ...quest, took: quest.time - (all[i - 1]?.time ?? 0) }));

/** Cash in hand at each claim, next to the dearest thing worth buying then. */
export function claims(report) {
	const rows = firstQuests(report).map(({ layer, quest, goal, count, cash: inHand, dearest, dearestWhat }) => [
		`${layer}.${quest}  ${goalName(goal, count)}`,
		cash(inHand ?? 0),
		cash(dearest ?? 0),
		dearest ? `${((inHand ?? 0) / dearest).toFixed(1)}x` : "-",
		dearestWhat ?? "",
	]);
	return {
		title: `Cash at each claim, ${report.persona}`,
		heads: ["", "cash", "dearest", "cash / dearest", "dearest is"],
		rows,
	};
}

/** Goals for what an earlier layer makes: how long the factory as the player left it would take, and how long it took. */
export function earlier(reports) {
	const rows = [];
	for (const report of reports) {
		for (const { layer, quest, goal, count, leftRate, took } of firstQuests(report)) {
			if (leftRate === undefined) continue;
			rows.push([
				`${report.persona}, ${layer}.${quest}  ${goalName(goal, count)}`,
				`${(leftRate * 60).toFixed(0)}/min`,
				leftRate > 0 ? clock(count / leftRate) : "never",
				clock(took),
			]);
		}
	}
	return {
		title: "Earlier-floor goals",
		heads: ["", "made when left", "as left", "took"],
		rows,
	};
}

/** How each layer went: waiting, mining, and what became of the ore. */
export function layers(reports) {
	const rows = [];
	for (const report of reports) {
		for (const layer of report.layers) {
			const waits = report.waits.filter(
				(wait) => wait.start >= layer.start && wait.start < layer.finish && wait.finish - wait.start > 20,
			);
			const lengths = waits.map((wait) => wait.finish - wait.start);
			const sum = (list) => list.reduce((total, value) => total + value, 0);
			rows.push([
				`${report.persona}, ${nameOf(layer)}`,
				clock(layer.finish - layer.start),
				cash(layer.earned),
				`${cash(layer.earned / (layer.finish - layer.start))}/s`,
				`${Math.round((100 * layer.byHand) / layer.earned)}%`,
				waits.length,
				clock(sum(lengths)),
				clock(Math.max(0, ...lengths)),
				cash(sum(waits.map((wait) => wait.couldMine))),
				`${Math.round(100 * (1 - layer.soldRaw / layer.dug))}%`,
			]);
		}
	}
	return {
		title: "Layers",
		heads: ["", "time", "earned", "income", "by hand", "waits >20 s", "waiting", "longest", "could mine", "processed"],
		rows,
	};
}

const span = (seconds) => (seconds === undefined ? "" : seconds < 10 ? `${seconds.toFixed(1)} s` : `${Math.round(seconds)} s`);

/** How often there was something to buy, and what there was to choose from. */
export function pace(reports) {
	const rows = reports.flatMap((report) =>
		report.layers.map((on) => {
			const { layer, run, start, finish } = on;
			const gaps = gapsOn(report, layer, run);
			const paybacks = report.paybacks.filter(({ time }) => time >= start && time < finish).map(({ seconds }) => seconds);
			return [
				`${report.persona}, ${nameOf(on)}`,
				report.purchases.filter(({ time }) => time >= start && time < finish).length,
				span(percentile(gaps, 0.5)),
				span(percentile(gaps, 0.9)),
				span(Math.max(...gaps)),
				span(percentile(goalTimes(report, layer, run), 0.5)),
				`${Math.round(100 * withChoice(report, 2, layer, run))}%`,
				paybacks.length > 0 ? `${span(Math.min(...paybacks))} to ${span(Math.max(...paybacks))}` : "",
			];
		}),
	);
	return {
		title: "Pace",
		heads: ["", "purchases", "middle gap", "90th", "longest", "middle goal", "2+ choices", "Core Boost pays back in"],
		rows,
	};
}

/** The longest waits, and what they were for. */
export function waits(report) {
	const rows = report.waits
		.filter((wait) => wait.finish - wait.start > 20)
		.map((wait) => [
			wait.saving ?? "(nothing left to build)",
			wait.layer,
			clock(wait.start),
			clock(wait.finish - wait.start),
			cash(wait.mined),
			cash(wait.couldMine),
		]);
	return { title: `Waits: ${report.persona}`, heads: ["saving for", "layer", "start", "length", "mined", "could mine"], rows };
}

/** What a new player waits through in the first minutes: every gap between claims, and how much of it is empty. */
export function opening(reports) {
	const rows = [];
	for (const report of reports) {
		for (const { quest, start, seconds, broke, watching, both } of openingClaims(report)) {
			const name = `${report.persona}, ${quest.layer}.${quest.quest}  ${goalName(quest.goal, quest.count)}`;
			rows.push([name, clock(start), clock(quest.time), ...[seconds, broke, watching, both].map(span)]);
		}
		const { broke, watching, both } = openingLongest(report);
		rows.push([`${report.persona}, longest in the first 15:00`, "", "", "", ...[broke, watching, both].map(span)]);
	}
	return {
		title: "The opening",
		heads: ["", "from", "claimed", "gap", "nothing affordable", "card only counts", "both"],
		rows,
	};
}

/** Adds up what every player used, over many reports: { key, group, why, active, casual, idle }. */
export function used(reports) {
	const all = new Map();
	for (const { persona, uses } of reports) {
		for (const { key, group, why, count } of uses) {
			const use = all.get(key) ?? { key, group, why, active: 0, casual: 0, idle: 0 };
			use[persona] += count;
			all.set(key, use);
		}
	}
	return [...all.values()];
}

const never = ({ active, casual, idle }) => active + casual + idle === 0;

/** Everything there is to use in the game, and how often each player did. */
export function coverage(reports) {
	return {
		title: "What the players use",
		heads: ["", "of", "active", "casual", "idle", ""],
		rows: used(reports).map((use) => [
			use.key,
			use.group,
			use.active,
			use.casual,
			use.idle,
			never(use) ? "NEVER" : "",
		]),
	};
}

/** What none of the players ever used, with the reason why if there is one: anything new has none. */
export function unused(reports) {
	return {
		title: "What no player ever uses",
		heads: ["", "of", "why"],
		words: true,
		rows: used(reports)
			.filter(never)
			.sort((a, b) => Number(Boolean(a.why)) - Number(Boolean(b.why)))
			.map(({ key, group, why }) => [key, group, why ?? "NO REASON GIVEN: teach a plan to use it, or say why in uses.luau"]),
	};
}

export function results(judged) {
	return {
		title: "Targets",
		heads: ["", "wanted", "middle seed", "all seeds", ""],
		rows: judged.map(({ name, wanted, middle, range, met }) => [name, wanted, middle, range, met ? "met" : "MISSED"]),
	};
}
