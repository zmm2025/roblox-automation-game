// Draws this version's pacing next to an earlier one's.

import { GRID, GREY, INK, MUTED, SURFACE, line, text, wrap } from "./charts.mjs";
import { cash, clock } from "./format.mjs";
import { gapsOn, percentile } from "./pace.mjs";

const COLORS = ["#f47230", "#257de0"];
const LAYERS = [1, 2, 3];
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
	let y = 100;
	const top = y;
	const bottom = y + LAYERS.length * 190 - 20;
	for (const seconds of [0.5, 1, 2, 5, 10, 20, 50, 100, 200, 400]) {
		const x = toX(seconds);
		body.push(line(x, top, x, bottom, GRID), text(x, bottom + 22, `${seconds} s`, { anchor: "middle" }));
	}
	for (const layer of LAYERS) {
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

const last = (list) => list[list.length - 1];

const minutesAxis = (body, toX, seconds, top, bottom) => {
	for (let minute = 0; minute * 60 <= seconds; minute += 5) {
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
		for (const { layer, quest, time } of report.quests) {
			const x = toX(start);
			const width = toX(time) - x;
			// Darker for each layer.
			const opacity = [0.4, 0.7, 1][layer - 1];
			body.push(`<rect x="${(x + 1).toFixed(1)}" y="${y}" width="${Math.max(1, width - 2).toFixed(1)}" height="32" rx="2" fill="${color}" fill-opacity="${opacity}"/>`);
			if (width > 16) body.push(text(x + width / 2, y + 48, quest, { size: 11, anchor: "middle" }));
			start = time;
		}
		const done = last(report.quests).time;
		body.push(text(toX(done) - 4, y - 4, clock(done), { size: 12, anchor: "end", fill: INK }));
	});
	body.push(text(LEFT, bottom + 48, "Lighter blocks are layer 1, darker ones layer 3.", { size: 12, fill: MUTED }));
	body.push(line(LEFT, bottom, RIGHT, bottom, GREY));
	return wrap(WIDTH, bottom + 64, body);
}
