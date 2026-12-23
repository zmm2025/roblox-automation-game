// Writes src/shared/content/HitShapes.luau: a few boxes per building model, close round what can be seen of it, which
// the game tests the pointer's ray against to tell which building it's on. Made from the FBX files under
// assets/source, so they follow the art when it changes. See assets/README.md.

import { readFileSync, writeFileSync } from "node:fs";
import path from "node:path";

import { ROOT, ScriptError } from "../lib.mjs";
import { readMeshes } from "./fbx.mjs";
import { readSources } from "./kits.mjs";

const OUTPUT = path.join(ROOT, "src", "shared", "content", "HitShapes.luau");
const VISUALS = path.join(ROOT, "src", "shared", "content", "Visuals.luau");
// How fine the grid is that the shape is measured on, in studs.
const VOXEL = 0.2;
// At most this many boxes per model, and a split has to take away at least this much of the first box's volume.
const MOST_BOXES = 5;
const LEAST_GAIN = 0.03;

// FBX, as Blender writes it with axis_forward -Z and axis_up Y, is +Y up with the front at +Z. Roblox is +Y up with
// the front at -Z: half a turn about Y. checkBounds in generate.mjs holds the same to the manifests.
const toRoblox = ([x, y, z]) => [-x, y, -z];

/** The building models: every model a building in Visuals.buildings is drawn from. */
function buildingModels() {
	const text = readFileSync(VISUALS, "utf8");
	const start = text.indexOf("buildings = {");
	if (start < 0) throw new ScriptError("Visuals.luau has no buildings table.");
	let depth = 0;
	let end = start;
	for (let i = text.indexOf("{", start); i < text.length; i++) {
		if (text[i] === "{") depth++;
		if (text[i] === "}" && --depth === 0) {
			end = i;
			break;
		}
	}
	const block = text.slice(start, end);
	return [...new Set([...block.matchAll(/(?:model|left|right|segment|top|\[\d+\])\s*=\s*"([a-z0-9_]+)"/g)].map((m) => m[1]))];
}

/** Which cells of a grid round the triangles are inside the model or on its surface. */
function voxelize(triangles) {
	const points = triangles.flat();
	const low = [0, 1, 2].map((axis) => Math.min(...points.map((p) => p[axis])) - VOXEL);
	const high = [0, 1, 2].map((axis) => Math.max(...points.map((p) => p[axis])) + VOXEL);
	const count = [0, 1, 2].map((axis) => Math.ceil((high[axis] - low[axis]) / VOXEL) + 1);
	const [nx, ny, nz] = count;
	const index = (x, y, z) => (z * ny + y) * nx + x;
	const surface = new Uint8Array(nx * ny * nz);
	// How far the surface in each cell reaches, so the boxes fit the model and not the grid.
	const least = new Float64Array(nx * ny * nz * 3).fill(Infinity);
	const most = new Float64Array(nx * ny * nz * 3).fill(-Infinity);
	const mark = (p) => {
		const cell = [0, 1, 2].map((axis) => Math.floor((p[axis] - low[axis]) / VOXEL));
		const at = index(cell[0], cell[1], cell[2]);
		surface[at] = 1;
		for (let axis = 0; axis < 3; axis++) {
			least[at * 3 + axis] = Math.min(least[at * 3 + axis], p[axis]);
			most[at * 3 + axis] = Math.max(most[at * 3 + axis], p[axis]);
		}
	};
	for (const [a, b, c] of triangles) {
		const longest = Math.max(...[[a, b], [b, c], [c, a]].map(([p, q]) => Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2])));
		const steps = Math.max(1, Math.ceil(longest / (VOXEL / 3)));
		for (let i = 0; i <= steps; i++) {
			for (let j = 0; i + j <= steps; j++) {
				const u = i / steps;
				const v = j / steps;
				mark([0, 1, 2].map((axis) => a[axis] + (b[axis] - a[axis]) * u + (c[axis] - a[axis]) * v));
			}
		}
	}
	// What can be reached from outside without crossing the surface is outside; the rest is the model.
	const outside = new Uint8Array(nx * ny * nz);
	const queue = [index(0, 0, 0)];
	outside[queue[0]] = 1;
	while (queue.length > 0) {
		const at = queue.pop();
		const x = at % nx;
		const y = Math.floor(at / nx) % ny;
		const z = Math.floor(at / (nx * ny));
		for (const [dx, dy, dz] of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) {
			const [px, py, pz] = [x + dx, y + dy, z + dz];
			if (px < 0 || py < 0 || pz < 0 || px >= nx || py >= ny || pz >= nz) continue;
			const next = index(px, py, pz);
			if (!outside[next] && !surface[next]) {
				outside[next] = 1;
				queue.push(next);
			}
		}
	}
	const solid = new Uint8Array(nx * ny * nz);
	for (let i = 0; i < solid.length; i++) solid[i] = outside[i] ? 0 : 1;
	return { solid, surface, least, most, count, low, index };
}

const volume = (box) => (box.max[0] - box.min[0]) * (box.max[1] - box.min[1]) * (box.max[2] - box.min[2]);

