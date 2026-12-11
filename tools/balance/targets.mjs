// What the game's pacing should be, for the persona that mines by hand.

import { clock } from "./format.mjs";

const MINUTE = 60;

/** When a layer opened, or undefined. */
const opened = (report, layer) => report.breakthroughs.find((breakthrough) => breakthrough.layer === layer)?.time;

/** The longest stretch with nothing affordable to build, among those starting at these times. */
function longestWait(report, from, to) {
	const waits = report.waits.filter((wait) => wait.start >= from && wait.start < to);
	return Math.max(0, ...waits.map((wait) => wait.finish - wait.start));
}

/** Cash a second while on a layer. */
function incomeOn(report, layer) {
	const on = report.layers.find((entry) => entry.layer === layer);
	return on && on.earned / (on.finish - on.start);
}

const number = (value) => String(Math.round(value));
const ratio = (value) => `${value.toFixed(2)}x`;

// `measure` gets the reports of the active and idle personas from the same seed.
const TARGETS = [
	{ name: "First sale", measure: (a) => a.firstSale, max: 30, show: clock },
	{ name: "First automatic sale", measure: (a) => a.firstAutoSale, max: 90, show: clock },
	{ name: "Purchases in the first 5:00", measure: (a) => a.purchases.filter((p) => p.time <= 300).length, min: 10, show: number },
	{ name: "Layer 2 opens", measure: (a) => opened(a, 2), min: 3.5 * MINUTE, max: 6 * MINUTE, show: clock },
	{ name: "Layer 3 opens", measure: (a) => opened(a, 3), min: 12 * MINUTE, max: 20 * MINUTE, show: clock },
	{ name: "Layer 3's last quest", measure: (a) => opened(a, 4), min: 28 * MINUTE, max: 45 * MINUTE, show: clock },
	{ name: "Longest wait before 15:00", measure: (a) => longestWait(a, 0, 15 * MINUTE), max: 45, show: clock },
	{ name: "Longest wait after 15:00", measure: (a) => longestWait(a, 15 * MINUTE, Infinity), max: 90, show: clock },
	...[1, 2, 3].map((layer) => ({
		name: `Income on layer ${layer}, next to idle`,
		measure: (a, idle) => incomeOn(a, layer) / incomeOn(idle, layer),
		min: 1.2,
		max: 2,
		show: ratio,
	})),
];

function wanted({ min, max, show }) {
	if (min === undefined) return `up to ${show(max)}`;
	if (max === undefined) return `at least ${show(min)}`;
	return `${show(min)} to ${show(max)}`;
}

/**
 * Measures every target. Variants, veins and gems are luck, and one lucky gem can buy everything there is, so a target
 * is met when the middle seed meets it. `pairs` has the active and idle reports of each seed.
 */
export function judge(pairs) {
	return TARGETS.map((target) => {
		// Something that never happened counts as taking forever.
		const values = pairs.map(([active, idle]) => target.measure(active, idle) ?? Infinity).sort((a, b) => a - b);
		const middle = values[Math.floor((values.length - 1) / 2)];
		const met = middle >= (target.min ?? -Infinity) && middle <= (target.max ?? Infinity);
		const show = (value) => (Number.isFinite(value) ? target.show(value) : "never");
		return {
			name: target.name,
			wanted: wanted(target),
			middle: show(middle),
			range: `${show(values[0])} to ${show(values.at(-1))}`,
			met,
		};
	});
}
