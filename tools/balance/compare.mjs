// Draws this version's pacing next to an earlier one's.

import { GRID, GREY, INK, MUTED, SURFACE, line, text, wrap } from "./charts.mjs";
import { cash, clock } from "./format.mjs";
import { gapsOn, goalTimes, layerOf, percentile } from "./pace.mjs";

const COLORS = ["#f47230", "#257de0"];
const LAYERS = [1, 2, 3, 4, 5, 6];
const WIDTH = 1200;
const LEFT = 130;
const RIGHT = WIDTH - 40;

const heading = (title, about) => [
	text(24, 38, title, { size: 22, fill: INK, weight: 600 }),
	text(24, 61, about, { size: 14 }),
];

const key = (names) =>
	names.flatMap((name, i) => {
		const x = RIGHT - 200 + i * 110;
		return [`<circle cx="${x}" cy="33" r="6" fill="${COLORS[i]}"/>`, text(x + 12, 38, name, { fill: INK, size: 14 })];
	});

/** A dot for each gap between purchases, by layer. `versions` is [{ name, reports }], the earlier one first. */
export function gapChart(versions, targets) {
	const body = [
		...heading("Time between purchases", "One dot for each, over every seed played. The scale is logarithmic."),
		...key(versions.map(({ name }) => name)),
	];
	const most = 400;
	const toX = (seconds) => LEFT + ((RIGHT - LEFT) * Math.log(Math.max(seconds, 0.5) / 0.5)) / Math.log(most / 0.5);
	// Those that both versions reach.
	const layers = LAYERS.filter((layer) => versions.every(({ reports }) => reports.some((report) => layerOf(report, layer))));
	let y = 100;
	const top = y;
	const bottom = y + layers.length * 190 - 20;
	for (const seconds of [0.5, 1, 2, 5, 10, 20, 50, 100, 200, 400]) {
		const x = toX(seconds);
		body.push(line(x, top, x, bottom, GRID), text(x, bottom + 22, `${seconds} s`, { anchor: "middle" }));
	}
	for (const layer of layers) {
		body.push(text(24, y + 26, `Layer ${layer}`, { size: 16, fill: INK, weight: 600 }));
		const target = targets[layer - 1];
		body.push(line(toX(target), y, toX(target), y + 170, INK, 1.5, 'stroke-dasharray="4 4"'));
		body.push(text(toX(target) + 6, y + 12, `wanted: middle up to ${target} s`, { size: 12 }));
		versions.forEach(({ name, reports }, i) => {
			const center = y + 60 + i * 72;
			const gaps = reports.flatMap((report) => gapsOn(report, layer));
			// Spreads the dots out, the same way every time.
			gaps.forEach((seconds, at) => {
				const dy = (((at * 0.618034) % 1) - 0.5) * 40;
				body.push(`<circle cx="${toX(seconds).toFixed(1)}" cy="${(center + dy).toFixed(1)}" r="3" fill="${COLORS[i]}" fill-opacity="0.35"/>`);
			});
			const middle = percentile(gaps, 0.5);
			const x = toX(middle);
			body.push(line(x, center - 26, x, center + 26, SURFACE, 7), line(x, center - 26, x, center + 26, COLORS[i], 3));
			body.push(text(24, center, name, { fill: INK }));
			body.push(text(24, center + 18, `middle ${middle.toFixed(1)} s`, { size: 12 }));
		});
		y += 190;
	}
	return wrap(WIDTH, bottom + 44, body);
}

const minutesAxis = (body, toX, seconds, top, bottom) => {
	for (let minute = 0; minute * 60 <= seconds; minute += seconds > 7200 ? 10 : 5) {
		const x = toX(minute * 60);
		body.push(line(x, top, x, bottom, GRID), text(x, bottom + 22, `${minute}:00`, { anchor: "middle" }));
	}
};

/** All the cash earned so far, through one game of each version. */
export function cashChart(versions) {
	const games = versions.map(({ reports }) => reports[0]);
	const end = Math.max(...games.map(({ seconds }) => seconds));
	const top = 100;
	const bottom = 560;
	const toX = (seconds) => LEFT + ((RIGHT - LEFT) * seconds) / end;
	const decades = Math.ceil(Math.log10(Math.max(...games.map(({ lifetime }) => lifetime))));
	const toY = (value) => bottom - ((bottom - top) * Math.log10(Math.max(value, 1))) / decades;
	const body = [
		...heading("Cash earned in all", "One game of each, seed 1. Circles are breakthroughs to the next layer. The scale is logarithmic."),
		...key(versions.map(({ name }) => name)),
	];
	for (let i = 0; i <= decades; i++) {
		const y = toY(10 ** i);
		body.push(line(LEFT, y, RIGHT, y, GRID), text(LEFT - 10, y + 5, cash(10 ** i).replace(/\.0+(?=\D|$)/, ""), { anchor: "end" }));
	}
	minutesAxis(body, toX, end, top, bottom);
	games.forEach((report, i) => {
		const points = [...report.samples, { time: report.seconds, lifetime: report.lifetime }];
		const path = points.map(({ time, lifetime }) => `${toX(time).toFixed(1)},${toY(lifetime).toFixed(1)}`).join(" ");
		body.push(`<polyline points="${path}" fill="none" stroke="${COLORS[i]}" stroke-width="2.5" stroke-linejoin="round"/>`);
		for (const { time } of report.breakthroughs) {
			const { lifetime } = points.findLast((point) => point.time <= time) ?? points[0];
			body.push(`<circle cx="${toX(time).toFixed(1)}" cy="${toY(lifetime).toFixed(1)}" r="6" fill="${COLORS[i]}" stroke="${SURFACE}" stroke-width="2"/>`);
		}
	});
	return wrap(WIDTH, bottom + 44, body);
}

