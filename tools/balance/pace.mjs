// Measures how often something happens in a report.

/** The value that this share of them are at or below, such as 0.5 for the middle one. */
export function percentile(values, share) {
	if (values.length === 0) return undefined;
	const sorted = [...values].sort((a, b) => a - b);
	const at = (sorted.length - 1) * share;
	const low = Math.floor(at);
	return sorted[low] + (sorted[Math.ceil(at)] - sorted[low]) * (at - low);
}

/** A layer's part of a report: { layer, start, finish, earned, byHand, ... }. */
export const layerOf = (report, layer) => report.layers.find((entry) => entry.layer === layer);

/** Every stretch between one purchase and the next. The first starts with the game, and the last ends with it. */
export function gaps(report) {
	const times = [0, ...report.purchases.map(({ time }) => time), report.seconds];
	return times.slice(1).map((finish, i) => ({ start: times[i], finish, seconds: finish - times[i] }));
}

/** How long the gaps that start on a layer are. */
export function gapsOn(report, layer) {
	const on = layerOf(report, layer);
	if (!on) return [];
	return gaps(report).filter(({ start }) => start >= on.start && start < on.finish).map(({ seconds }) => seconds);
}

/** How long each of a layer's quests took. */
export function questTimes(report, layer) {
	let last = layerOf(report, layer)?.start;
	return report.quests.filter((quest) => quest.layer === layer).map(({ time }) => {
		const taken = time - last;
		last = time;
		return taken;
	});
}

/** How long after reaching a layer the first Drill was placed there. */
export function firstDrill(report, layer) {
	const on = layerOf(report, layer);
	const drill = report.purchases.find(({ what, floor }) => what === "drill" && floor === layer);
	return on && drill && drill.time - on.start;
}

/** The share of purchases made with at least this many different kinds of thing to choose from. */
export function withChoice(report, kinds, layer) {
	const on = layer && layerOf(report, layer);
	const bought = report.purchases.filter(({ time }) => !on || (time >= on.start && time < on.finish));
	return bought.filter(({ choices }) => choices.length >= kinds).length / bought.length;
}

/** The longest stretch with nothing left to buy. */
export function longestIdle(report) {
	return Math.max(0, ...report.idles.map(({ start, finish }) => finish - start));
}
