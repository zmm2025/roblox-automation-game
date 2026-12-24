// Judges whether an icon can be seen on what is behind it, from what it draws: the shapes of one drawn from shapes
// (src/client/ui/Icons.luau), or the pixels of one from the art (assets/source/icons).
//
// An icon is judged piece by piece, a piece being what is drawn in one go, such as each dot and each line of the list
// icon. A piece is seen when at least half of it has the contrast an icon needs against what is behind it. An outline
// can carry a piece that hasn't: when it is at least 2 px thick at the size the icon is drawn, when the outline itself
// can be told from what is behind it, and when the piece can be told from the outline. So a white tick on a green button
// passes by its outline, and a slate dot on a navy panel doesn't, as a dark line round it on a dark panel shows nothing.
//
// The art is judged whole, by the pixels that aren't its outline, and its outline always counts: it is drawn right round
// and several times as thick. What it doesn't carry is art tinted so dark that it can't be told from its own outline.

import { readFileSync } from "node:fs";
import path from "node:path";

import { decodePng } from "../assets/png.mjs";
import { ROOT } from "../lib.mjs";
import { INK, OUTLINE, RATIOS, contrast, lerp, luminance } from "./colour.mjs";

const CANVAS = 100;
/** Pieces smaller than this share of the canvas are a sparkle or a sliver, not a mark. */
const LEAST_PIECE = 0.002;
/** How much of a piece has to be seen. */
const ENOUGH = 0.5;
const GRADIENT_STEPS = 4;

// Icons.OUTLINE as a share of the canvas, and the least the Icon component draws.
const SHAPE_OUTLINE = 0.06;
export const LEAST_SHAPE_OUTLINE = 1.5;
/** How thick the outline of an icon drawn from shapes is, at a size in design pixels. */
export const shapeOutline = (size) => Math.max(size * SHAPE_OUTLINE, LEAST_SHAPE_OUTLINE);

/** The colours a gradient passes through, its two ends and between. */
export function along(stops) {
	if (stops.length !== 2) return stops;
	return Array.from({ length: GRADIENT_STEPS + 1 }, (_, i) => lerp(stops[0], stops[1], i / GRADIENT_STEPS));
}

/** Whether a point of the canvas is in a shape. */
function covers(shape, x, y) {
	const angle = (-shape.rotation * Math.PI) / 180;
	const [dx, dy] = [x - shape.x, y - shape.y];
	let [across, down] = [
		Math.abs(dx * Math.cos(angle) - dy * Math.sin(angle)),
		Math.abs(dx * Math.sin(angle) + dy * Math.cos(angle)),
	];
	let [halfWidth, halfHeight] = [shape.width / 2, shape.height / 2];
	let corner = Math.min(shape.corner, 0.5);
	if (shape.kind === "text") {
		// A glyph: about a disc as wide as most of its letter box.
		halfWidth = halfHeight = shape.height * 0.3;
		corner = 0.5;
	}
	if (across > halfWidth || down > halfHeight) return false;
	const radius = corner * 2 * Math.min(halfWidth, halfHeight);
	const inCorner = (width, height, round) => {
		const [overX, overY] = [across - (width - round), down - (height - round)];
		return overX <= 0 || overY <= 0 || Math.hypot(overX, overY) <= round;
	};
	if (!inCorner(halfWidth, halfHeight, radius)) return false;
	if (shape.kind !== "ring") return true;
	const thickness = shape.thickness ?? 12;
	return Math.hypot(dx, dy) >= Math.min(halfWidth, halfHeight) - thickness;
}

/** The pieces of an icon drawn from shapes: a list of { area, colours }, colours being [colour, how much of it] pairs. */
export function piecesOfShapes(shapes) {
	const top = new Int16Array(CANVAS * CANVAS).fill(-1);
	for (const [index, shape] of shapes.entries()) {
		for (let y = 0; y < CANVAS; y++) {
			for (let x = 0; x < CANVAS; x++) if (covers(shape, x + 0.5, y + 0.5)) top[y * CANVAS + x] = index;
		}
	}
	return piecesOf(CANVAS, (at) => (top[at] < 0 ? null : shapes[top[at]].color));
}

// What is joined up, on a square of pixels: `colourAt` gives a pixel's colour, or null for one that isn't drawn.
function piecesOf(side, colourAt) {
	const seen = new Uint8Array(side * side);
	const pieces = [];
	for (let start = 0; start < side * side; start++) {
		if (seen[start] || colourAt(start) === null) continue;
		const counts = new Map();
		const queue = [start];
		seen[start] = 1;
		let area = 0;
		while (queue.length > 0) {
			const at = queue.pop();
			const colour = colourAt(at);
			const key = colour.join();
			counts.set(key, { colour, count: (counts.get(key)?.count ?? 0) + 1 });
			area++;
			const x = at % side;
			for (const next of [x > 0 ? at - 1 : -1, x < side - 1 ? at + 1 : -1, at - side, at + side]) {
				if (next < 0 || next >= side * side || seen[next] || colourAt(next) === null) continue;
				seen[next] = 1;
				queue.push(next);
			}
		}
		if (area >= side * side * LEAST_PIECE) pieces.push({ area, colours: [...counts.values()].map(({ colour, count }) => [colour, count]) });
	}
	return pieces;
}

