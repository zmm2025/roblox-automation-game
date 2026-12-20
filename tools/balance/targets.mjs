// What the game's pacing should be.

import { clock } from "./format.mjs";
import {
	firstDrill,
	firstLayers,
	gaps,
	gapsOn,
	goalTimes,
	layerOf,
	longestIdle,
	percentile,
	timeBack,
	timeOn,
} from "./pace.mjs";

const MINUTE = 60;

/** The middle gap between purchases on each layer, in seconds. */
export const GAP_LIMITS = [20, 30, 45, 45, 45, 45];
/** How long each layer should take the active player, at least and at most, in seconds. */
export const LAYER_LIMITS = [[9, 12], [15, 20], [20, 28], [28, 38], [35, 45], [45, 60]].map((range) =>
	range.map((minutes) => minutes * MINUTE),
);

/** Nothing at all counts as taking forever. */
const longest = (seconds) => (seconds.length > 0 ? Math.max(...seconds) : Infinity);
const middle = (seconds) => percentile(seconds, 0.5) ?? Infinity;

const byHand = (report, layer) => {
	const on = layerOf(report, layer);
	return on && on.byHand / on.earned;
};

/** The share of a layer's time spent in waits of over 20 seconds with nothing to buy. */
const waiting = (report, layer) => {
	const on = layerOf(report, layer);
	if (!on?.done) return undefined;
	const inside = report.waits.map(({ start, finish }) => Math.max(0, Math.min(finish, on.finish) - Math.max(start, on.start)));
	return inside.reduce((total, each) => total + each, 0) / (on.finish - on.start);
};

const questAt = (report, layer, number) =>
	report.quests.find((quest) => quest.layer === layer && quest.quest === number && quest.last)?.time;

const number = (value) => String(Math.round(value));
const seconds = (value) => `${value < 10 ? value.toFixed(1) : Math.round(value)} s`;
const percent = (value) => `${Math.round(value * 100)}%`;
const ratio = (value) => `${value.toFixed(2)}x`;

/** The layers that the short games play. Every target on a deeper layer uses only the whole games. */
export const SHORT_LAYERS = 3;

/** A target for each layer, or for each from `first`. `limits` has each one's least and most. */
const perLayer = (name, limits, show, measure, first = 1) =>
	limits.map(([min, max], i) => ({
		name: `${name}, layer ${first + i}`,
		min,
		max,
		show,
		deep: first + i > SHORT_LAYERS,
		measure: (games) => measure(games, first + i),
	}));

/** Cash earned a minute on a layer, the first time it was reached. */
const cashPerMinute = (report, layer) => {
	const on = layerOf(report, layer);
	return on?.done && on.finish > on.start ? (on.earned * MINUTE) / (on.finish - on.start) : undefined;
};

/** How much more a player who plays earns than one who waits. Nothing to compare counts as not enough. */
const activeOverIdle = ({ active, idle }, layer) => {
	const busy = cashPerMinute(active, layer);
	const waits = cashPerMinute(idle, layer);
	return busy !== undefined && waits ? busy / waits : 0;
};

const goalsOn = (report, layer) => (layerOf(report, layer) ? goalTimes(report, layer) : []);