/** When each quest of a game was done. */
export function questChart(versions) {
	const rows = versions.flatMap(({ name, reports, idle }, i) => [
		{ name, about: "active", report: reports[0], color: COLORS[i] },
		{ name, about: "idle", report: idle[0], color: COLORS[i] },
	]);
	const end = Math.max(...rows.map(({ report }) => report.seconds));
	const toX = (seconds) => LEFT + ((RIGHT - LEFT) * seconds) / end;
	const top = 96;
	const bottom = top + rows.length * 76;
	const body = [
		...heading("When each Core Quest is done", "Each block is a quest, as long as it took. One game of each, seed 1."),
		...key(versions.map(({ name }) => name)),
	];
	minutesAxis(body, toX, end, top, bottom);
	rows.forEach(({ name, about, report, color }, i) => {
		const y = top + 20 + i * 76;
		body.push(text(24, y + 16, name, { fill: INK, weight: 600 }), text(24, y + 34, about, { size: 12 }));
		let start = 0;
		// A quest with several goals is in the list once for each, but the reports of earlier versions don't say so.
		for (const { layer, quest, time } of report.quests.filter(({ last }) => last !== false)) {
			const x = toX(start);
			const width = toX(time) - x;
			// Darker for each layer.
			const opacity = 0.3 + (0.7 * layer) / LAYERS.length;
			body.push(`<rect x="${(x + 1).toFixed(1)}" y="${y}" width="${Math.max(1, width - 2).toFixed(1)}" height="32" rx="2" fill="${color}" fill-opacity="${opacity}"/>`);
			if (width > 16) body.push(text(x + width / 2, y + 48, quest, { size: 11, anchor: "middle" }));
			start = time;
		}
		const done = report.quests.at(-1).time;
		body.push(text(toX(done) - 4, y - 4, clock(done), { size: 12, anchor: "end", fill: INK }));
	});
	body.push(text(LEFT, bottom + 48, "The deeper the layer, the darker its blocks.", { size: 12, fill: MUTED }));
	body.push(line(LEFT, bottom, RIGHT, bottom, GREY));
	return wrap(WIDTH, bottom + 64, body);
}

/**
 * How long each goal takes the first time through, by layer and quest: the longest of every seed played, for the active
 * player on the left and the casual one on the right. `limits` has the longest each may take, in seconds.
 */
export function goalChart(versions, limits) {
	const body = [
		...heading("How long each goal takes", "The longest of every seed played, the first time each layer is reached. Dashed lines are the most wanted."),
		...key(versions.map(({ name }) => name)),
	];
	const sides = [
		{ persona: "active", left: 90, limit: limits.active },
		{ persona: "casual", left: 660, limit: limits.casual },
	];
	const wide = 460;
	const most = 620;
	const layers = LAYERS.slice(1);
	const heights = layers.map((layer) => {
		const report = versions.at(-1).reports[0];
		const run = layerOf(report, layer)?.run;
		return report.quests.filter((quest) => quest.layer === layer && quest.run === run).length;
	});
	const bottom = 126 + heights.reduce((sum, count) => sum + count * 26 + 34, 0);
	for (const { persona, left, limit } of sides) {
		const toX = (seconds) => left + (wide * Math.min(seconds, most)) / most;
		body.push(text(left, 96, persona, { size: 16, fill: INK, weight: 600 }));
		body.push(line(toX(limit), 104, toX(limit), bottom - 12, INK, 1.5, 'stroke-dasharray="4 4"'));
		body.push(text(toX(limit) + 6, 112, `up to ${limit} s`, { size: 12 }));
		let y = 126;
		layers.forEach((layer, at) => {
			body.push(text(left, y + 12, `Layer ${layer}`, { fill: INK, weight: 600 }));
			y += 22;
			for (let quest = 0; quest < heights[at]; quest++) {
				body.push(text(left - 8, y + 15, `${layer}.${quest + 1}`, { size: 12, fill: INK, anchor: "end" }));
				versions.forEach((version, i) => {
					const taken = reportsOf(version, persona).map((report) => goalTimes(report, layer)[quest] ?? 0);
					const seconds = Math.max(...taken);
					const over = seconds > limit;
					const top = y + i * 11;
					body.push(`<rect x="${left}" y="${top}" width="${Math.max(1, toX(seconds) - left).toFixed(1)}" height="10" rx="2" fill="${COLORS[i]}"/>`);
					const x = toX(seconds) + 5;
					// Past the line when it would run through it.
					const clear = toX(limit) > x - 4 && toX(limit) < x + 26 ? toX(limit) + 5 : x;
					body.push(text(clear, top + 9, Math.round(seconds), { size: 10, fill: INK, weight: over ? 600 : 400 }));
				});
				y += 26;
			}
			y += 12;
		});
	}
	return wrap(WIDTH, bottom + 6, body);
}

