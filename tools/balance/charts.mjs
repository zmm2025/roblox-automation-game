// Draws reports and tables as SVGs.

import { cash, clock } from "./format.mjs";
import { layerOf } from "./pace.mjs";

export const SURFACE = "#ffffff";
export const INK = "#191919";
export const MUTED = "#666666";
export const GRID = "#e8e8e8";
const BLUE = "#257de0";
const ORANGE = "#f47230";
const AQUA = "#00b894";
const VIOLET = "#6a4ce2";
export const GREY = "#b4b4b4";

const escape = (text) => String(text).replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");

export function text(x, y, content, { size = 13, fill = MUTED, anchor = "start", weight = 400 } = {}) {
	return `<text x="${x}" y="${y}" font-size="${size}" fill="${fill}" text-anchor="${anchor}" font-weight="${weight}">${escape(content)}</text>`;
}

export function line(x1, y1, x2, y2, stroke, width = 1, extra = "") {
	return `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${stroke}" stroke-width="${width}" ${extra}/>`;
}

export function wrap(width, height, body) {
	return `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" font-family="Segoe UI, Arial, sans-serif">
<rect width="${width}" height="${height}" fill="${SURFACE}"/>
${body.join("\n")}
</svg>
`;
}

/** Cash and income over a game, and what the player was doing. It can start part of the way in, at a layer. */
export function chart(report, from = 1) {
	const left = 120;
	const body = [];
	const first = Math.floor(layerOf(report, from).start / 60);
	const minutes = Math.ceil(report.seconds / 60);
	const width = Math.max(1280, 150 + 10 * (minutes - first));
	const right = width - 30;
	const toX = (seconds) => left + ((right - left) * Math.max(0, seconds - first * 60)) / ((minutes - first) * 60);
	const bottom = 742;
	const shown = (list) => list.filter(({ time }) => time > first * 60);

	body.push(text(24, 36, `${report.persona[0].toUpperCase()}${report.persona.slice(1)}`, { size: 22, fill: INK, weight: 600 }));
	const end = report.finished ? `Every quest done at ${clock(report.seconds)}` : "Never finished";
	body.push(text(24, 58, `${report.about}. ${end}.`));

	// Minutes.
	const length = minutes - first;
	const every = length > 120 ? 10 : length > 40 ? 5 : 2;
	for (let minute = Math.ceil(first / every) * every; minute <= minutes; minute += every) {
		const x = toX(minute * 60);
		body.push(line(x, 120, x, bottom, GRID), text(x, bottom + 20, `${minute}:00`, { anchor: "middle", size: 12 }));
	}

	// Quests, with labels on the first row that has room.
	const marks = [
		...shown(report.breakthroughs).map(({ layer, time }) => ({ name: `Layer ${layer}`, time, color: INK })),
		...shown(report.recores).map(({ time }) => ({ name: "Recore", time, color: ORANGE })),
	].sort((a, b) => a.time - b.time);
	const rowEnds = [0, 0];
	for (const { layer, quest, last, time } of shown(report.quests)) {
		// The layer's own label says it.
		if (marks.some((mark) => mark.time === time)) continue;
		const x = toX(time);
		if (!last) {
			body.push(line(x, 120, x, bottom, GRID, 1, 'stroke-dasharray="2 4"'));
			continue;
		}
		const row = rowEnds.findIndex((rowEnd) => x - 14 > rowEnd);
		body.push(line(x, 120 - Math.max(row, 0) * 16, x, bottom, GREY, 1, 'stroke-dasharray="2 4"'));
		if (row < 0) continue;
		rowEnds[row] = x + 14;
		body.push(text(x, 114 - row * 16, `${layer}.${quest}`, { anchor: "middle", size: 11 }));
	}
	// Layers go above the quests, or above the layer before if that is close.
	let markEnd = 0;
	let y = 84;
	for (const { name, time, color } of marks) {
		const x = toX(time);
		const half = name.length * 3.4;
		y = x - half > markEnd ? 84 : y === 84 ? 70 : 84;
		markEnd = x + half;
		body.push(line(x, y + 4, x, bottom, color, 1.5));
		body.push(text(x, y, name, { anchor: "middle", size: 12, fill: color, weight: 600 }));
	}

	const panel = (top, height, title, key, color) => {
		const samples = shown(report.samples);
		const values = samples.map((sample) => Math.max(1, sample[key]));
		const least = Math.floor(Math.log10(Math.min(...values)));
		const most = Math.max(least + 1, Math.ceil(Math.log10(Math.max(...values))));
		const toY = (value) => top + height - (height * (Math.log10(value) - least)) / (most - least);
		for (let i = least; i <= most; i++) {
			const label = cash(10 ** i).replace(/\.0+(?=\D|$)/, "");
			body.push(line(left, toY(10 ** i), right, toY(10 ** i), GRID), text(left - 8, toY(10 ** i) + 4, label, { anchor: "end", size: 12 }));
		}
		const points = samples.map((sample, i) => `${toX(sample.time).toFixed(1)},${toY(values[i]).toFixed(1)}`);
		body.push(`<polyline points="${points.join(" ")}" fill="none" stroke="${color}" stroke-width="2" stroke-linejoin="round"/>`);
		body.push(text(24, top - 16, title, { fill: INK, weight: 600 }));
	};
	panel(144, 210, "Cash held", "cash", BLUE);
	panel(396, 180, "Income a second", "income", VIOLET);

	// What the player was doing, a row each.
	const gaps = report.waits.filter((wait) => wait.finish - wait.start > 20);
	const rows = [
		["Building", BLUE, report.spans.filter((span) => span.activity === "build")],
		["Mining", AQUA, report.spans.filter((span) => span.activity === "mine")],
		["Waiting", ORANGE, report.spans.filter((span) => span.activity === "wait")],
		["Can't build", GREY, gaps],
	];
	rows.forEach(([name, color, spans], i) => {
		const y = 606 + i * 32;
		body.push(text(left - 8, y + 16, name, { anchor: "end", fill: INK }));
		for (const { start, finish } of spans) {
			if (finish <= first * 60) continue;
			const x = toX(start);
			body.push(`<rect x="${x.toFixed(1)}" y="${y}" width="${Math.max(0.5, toX(finish) - x).toFixed(1)}" height="22" fill="${color}"/>`);
		}
	});
	body.push(text(left, bottom + 44, "Dotted lines are Core Quests. Can't build: over 20 seconds with nothing affordable to build. Both scales are logarithmic.", { size: 12 }));
	return wrap(width, bottom + 60, body);
}

/** Tables, one under another. Cells saying MISSED stand out. */
export function tables(list) {
	const body = [];
	let y = 20;
	let widest = 0;
	for (const { title, heads, rows } of list) {
		const all = [heads, ...rows].map((row) => row.map(String));
		const widths = heads.map((_, i) => Math.max(...all.map((row) => row[i].length)) * 7.4 + 28);
		const total = widths.reduce((sum, value) => sum + value, 0);
		widest = Math.max(widest, total);
		body.push(text(24, y + 22, title, { size: 18, fill: INK, weight: 600 }));
		y += 36;
		all.forEach((row, index) => {
			let x = 24;
			row.forEach((cell, i) => {
				const missed = cell === "MISSED";
				const fill = index === 0 ? MUTED : missed ? "#c22f30" : INK;
				const weight = index === 0 || missed ? 600 : 400;
				body.push(i === 0 ? text(x, y + 18, cell, { fill, weight }) : text(x + widths[i] - 10, y + 18, cell, { fill, weight, anchor: "end" }));
				x += widths[i];
			});
			y += 26;
			body.push(line(24, y, 24 + total, y, index === 0 ? GREY : GRID));
		});
		y += 26;
	}
	return wrap(Math.ceil(widest + 48), y, body);
}