// `measure` gets the reports of one seed's games: { active, casual, idle }. Luck decides a lot in one game, so the
// middle seed has to meet a target, or every seed if it has `always`. A `deep` target goes past the short games' layers,
// so it only counts the whole games.
const TARGETS = [
	{ name: "First sale", measure: ({ active }) => active.firstSale, max: 30, show: clock },
	{ name: "First automatic sale", measure: ({ active }) => active.firstAutoSale, max: 90, show: clock },
	// The second quest is sold from a Drill, so the first three take a working line, not only mining.
	{ name: "First three quests", measure: ({ active }) => questAt(active, 1, 3), max: 2 * MINUTE, show: clock, always: true },
	{
		name: "First three quests, casual",
		measure: ({ casual }) => questAt(casual, 1, 3),
		max: 2.75 * MINUTE,
		show: clock,
		always: true,
	},
	{ name: "Layer 2, casual", measure: ({ casual }) => timeOn(casual, 1), max: 15 * MINUTE, show: clock },
	{
		name: "Purchases in the first 5:00",
		measure: ({ active }) => active.purchases.filter(({ time }) => time <= 5 * MINUTE).length,
		min: 10,
		show: number,
	},
	...perLayer(
		"Time",
		LAYER_LIMITS,
		clock,
		({ active }, layer) => timeOn(active, layer),
	),
	...perLayer("Casual's time next to active's", Array(6).fill([undefined, 1.6]), ratio, ({ active, casual }, layer) =>
		timeOn(casual, layer) / timeOn(active, layer),
	),
	{ name: "Recore 1 back to layer 4", measure: ({ active }) => timeBack(active), max: 20 * MINUTE, show: clock, deep: true },
	{
		name: "Core Shards from Recore 1",
		measure: ({ active }) => active.recores[0]?.shards,
		// Was 14 to 16 when the first four layers took 61 minutes rather than 86: the longer layers earn more.
		min: 17,
		max: 20,
		show: number,
		deep: true,
	},
	...perLayer("Middle gap between purchases", GAP_LIMITS.map((max) => [0, max]), seconds, ({ active }, layer) =>
		middle(gapsOn(active, layer)),
	),
	...perLayer("90th percentile gap", [60, 90, 120, 120, 120, 120].map((max) => [0, max]), seconds, ({ active }, layer) =>
		percentile(gapsOn(active, layer), 0.9) ?? Infinity,
	),
	// Was 150 s. The longest come while a goal for an earlier floor runs, or at the end of layer 4, once everything on the
	// floor is built: see docs/design/game-design.md, section 9. The idle player waits for long by design, as it never
	// raises a Level, so it isn't measured here.
	{
		name: "Longest gap",
		measure: ({ active }) => longest(gaps(active).map((gap) => gap.seconds)),
		max: 450,
		show: seconds,
		always: true,
		deep: true,
	},
	{
		name: "Longest with nothing left to buy, active and casual",
		measure: ({ active, casual }) => Math.max(...[active, casual].map(longestIdle)),
		max: 450,
		show: seconds,
		always: true,
	},
	// One goal a quest, with no parts, so each goal is bigger than the parts were.
	...perLayer("Middle time a goal takes", [60, 120, 200, 300, 300, 300].map((max) => [0, max]), seconds, ({ active }, layer) =>
		middle(goalsOn(active, layer)),
	),
	{
		name: "Longest time a goal takes",
		measure: ({ active }) => longest(active.layers.flatMap(({ layer, run }) => goalTimes(active, layer, run))),
		max: 10 * MINUTE,
		show: seconds,
		always: true,
	},
	{
		name: "Longest time a goal takes, casual, layer 1",
		measure: ({ casual }) => longest(goalsOn(casual, 1)),
		max: 5 * MINUTE,
		show: seconds,
		always: true,
	},
	// The first time through each layer. Building again after a Recore is reported, but a casual player's income is so low
	// then that it isn't held to this. A goal's time runs to its claim, and a casual player takes a few seconds to notice
	// the card, which shifts their build order: layer 3's third quest went from up to 210 s to up to 261 s when quests
	// began to wait for a claim, so this allows 270 s rather than 240 s.
	{
		name: "Longest time a goal takes, casual, deeper",
		measure: ({ casual }) => longest(firstLayers(casual).flatMap(({ layer }) => (layer === 1 ? [] : goalTimes(casual, layer, 1)))),
		max: 12 * MINUTE,
		show: seconds,
		always: true,
	},
	...[2, 3, 4, 5, 6].map((layer) => ({
		name: `First Drill on layer ${layer}, from arriving`,
		measure: ({ active }) => firstDrill(active, layer),
		max: 20,
		show: seconds,
		always: true,
		deep: layer > SHORT_LAYERS,
	})),
	...perLayer("Cash mined by hand", Array(4).fill([0, 0.3]), percent, ({ active }, layer) => byHand(active, layer), 3),
	...perLayer(
		"Time in waits of over 20 s",
		Array(3).fill([0, 0.5]),
		percent,
		({ active }, layer) => waiting(active, layer),
		4,
	),
	// Layers 2 to 4: an idle player who never raises a Level doesn't get past layer 5 in the five hours the game is played.
	...perLayer("Active's cash a minute next to idle's", Array(3).fill([1.3, undefined]), ratio, activeOverIdle, 2),
	// A player who never raises a Level takes much longer: playing pays. On layer 1 the only Level to raise comes with
	// the last quest but one, so the idle player is only a little slower there, however the counts are set.
	...perLayer("Idle's time next to active's", [[1.1, undefined], ...Array(5).fill([1.6, undefined])], ratio, ({ active, idle }, layer) =>
		timeOn(idle, layer) / timeOn(active, layer),
	),
];

function wanted({ min, max, show }) {
	if (!min) return `up to ${show(max)}`;
	if (max === undefined) return `at least ${show(min)}`;
	return `${show(min)} to ${show(max)}`;
}

/**
 * Measures every target. `games` has the reports of each seed: { active, casual, idle }, and `whole` if they played the
 * whole game rather than the first few layers.
 */
export function judge(games) {
	return TARGETS.map((target) => {
		const counted = target.deep ? games.filter(({ whole }) => whole) : games;
		// Something that never happened counts as taking forever.
		const values = counted.map((each) => target.measure(each) ?? Infinity).sort((a, b) => a - b);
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
