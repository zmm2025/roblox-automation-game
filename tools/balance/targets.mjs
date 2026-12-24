// What the game's pacing should be.

import { clock } from "./format.mjs";
import {
	firstDrill,
	firstGoalTimes,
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
/**
 * How long each layer should take the active player, at least and at most, in seconds. Layer 6's ten goals can't fill 40
 * minutes without one of them running past the longest a goal may take, so it may take 33.
 */
export const LAYER_LIMITS = [[9, 12], [13, 20], [18, 28], [24, 38], [30, 45], [33, 60]].map((range) =>
	range.map((minutes) => minutes * MINUTE),
);

/**
 * The longest any goal may take, in seconds. The casual player's is for layers 2 and deeper. Any one game may miss a
 * target by luck, so these leave room above the longest of 24 games, 12 each with two orders of the Geode rolls: 355,
 * 514 and 616 s.
 */
export const GOAL_LIMITS = { active: 400, casual: 9 * MINUTE, idle: 11 * MINUTE };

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

/** A target for each layer, or for each from `first`. `limits` has each one's least and most. */
const perLayer = (name, limits, show, measure, first = 1) =>
	limits.map(([min, max], i) => ({
		name: `${name}, layer ${first + i}`,
		min,
		max,
		show,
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

/**
 * The most cash in hand at a quest claim on a layer, the first time through, next to the dearest thing on sale then
 * that the player doesn't own. A claim with nothing at all on sale isn't counted: "Longest with nothing left to buy"
 * holds those.
 */
export const spareCash = (report, layer) => {
	const claims = report.quests.filter((quest) => quest.run === 1 && quest.layer === layer && quest.dearest > 0);
	if (claims.length === 0) return undefined;
	return Math.max(...claims.map(({ cash = 0, dearest }) => cash / dearest));
};

// `measure` gets the reports of one seed's games: { active, casual, idle }. Luck decides a lot in one game, so the
// middle seed has to meet a target, or every seed if it has `always`.
const TARGETS = [
	{ name: "First sale", measure: ({ active }) => active.firstSale, max: 30, show: clock },
	{ name: "First automatic sale", measure: ({ active }) => active.firstAutoSale, max: 90, show: clock },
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
	{ name: "Recore 1 back to layer 4", measure: ({ active }) => timeBack(active), max: 20 * MINUTE, show: clock },
	{
		name: "Core Shards from Recore 1",
		measure: ({ active }) => active.recores[0]?.shards,
		min: 13,
		max: 15,
		show: number,
	},
	...perLayer("Middle gap between purchases", GAP_LIMITS.map((max) => [0, max]), seconds, ({ active }, layer) =>
		middle(gapsOn(active, layer)),
	),
	...perLayer("90th percentile gap", [60, 90, 120, 120, 120, 120].map((max) => [0, max]), seconds, ({ active }, layer) =>
		percentile(gapsOn(active, layer), 0.9) ?? Infinity,
	),
	{
		name: "Longest gap",
		measure: ({ active }) => longest(gaps(active).map((gap) => gap.seconds)),
		max: 180,
		show: seconds,
		always: true,
	},
	{
		name: "Longest gap, idle",
		measure: ({ idle }) => longest(gaps(idle).map((gap) => gap.seconds)),
		max: 300,
		show: seconds,
		always: true,
	},
	{
		name: "Longest with nothing left to buy, active and casual",
		measure: ({ active, casual }) => Math.max(...[active, casual].map(longestIdle)),
		max: 60,
		show: seconds,
		always: true,
	},
	...perLayer("Middle time a goal takes", [60, 120, 200, 270, 240, 240].map((max) => [0, max]), seconds, ({ active }, layer) =>
		middle(goalsOn(active, layer)),
	),
	{
		name: "Longest time a goal takes",
		measure: ({ active }) => longest(active.layers.flatMap(({ layer, run }) => goalTimes(active, layer, run))),
		max: GOAL_LIMITS.active,
		show: seconds,
		always: true,
	},
	{
		name: "Longest time a goal takes, casual, layer 1",
		measure: ({ casual }) => longest(goalsOn(casual, 1)),
		max: 4 * MINUTE,
		show: seconds,
		always: true,
	},
	// The first time through each layer, which for layers 5 and 6 is after the Recore. Building again after a Recore is
	// reported, but a casual player's income is so low then that it isn't held to this. A goal's time runs to its claim,
	// and a casual player takes a few seconds to notice the card. Layers are longer since each quest has one goal, so a
	// deeper goal may take up to 9 minutes.
	{
		name: "Longest time a goal takes, casual, deeper",
		measure: ({ casual }) => longest(firstGoalTimes(casual, 2)),
		max: GOAL_LIMITS.casual,
		show: seconds,
		always: true,
	},
	// An ore goal that the others hammer out by hand can hold this player up for a quarter of an hour, so every visit
	// counts.
	{
		name: "Longest time a goal takes, idle",
		measure: ({ idle }) => longest(idle.layers.flatMap(({ layer, run }) => goalTimes(idle, layer, run))),
		max: GOAL_LIMITS.idle,
		show: seconds,
		always: true,
	},
	...[2, 3, 4, 5, 6].map((layer) => ({
		name: `First Drill on layer ${layer}, from arriving`,
		measure: ({ active }) => firstDrill(active, layer),
		max: 20,
		show: seconds,
	})),
	// A player who is up at the Giant Geode when a layer opens comes down first, which took 100 s in 1 game of 24.
	{
		name: "Longest wait for a layer's first Drill",
		measure: ({ active }) => Math.max(...[2, 3, 4, 5, 6].map((layer) => firstDrill(active, layer) ?? Infinity)),
		max: 150,
		show: seconds,
		always: true,
	},
	...perLayer("Cash mined by hand", Array(4).fill([0, 0.3]), percent, ({ active }, layer) => byHand(active, layer), 3),
	...perLayer(
		"Time in waits of over 20 s",
		Array(3).fill([0, 0.5]),
		percent,
		({ active }, layer) => waiting(active, layer),
		4,
	),
	// G154, G155: cash piled up at the end of layer 2 and the start of layer 3, with little worth buying.
	...[2, 3, 4].map((layer) => ({
		name: `Cash at a claim next to the dearest buy, layer ${layer}`,
		measure: ({ active }) => spareCash(active, layer),
		max: 3,
		show: ratio,
		always: true,
	})),
	...perLayer("Active's cash a minute next to idle's", Array(5).fill([1.3, undefined]), ratio, activeOverIdle, 2),
	// A player who only builds, and raises a Level only when nothing else is left to buy or a quest asks, takes at least
	// this much longer from layer 3: playing pays. Layer 1 asks for its only Level itself, and layer 2's build waits on
	// its unlocks, not on cash, so neither has a target; layer 2 is held to the cash-a-minute target above instead. Layer
	// 3 waits on unlocks and belts more than on cash, so less is asked of it.
	...perLayer(
		"Idle's time next to active's",
		[1.1, 1.2, 1.2, 1.2].map((min) => [min, undefined]),
		ratio,
		({ active, idle }, layer) => timeOn(idle, layer) / timeOn(active, layer),
		3,
	),
];

function wanted({ min, max, show }) {
	if (!min) return `up to ${show(max)}`;
	if (max === undefined) return `at least ${show(min)}`;
	return `${show(min)} to ${show(max)}`;
}

/** Measures every target. `games` has the reports of each seed: { active, casual, idle }. */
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
