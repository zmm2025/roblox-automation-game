// What the game's pacing should be.

import { clock } from "./format.mjs";
import { firstDrill, gaps, gapsOn, layerOf, longestIdle, percentile, questTimes } from "./pace.mjs";

const MINUTE = 60;

/** The middle gap between purchases on each layer, in seconds. */
export const GAP_LIMITS = [20, 30, 45];

/** Nothing at all counts as taking forever. */
const longest = (seconds) => (seconds.length > 0 ? Math.max(...seconds) : Infinity);
const middle = (seconds) => percentile(seconds, 0.5) ?? Infinity;

const timeOn = (report, layer) => {
	const on = layerOf(report, layer);
	// Reaching the next layer, or the end, is what finishes one.
	const done = report.breakthroughs.some((breakthrough) => breakthrough.layer === layer + 1);
	return on && done ? on.finish - on.start : Infinity;
};

const incomeOn = (report, layer) => {
	const on = layerOf(report, layer);
	return on && on.earned / (on.finish - on.start);
};

const byHand = (report, layer) => {
	const on = layerOf(report, layer);
	return on && on.byHand / on.earned;
};

const questAt = (report, layer, number) =>
	report.quests.find((quest) => quest.layer === layer && quest.quest === number)?.time;

const number = (value) => String(Math.round(value));
const seconds = (value) => `${value < 10 ? value.toFixed(1) : Math.round(value)} s`;
const percent = (value) => `${Math.round(value * 100)}%`;
const ratio = (value) => `${value.toFixed(2)}x`;

/** A target for each layer. `limits` has each one's least and most. */
const perLayer = (name, limits, show, measure) =>
	limits.map(([min, max], i) => ({ name: `${name}, layer ${i + 1}`, min, max, show, measure: (games) => measure(games, i + 1) }));

// `measure` gets the reports of one seed's games: { active, idle, slow }. Luck decides a lot in one game, so the middle
// seed has to meet a target, or every seed if it has `always`.
const TARGETS = [
	{ name: "First sale", measure: ({ active }) => active.firstSale, max: 30, show: clock },
	{ name: "First automatic sale", measure: ({ active }) => active.firstAutoSale, max: 90, show: clock },
	{ name: "First three quests", measure: ({ active }) => questAt(active, 1, 3), max: 90, show: clock, always: true },
	{
		name: "Purchases in the first 5:00",
		measure: ({ active }) => active.purchases.filter(({ time }) => time <= 5 * MINUTE).length,
		min: 10,
		show: number,
	},
	...perLayer(
		"Time",
		[[3 * MINUTE, 5 * MINUTE], [8 * MINUTE, 12 * MINUTE], [15 * MINUTE, 22 * MINUTE]],
		clock,
		({ active }, layer) => timeOn(active, layer),
	),
	...perLayer("Middle gap between purchases", GAP_LIMITS.map((max) => [0, max]), seconds, ({ active }, layer) =>
		middle(gapsOn(active, layer)),
	),
	...perLayer("90th percentile gap", [[0, 60], [0, 90], [0, 120]], seconds, ({ active }, layer) =>
		percentile(gapsOn(active, layer), 0.9) ?? Infinity,
	),
	{
		name: "Longest gap",
		measure: ({ active }) => longest(gaps(active).map((gap) => gap.seconds)),
		max: 150,
		show: seconds,
		always: true,
	},
	{
		name: "Longest gap, idle",
		measure: ({ idle }) => longest(gaps(idle).map((gap) => gap.seconds)),
		max: 240,
		show: seconds,
		always: true,
	},
	{
		name: "Longest with nothing left to buy, anybody",
		measure: (games) => Math.max(...Object.values(games).map(longestIdle)),
		max: 20,
		show: seconds,
		always: true,
	},
	...perLayer("Middle time a quest takes", [[0, 60], [0, 100], [0, 150]], seconds, ({ active }, layer) =>
		middle(questTimes(active, layer)),
	),
	...[2, 3].map((layer) => ({
		name: `First Drill on layer ${layer}, from arriving`,
		measure: ({ active }) => firstDrill(active, layer),
		max: 20,
		show: seconds,
		always: true,
	})),
	...perLayer("Cash mined by hand", [[0.25, 0.6], [0.15, 0.4], [0.1, 0.3]], percent, ({ active }, layer) =>
		byHand(active, layer),
	),
	...perLayer("Idle's time next to active's", [[undefined, 1.6], [undefined, 1.6], [undefined, 1.6]], ratio, ({ active, idle }, layer) =>
		timeOn(idle, layer) / timeOn(active, layer),
	),
	...perLayer("Income next to idle's", [[1.2], [1.2], [1.2]], ratio, ({ active, idle }, layer) =>
		incomeOn(active, layer) / incomeOn(idle, layer),
	),
];

function wanted({ min, max, show }) {
	if (!min) return `up to ${show(max)}`;
	if (max === undefined) return `at least ${show(min)}`;
	return `${show(min)} to ${show(max)}`;
}

/** Measures every target. `games` has the reports of each seed: { active, idle, slow }. */
export function judge(games) {
	return TARGETS.map((target) => {
		// Something that never happened counts as taking forever.
		const values = games.map((each) => target.measure(each) ?? Infinity).sort((a, b) => a - b);
		const fits = (value) => value >= (target.min ?? -Infinity) && value <= (target.max ?? Infinity);
		const value = values[Math.floor((values.length - 1) / 2)];
		const show = (each) => (Number.isFinite(each) ? target.show(each) : "never");
		return {
			name: target.name,
			wanted: wanted(target) + (target.always ? ", always" : ""),
			middle: show(value),
			range: `${show(values[0])} to ${show(values.at(-1))}`,
			met: target.always ? values.every(fits) : fits(value),
		};
	});
}
