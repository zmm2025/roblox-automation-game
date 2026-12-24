// Measures how often something happens in a report.

/** The value that this share of them are at or below, such as 0.5 for the middle one. */
export function percentile(values, share) {
	if (values.length === 0) return undefined;
	const sorted = [...values].sort((a, b) => a - b);
	const at = (sorted.length - 1) * share;
	const low = Math.floor(at);
	return sorted[low] + (sorted[Math.ceil(at)] - sorted[low]) * (at - low);
}

/**
 * A layer's part of a report: { layer, run, start, finish, earned, byHand, ... }. After a Recore the layers come round
 * again, with a `run` one higher. Without one, it is the first time that the layer was reached.
 */
export const layerOf = (report, layer, run) =>
	report.layers.find((entry) => entry.layer === layer && (run === undefined || entry.run === run));

/** The layers as they were first reached, shallowest first. */
export const firstLayers = (report) => report.layers.filter((entry) => layerOf(report, entry.layer) === entry);

/** How long a layer took, if its quests were all done. */
export function timeOn(report, layer, run) {
	const on = layerOf(report, layer, run);
	return on?.done ? on.finish - on.start : Infinity;
}

/** How long after a Recore the layer that it was done on was reached again. */
export function timeBack(report) {
	const [recore] = report.recores;
	const back = recore && layerOf(report, Math.max(...report.layers.filter(({ run }) => run === 1).map(({ layer }) => layer)), 2);
	return back ? back.start - recore.time : Infinity;
}

/** Every stretch between one purchase and the next. The first starts with the game, and the last ends with it. */
export function gaps(report) {
	const times = [0, ...report.purchases.map(({ time }) => time), report.seconds];
	return times.slice(1).map((finish, i) => ({ start: times[i], finish, seconds: finish - times[i] }));
}

/** How long the gaps that start on a layer are. */
export function gapsOn(report, layer, run) {
	const on = layerOf(report, layer, run);
	if (!on) return [];
	return gaps(report).filter(({ start }) => start >= on.start && start < on.finish).map(({ seconds }) => seconds);
}

/** How long each goal of a layer's quests took. Most quests have one, and the longer ones have several. */
export function goalTimes(report, layer, run) {
	const on = layerOf(report, layer, run);
	if (!on) return [];
	let last = on.start;
	return report.quests.filter((quest) => quest.layer === layer && quest.run === on.run).map(({ time }) => {
		const taken = time - last;
		last = time;
		return taken;
	});
}

/**
 * How long each goal took the first time through, on every layer from this one on. After a Recore the first layers come
 * round again, but the deeper ones may only be reached then, so each layer counts from its own first time.
 */
export const firstGoalTimes = (report, from = 1) =>
	firstLayers(report).flatMap(({ layer, run }) => (layer < from ? [] : goalTimes(report, layer, run)));

/** How long the opening is that a report has every second of. */
export const OPENING = 15 * 60;

/** The longest run of these seconds that all pass a test. They come one second apart. */
function longestRun(moments, test) {
	let longest = 0;
	let run = 0;
	for (const moment of moments) {
		run = test(moment) ? run + 1 : 0;
		longest = Math.max(longest, run);
	}
	return longest;
}

/** Nothing on sale can be paid for. */
const broke = ({ canBuy }) => !canBuy;
/** The card has nothing left to ask for but to watch it count. */
const watching = ({ onlyCounts }) => onlyCounts;

/**
 * Every wait between one claim and the next in the opening, and the longest that the player spends of it with nothing
 * that they can pay for, with a quest card that only counts, and with both at once. The last one runs past the opening.
 */
export function openingClaims(report) {
	let last = 0;
	const rows = [];
	for (const quest of report.quests) {
		if (last >= OPENING) break;
		const inside = report.opening.filter(({ time }) => time > last && time <= quest.time);
		rows.push({
			quest,
			start: last,
			seconds: quest.time - last,
			broke: longestRun(inside, broke),
			watching: longestRun(inside, watching),
			both: longestRun(inside, (moment) => broke(moment) && watching(moment)),
		});
		last = quest.time;
	}
	return rows;
}

/** The longest that the opening goes on with nothing that can be paid for, with a card that only counts, and with both. */
export const openingLongest = (report) => ({
	broke: longestRun(report.opening, broke),
	watching: longestRun(report.opening, watching),
	both: longestRun(report.opening, (moment) => broke(moment) && watching(moment)),
});

/** How long after reaching a layer the first Drill was placed there. */
export function firstDrill(report, layer) {
	const on = layerOf(report, layer);
	const drill = report.purchases.find(({ what, floor }) => what === "drill" && floor === layer);
	return on && drill && drill.time - on.start;
}

/** The share of purchases made with at least this many different kinds of thing to choose from. */
export function withChoice(report, kinds, layer, run) {
	const on = layer && layerOf(report, layer, run);
	const bought = report.purchases.filter(({ time }) => !on || (time >= on.start && time < on.finish));
	return bought.filter(({ choices }) => choices.length >= kinds).length / bought.length;
}

/** The longest stretch with nothing left to buy. */
export function longestIdle(report) {
	return Math.max(0, ...report.idles.map(({ start, finish }) => finish - start));
}
