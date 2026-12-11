// Turns reports into tables: { title, heads, rows }.

import { cash, clock } from "./format.mjs";
import { gapsOn, layerOf, percentile, questTimes, withChoice } from "./pace.mjs";

const NAMES = {
	sunstone_ore: "Sunstone", sunstone_bar: "Sun Bars", sporeglass_ore: "Glowspore", glowglass: "Glowglass",
	gem: "gems", prism_ore: "Prism Ore", prism_lens: "Prism Lenses", sun_prism: "Solar Crowns", glow_lantern: "Prism Lanterns",
};

/** When things happened, for each persona. */
export function timeline(reports) {
	const when = (pick) => reports.map((report) => clock(pick(report)));
	const rows = [
		["First sale", ...when((r) => r.firstSale)],
		["First automatic sale", ...when((r) => r.firstAutoSale)],
	];
	for (const { layer, quest, goal, count } of reports[0].quests) {
		const unlocks = reports[0].unlocks.filter((u) => u.time === reports[0].quests.find((q) => q.layer === layer && q.quest === quest).time);
		const gives = unlocks.map((unlock) => unlock.what.replace("_", " ")).join(", ");
		rows.push([
			`${layer}.${quest}  Sell ${count} ${NAMES[goal] ?? goal} > ${gives}`,
			...when((r) => r.quests.find((q) => q.layer === layer && q.quest === quest)?.time),
		]);
	}
	rows.push(["Cash earned in all", ...reports.map((report) => cash(report.lifetime))]);
	rows.push(["Purchases", ...reports.map((report) => report.purchases.length)]);
	return { title: "Timeline", heads: ["", ...reports.map((report) => report.persona)], rows };
}

/** How each layer went: waiting, mining, and what became of the ore. */
export function layers(reports) {
	const rows = [];
	for (const report of reports) {
		for (const layer of report.layers) {
			const waits = report.waits.filter((wait) => wait.layer === layer.layer && wait.finish - wait.start > 20);
			const lengths = waits.map((wait) => wait.finish - wait.start);
			const sum = (list) => list.reduce((total, value) => total + value, 0);
			rows.push([
				`${report.persona}, layer ${layer.layer}`,
				clock(layer.finish - layer.start),
				cash(layer.earned),
				`${cash(layer.earned / (layer.finish - layer.start))}/s`,
				`${Math.round((100 * layer.byHand) / layer.earned)}%`,
				waits.length,
				clock(sum(lengths)),
				clock(Math.max(0, ...lengths)),
				cash(sum(waits.map((wait) => wait.couldMine))),
				`${Math.round(100 * (1 - layer.soldRaw / layer.dug))}%`,
				layer.passed,
			]);
		}
	}
	return {
		title: "Layers",
		heads: ["", "time", "earned", "income", "by hand", "waits >20 s", "waiting", "longest", "could mine", "processed", "passed"],
		rows,
	};
}

const span = (seconds) => (seconds === undefined ? "" : seconds < 10 ? `${seconds.toFixed(1)} s` : `${Math.round(seconds)} s`);

/** How often there was something to buy, and what there was to choose from. */
export function pace(reports) {
	const rows = reports.flatMap((report) =>
		report.layers.map(({ layer }) => {
			const { start, finish } = layerOf(report, layer);
			const gaps = gapsOn(report, layer);
			const paybacks = report.paybacks.filter(({ time }) => time >= start && time < finish).map(({ seconds }) => seconds);
			return [
				`${report.persona}, layer ${layer}`,
				report.purchases.filter(({ time }) => time >= start && time < finish).length,
				span(percentile(gaps, 0.5)),
				span(percentile(gaps, 0.9)),
				span(Math.max(...gaps)),
				span(percentile(questTimes(report, layer), 0.5)),
				`${Math.round(100 * withChoice(report, 2, layer))}%`,
				paybacks.length > 0 ? `${span(Math.min(...paybacks))} to ${span(Math.max(...paybacks))}` : "",
			];
		}),
	);
	return {
		title: "Pace",
		heads: ["", "purchases", "middle gap", "90th", "longest", "middle quest", "2+ choices", "Core Boost pays back in"],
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

export function results(judged) {
	return {
		title: "Targets",
		heads: ["", "wanted", "middle seed", "all seeds", ""],
		rows: judged.map(({ name, wanted, middle, range, met }) => [name, wanted, middle, range, met ? "met" : "MISSED"]),
	};
}