// Art -----------------------------------------------------------------------------------------------------------------

const DRAWN = 128;
// Darker than this is the outline, whatever its tint of navy or purple: a contrast with ink of under 1.7.
const isDark = (colour) => luminance(colour) < 0.043;

const art = new Map();

/**
 * What the art of an icon draws: { colours, ringed }. `colours` are the pixels that aren't its outline, with how many
 * there are of each, and `ringed` is how much of its edge is dark.
 */
export function readArt(name) {
	if (art.has(name)) return art.get(name);
	const file = path.join(ROOT, "assets", "source", "icons", `icon_${name}.png`);
	const { width, height, pixels } = decodePng(readFileSync(file), file);
	const colour = (at) => [0, 1, 2].map((part) => pixels[at * 4 + part] / 255);
	const drawn = (x, y) => x >= 0 && y >= 0 && x < width && y < height && pixels[(y * width + x) * 4 + 3] >= DRAWN;
	const counts = new Map();
	let edge = 0;
	let darkEdge = 0;
	for (let y = 0; y < height; y++) {
		for (let x = 0; x < width; x++) {
			if (!drawn(x, y)) continue;
			const here = colour(y * width + x);
			if (!isDark(here)) {
				// 16 steps of each part are plenty to tell bright from dark, and keep the list short.
				const rough = here.map((part) => Math.round(part * 15) / 15);
				const key = rough.join();
				counts.set(key, [rough, (counts.get(key)?.[1] ?? 0) + 1]);
			}
			const out = SIDES.find(([dx, dy]) => !drawn(x + dx, y + dy));
			if (!out) continue;
			edge++;
			// The very edge is blended with nothing, so look a little way in.
			const isOutline = (step) => {
				const [inX, inY] = [x - out[0] * step, y - out[1] * step];
				return drawn(inX, inY) && isDark(colour(inY * width + inX));
			};
			if ([0, 1, 2, 3].some(isOutline)) darkEdge++;
		}
	}
	const result = { colours: [...counts.values()], ringed: darkEdge / edge };
	art.set(name, result);
	return result;
}

const SIDES = [
	[-1, 0],
	[1, 0],
	[0, -1],
	[0, 1],
];
/** How much of an art icon's edge has to be dark for it to count as outlined right round. */
const RINGED = 0.9;

/** An art icon to judge, tinted. */
export function drawArt(name, tint = [1, 1, 1]) {
	const { colours, ringed } = readArt(name);
	const tinted = colours.map(([colour, count]) => [colour.map((part, i) => part * tint[i]), count]);
	const area = tinted.reduce((sum, [, count]) => sum + count, 0);
	return { pieces: [{ area, colours: tinted }], ringed: ringed >= RINGED };
}

/** An icon drawn from shapes to judge, at a size in design pixels. */
export const drawShapes = (shapes, size) => ({ pieces: piecesOfShapes(shapes), outline: shapeOutline(size) });

// Judging ---------------------------------------------------------------------------------------------------------------

const share = ({ area, colours }, against) =>
	colours.reduce((sum, [colour, count]) => sum + (contrast(colour, against) >= RATIOS.icon ? count : 0), 0) / area;

const mainColour = ({ colours }) => colours.reduce((most, next) => (next[1] > most[1] ? next : most))[0];

/**
 * The pieces of an icon that can't be seen on `behind` (a gradient's two ends, or one colour): [{ colour, against,
 * ratio, seen }], with its main colour, the colour behind that is worst for it and how much of the piece is seen there.
 * Over the 3D world (`behind` null), only an outline will do.
 */
export function judgeIcon({ pieces, outline = 0, ringed = false }, behind) {
	const faults = [];
	for (const piece of pieces) {
		const inOutline = (ringed || outline >= OUTLINE) && share(piece, INK) >= ENOUGH;
		if (inOutline && (ringed || behind === null)) continue;
		const colour = mainColour(piece);
		if (behind === null) {
			faults.push({ colour, against: null, ratio: 1, seen: 0 });
			continue;
		}
		const worst = along(behind)
			.filter((against) => !(inOutline && contrast(INK, against) >= RATIOS.icon))
			.map((against) => ({ against, seen: share(piece, against) }))
			.reduce((least, next) => (least === null || next.seen < least.seen ? next : least), null);
		if (worst === null || worst.seen >= ENOUGH) continue;
		faults.push({ colour, against: worst.against, ratio: contrast(colour, worst.against), seen: worst.seen });
	}
	return faults;
}