/** The smallest box, in cells, round the model's cells inside `within`, or nil when there are none. */
function tighten(grid, within) {
	const lo = [Infinity, Infinity, Infinity];
	const hi = [-Infinity, -Infinity, -Infinity];
	const min = [Infinity, Infinity, Infinity];
	const max = [-Infinity, -Infinity, -Infinity];
	for (let z = within.lo[2]; z < within.hi[2]; z++) {
		for (let y = within.lo[1]; y < within.hi[1]; y++) {
			for (let x = within.lo[0]; x < within.hi[0]; x++) {
				const at = grid.index(x, y, z);
				if (!grid.solid[at]) continue;
				const cell = [x, y, z];
				for (let axis = 0; axis < 3; axis++) {
					lo[axis] = Math.min(lo[axis], cell[axis]);
					hi[axis] = Math.max(hi[axis], cell[axis] + 1);
					const start = grid.low[axis] + cell[axis] * VOXEL;
					const surface = grid.surface[at];
					min[axis] = Math.min(min[axis], surface ? grid.least[at * 3 + axis] : start);
					max[axis] = Math.max(max[axis], surface ? grid.most[at * 3 + axis] : start + VOXEL);
				}
			}
		}
	}
	return lo[0] === Infinity ? null : { lo, hi, min, max };
}

/** The split of one box, across one axis, that leaves the least volume in the two tight boxes either side. */
function bestSplit(grid, box) {
	let best = null;
	for (let axis = 0; axis < 3; axis++) {
		for (let at = box.lo[axis] + 1; at < box.hi[axis]; at++) {
			const below = { lo: [...box.lo], hi: [...box.hi] };
			const above = { lo: [...box.lo], hi: [...box.hi] };
			below.hi[axis] = at;
			above.lo[axis] = at;
			const a = tighten(grid, below);
			const b = tighten(grid, above);
			if (!a || !b) continue;
			const gain = volume(box) - volume(a) - volume(b);
			if (!best || gain > best.gain) best = { gain, parts: [a, b] };
		}
	}
	return best;
}

/**
 * Up to MOST_BOXES boxes that between them hold every part of the model: one round it all, split again and again
 * where a split takes away the most empty space, while that's worth doing.
 */
function fitBoxes(grid) {
	const whole = tighten(grid, { lo: [0, 0, 0], hi: grid.count });
	let boxes = [whole];
	const splits = new Map([[whole, bestSplit(grid, whole)]]);
	while (boxes.length < MOST_BOXES) {
		let pick = null;
		for (const box of boxes) {
			const split = splits.get(box);
			if (split && (!pick || split.gain > splits.get(pick).gain)) pick = box;
		}
		if (!pick || splits.get(pick).gain < LEAST_GAIN * volume(whole)) break;
		const [a, b] = splits.get(pick).parts;
		boxes = boxes.filter((box) => box !== pick).concat([a, b]);
		splits.set(a, bestSplit(grid, a));
		splits.set(b, bestSplit(grid, b));
	}
	return boxes;
}

/** A model's boxes in Roblox's space, in studs, as { min, max }, biggest first. */
function shapeOf(source) {
	const { meshes } = readMeshes(source.file);
	const triangles = meshes.flatMap((mesh) => {
		const seen = source.manifest.objects?.[mesh.name]?.transparency ?? 0;
		return seen >= 0.95 ? [] : mesh.triangles;
	});
	if (triangles.length === 0) throw new ScriptError(`${source.name} has no triangles that can be seen.`);
	const grid = voxelize(triangles.map((triangle) => triangle.map(toRoblox)));
	const studs = (value) => Math.round(value * 100) / 100;
	return fitBoxes(grid)
		.sort((a, b) => volume(b) - volume(a))
		.map((box) => ({ min: box.min.map(studs), max: box.max.map(studs) }));
}

const number = (value) => (Object.is(value, -0) ? 0 : value).toString();
const vector = (v) => `{ ${v.map(number).join(", ")} }`;

/** The Luau module, from each model's boxes. */
function render(shapes) {
	const lines = [
		"--!strict",
		"-- Generated by `node scripts/assets.mjs hitshapes` from the models under assets/source. Don't edit it.",
		"--",
		"-- A few boxes round what can be seen of each building model, in the model's own space in studs (+Y up, the front",
		"-- at -Z, the origin in the middle of the footprint on the floor). The pointer's ray is tested against these to tell",
		"-- which building it's on, since a mesh can only be ray-tested by its box.",
		"",
		"export type Box = { min: { number }, max: { number } }",
		"",
		"local HitShapes: { [string]: { Box } } = {",
	];
	for (const [name, boxes] of shapes) {
		lines.push(`\t${name} = {`);
		for (const box of boxes) lines.push(`\t\t{ min = ${vector(box.min)}, max = ${vector(box.max)} },`);
		lines.push("\t},");
	}
	lines.push("}", "", "return HitShapes", "");
	return lines.join("\n");
}

function build() {
	const byName = new Map(readSources().map((source) => [source.name, source]));
	const shapes = [];
	for (const name of buildingModels().sort()) {
		const source = byName.get(name);
		if (!source) throw new ScriptError(`Visuals.luau draws a building from ${name}, which no kit has.`);
		shapes.push([name, shapeOf(source)]);
	}
	return render(shapes);
}

/** Writes HitShapes.luau. */
export function writeHitShapes() {
	writeFileSync(OUTPUT, build());
	console.log(`Wrote ${path.relative(ROOT, OUTPUT)}.`);
}

/** Fails if HitShapes.luau isn't what the models make now. */
export function checkHitShapes() {
	if (readFileSync(OUTPUT, "utf8").replaceAll("\r\n", "\n") !== build()) {
		throw new ScriptError("HitShapes.luau is out of date with the models. Run node scripts/assets.mjs hitshapes.");
	}
	console.log("HitShapes.luau matches the models.");
}