const PERSONAS = ["active", "casual", "idle"];
const reportsOf = (version, persona) => (persona === "active" ? version.reports : (version[persona] ?? []));
const middleOf = (values) => {
	const known = values.filter((value) => value !== undefined && Number.isFinite(value));
	return known.length > 0 ? percentile(known, 0.5) : undefined;
};

/** Pairs of bars, one for each version, with a dashed line at the most that is wanted. */
function bars(body, { top, label, values, limits, toLabel, scale }) {
	const toX = (value) => LEFT + ((RIGHT - LEFT - 60) * Math.min(value, scale)) / scale;
	body.push(text(24, top + 22, label, { fill: INK, weight: 600 }));
	const rules = limits.filter((limit) => limit !== undefined).map(toX);
	for (const x of rules) {
		body.push(line(x, top, x, top + 52, INK, 1.5, 'stroke-dasharray="4 4"'));
	}
	values.forEach((value, i) => {
		const y = top + 6 + i * 22;
		if (value === undefined) {
			body.push(text(LEFT + 4, y + 14, "not reached", { size: 12 }));
			return;
		}
		body.push(`<rect x="${LEFT}" y="${y}" width="${Math.max(1, toX(value) - LEFT).toFixed(1)}" height="18" rx="2" fill="${COLORS[i]}"/>`);
		// Past a line that would run through it.
		const said = toLabel(value);
		const wide = said.length * 6 + 2;
		let x = toX(value) + 6;
		for (const rule of rules) if (rule > x - 4 && rule < x + wide) x = rule + 6;
		body.push(text(x, y + 14, said, { size: 12, fill: INK }));
	});
}

/** How long each layer took each persona, the first time, in the middle seed. */
export function layerChart(versions, limits) {
	const body = [
		...heading(
			"Minutes for each layer, by persona",
			"Middle of every seed played, the first time each layer is reached. Dashed lines are the targets: the active player's range, and at most 1.6x their time for the casual one.",
		),
		...key(versions.map(({ name }) => name)),
	];
	let top = 96;
	for (const layer of LAYERS) {
		body.push(text(24, top + 4, `Layer ${layer}`, { size: 16, fill: INK, weight: 600 }));
		top += 12;
		for (const persona of PERSONAS) {
			const values = versions.map((version) =>
				middleOf(reportsOf(version, persona).map((report) => {
					const on = layerOf(report, layer);
					return on?.done ? (on.finish - on.start) / 60 : undefined;
				})),
			);
			const after = middleOf(versions.at(-1).reports.map((report) => {
				const on = layerOf(report, layer);
				return on?.done ? (on.finish - on.start) / 60 : undefined;
			}));
			const wanted = {
				active: limits[layer - 1].map((seconds) => seconds / 60),
				casual: [after && after * 1.6],
			};
			bars(body, { top, label: persona, values, limits: wanted[persona] ?? [], toLabel: (value) => `${value.toFixed(1)} min`, scale: 70 });
			top += 56;
		}
		top += 14;
	}
	return wrap(WIDTH, top + 10, body);
}

/** Two shares for each of the deeper layers: time spent waiting over 20 s for something to buy, and cash mined by hand. */
export function shareChart(versions) {
	const body = [
		...heading(
			"Waiting and mining by hand, active persona",
			"Middle of every seed played. Dashed lines are the most wanted: 50% of a layer's time in waits of over 20 s, and 30% of its cash by hand.",
		),
		...key(versions.map(({ name }) => name)),
	];
	const waiting = (report, layer) => {
		const on = layerOf(report, layer);
		if (!on?.done) return undefined;
		const inside = report.waits
			.filter(({ start, finish }) => finish - start > 20)
			.map(({ start, finish }) => Math.max(0, Math.min(finish, on.finish) - Math.max(start, on.start)));
		return inside.reduce((total, each) => total + each, 0) / (on.finish - on.start);
	};
	const byHand = (report, layer) => {
		const on = layerOf(report, layer);
		return on && on.byHand / on.earned;
	};
	const percent = (value) => `${Math.round(value * 100)}%`;
	let top = 96;
	for (const [title, measure, layers, limit] of [
		["Time in waits of over 20 s with nothing to buy", waiting, [4, 5, 6], 0.5],
		["Cash mined by hand", byHand, [3, 4, 5, 6], 0.3],
	]) {
		body.push(text(24, top + 4, title, { size: 16, fill: INK, weight: 600 }));
		top += 12;
		for (const layer of layers) {
			const values = versions.map(({ reports }) => middleOf(reports.map((report) => measure(report, layer))));
			bars(body, { top, label: `Layer ${layer}`, values, limits: [limit], toLabel: percent, scale: 1 });
			top += 56;
		}
		top += 20;
	}
	return wrap(WIDTH, top + 10, body);
}
