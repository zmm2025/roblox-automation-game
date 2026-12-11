// Draws reports and tables as SVGs.

import { clock } from "./format.mjs";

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

/** Cash and income over a game, and what the player was doing. */
export function chart(report) {
	const width = 1280;
	const left = 120;
	const right = 1250;
	const body = [];
	const minutes = Math.ceil(report.seconds / 60);
	const toX = (seconds) => left + ((right - left) * seconds) / (minutes * 60);
	const bottom = 742;

	body.push(text(24, 36, `${report.persona[0].toUpperCase()}${report.persona.slice(1)}`, { size: 22, fill: INK, weight: 600 }));
	const end = report.finished ? `Layer 3 done at ${clock(report.seconds)}` : "Never finished";
	body.push(text(24, 58, `${report.about}. ${end}.`));

	// Minutes.
	const every = minutes > 40 ? 5 : 2;
	for (let minute = 0; minute <= minutes; minute += every) {
		const x = toX(minute * 60);
		body.push(line(x, 120, x, bottom, GRID), text(x, bottom + 20, `${minute}:00`, { anchor: "middle", size: 12 }));
	}

	// Quests, with labels on the first row that has room.
	const taken = report.breakthroughs.map(({ time }) => toX(time));
	const rowEnds = [0, 0];
	for (const { layer, quest, time } of report.quests) {
		// The layer's own label says it.
		if (report.breakthroughs.some((breakthrough) => breakthrough.time === time)) continue;
		const x = toX(time);
		const crowded = taken.some((other) => Math.abs(other - x) < 40);
		const row = crowded ? 1 : Math.max(0, rowEnds.findIndex((rowEnd) => x - 14 > rowEnd));
		rowEnds[row] = x + 14;
		body.push(line(x, 120 - row * 16, x, bottom, GREY, 1, 'stroke-dasharray="2 4"'));
		body.push(text(x, 114 - row * 16, `${layer}.${quest}`, { anchor: "middle", size: 11 }));
	}
	for (const { layer, time } of report.breakthroughs) {
		const x = toX(time);
		const last = layer > report.layers.length;
		const name = last ? "Layer 3 done" : `Layer ${layer}`;
		body.push(line(x, 120, x, bottom, INK, 1.5));
		body.push(text(x, last ? 82 : 114, name, { anchor: last ? "end" : "middle", size: 12, fill: INK, weight: 600 }));
	}

	const panel = (top, height, title, key, color) => {
		const values = report.samples.map((sample) => Math.max(1, sample[key]));
		const decades = Math.ceil(Math.log10(Math.max(10, ...values)));
		const toY = (value) => top + height - (height * Math.log10(value)) / decades;
		for (let i = 0; i <= decades; i++) {
			const label = i >= 6 ? `$${10 ** (i - 6)}M` : i >= 3 ? `$${10 ** (i - 3)}K` : `$${10 ** i}`;
			body.push(line(left, toY(10 ** i), right, toY(10 ** i), GRID), text(left - 8, toY(10 ** i) + 4, label, { anchor: "end", size: 12 }));
		}
		const points = report.samples.map((sample, i) => `${toX(sample.time).toFixed(1)},${toY(values[i]).toFixed(1)}`);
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
