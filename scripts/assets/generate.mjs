// Writes the models under assets/models from the lock file and the manifests.

import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";

import { ROOT, ScriptError } from "../lib.mjs";
import { formatJson, readLock, readSources } from "./kits.mjs";

const MODELS = path.join(ROOT, "assets", "models");
const SUFFIX = ".model.json";
const CELL_STUDS = 4;
const TOLERANCE_STUDS = 0.02;
// Neon renders brighter than its colour, so this is how much of the glow_tint's brightness to keep.
const GLOW_BRIGHTNESS = 0.6;
const ROLES = ["Body", "Tint", "Glow", "Spin", "Bob"];
const IDENTITY = [1, 0, 0, 0, 1, 0, 0, 0, 1];

// Blender is +Z up with the front at -Y. Roblox is +Y up with the front at -Z. Roblox's own FBX import ends up with
// this mapping, and checkBounds makes sure of it for every model.
const toRoblox = ([x, y, z]) => [-x, z, y];

const round = (value) => Math.round(value * 1e5) / 1e5 + 0;
const sameNumber = (a, b) => Math.abs(a - b) <= TOLERANCE_STUDS;

/** The part's role: its name, without the number Blender or the artist adds to tell several apart. */
function roleOf(name, part) {
	const role = part.name.replace(/[._]?\d+$/, "");
	if (!ROLES.includes(role)) {
		throw new ScriptError(`${name} has an object called ${part.name}. Objects must be named ${ROLES.join(", ")}.`);
	}
	return role;
}

/** Compares the meshes with the bounds in the manifest, to catch a wrong scale, axis or origin. */
function checkBounds(name, manifest, parts) {
	for (const part of parts) {
		const rotation = part.cframe.slice(3);
		if (!rotation.every((value, i) => Math.abs(value - IDENTITY[i]) < 1e-4)) {
			throw new ScriptError(`${name}.${part.name} came back rotated. Apply rotations before exporting.`);
		}
	}
	const edge = (pick, sign) =>
		[0, 1, 2].map((axis) => pick(...parts.map((part) => part.cframe[axis] + (sign * part.size[axis]) / 2)));
	const actual = [edge(Math.min, -1), edge(Math.max, 1)];
	const corners = [toRoblox(manifest.bounds_studs.min), toRoblox(manifest.bounds_studs.max)];
	const expected = [Math.min, Math.max].map((pick) => [0, 1, 2].map((axis) => pick(corners[0][axis], corners[1][axis])));
	if (!actual.flat().every((value, i) => sameNumber(value, expected.flat()[i]))) {
		const show = (bounds) => bounds.map((corner) => corner.map((value) => value.toFixed(2)).join(", ")).join(" to ");
		throw new ScriptError(`${name} spans ${show(actual)} in Roblox, but its manifest says ${show(expected)}.`);
	}
}

function checkObjects(name, manifest, parts) {
	const listed = Object.keys(manifest.objects).sort().join(", ");
	const imported = parts.map((part) => part.name).sort().join(", ");
	if (listed !== imported) throw new ScriptError(`${name} has the objects ${imported}, but its manifest lists ${listed}.`);
}

/** Scaling red, green and blue alike changes a colour's brightness (its HSV value), but not its hue or saturation. */
const color = (hex, brightness) =>
	[1, 3, 5].map((at) => round((parseInt(hex.slice(at, at + 2), 16) / 255) * brightness));

/** Attributes for the optional manifest fields that say where other things meet the model. */
function joinAttributes(manifest) {
	const { output_cells_x_studs: outputs, tray_deck_z_studs: tray, upper_belt_base_offset_studs: upper } = manifest;
	const { tile_studs: tile, stack_height_studs: stack } = manifest;
	const attributes = {};
	if (outputs) {
		const xs = outputs.map((x) => toRoblox([x, 0, 0])[0] + 0).sort((a, b) => a - b);
		attributes.OutputCellsX = xs.join(",");
	}
	if (tray !== undefined) attributes.TrayDeckY = tray;
	if (upper !== undefined) attributes.UpperBeltY = upper;
	if (tile) attributes.TileSize = { Vector3: toRoblox(tile).map((value) => Math.abs(value)) };
	if (stack !== undefined) attributes.StackHeight = stack;
	return attributes;
}

function partInstance(name, manifest, part) {
	const role = roleOf(name, part);
	const object = manifest.objects[part.name];
	const isItem = name.startsWith("item_");
	const attributes = { Role: role };
	const properties = {
		Anchored: true,
		CFrame: part.cframe,
		CanCollide: false,
		CanQuery: false,
		CanTouch: false,
		CastShadow: !isItem && role !== "Glow",
		CollisionFidelity: "Box",
		// The mesh's own size. Without it, Roblox takes it to be 1 stud and draws the mesh far too big.
		InitialSize: part.size,
		Color: [1, 1, 1], // Any other colour would tint the vertex colours, which is up to the game for a Tint part.
		Material: "SmoothPlastic",
		MeshId: part.meshId,
		RenderFidelity: isItem ? "Performance" : "Automatic",
		Size: part.size,
	};
	if (object.transparency !== undefined) {
		const { transparency } = object;
		if (typeof transparency !== "number" || !(transparency >= 0 && transparency < 1)) {
			throw new ScriptError(`${name}.${part.name} has a transparency of ${transparency}. It has to be from 0 to under 1.`);
		}
		if (transparency > 0) properties.Transparency = transparency;
	}
	if (role === "Glow") {
		if (!manifest.glow_tint) throw new ScriptError(`${name} has a Glow object, but no glow_tint in its manifest.`);
		properties.Color = color(manifest.glow_tint, GLOW_BRIGHTNESS);
		properties.Material = "Neon";
	}
	if (role === "Spin" || role === "Bob") {
		// The pivot is where the artist put the object's origin, so pivoting the part turns it about its spindle.
		const pivot = toRoblox(object.origin_studs);
		properties.PivotOffset = [...pivot.map((value, axis) => round(value - part.cframe[axis])), ...IDENTITY];
	}
	const axis = (values) => ({ Vector3: toRoblox(values).map(round) });
	if (role === "Spin") {
		if (!object.spin_axis_local) throw new ScriptError(`${name}.${part.name} has no spin_axis_local in its manifest.`);
		attributes.SpinAxis = axis(object.spin_axis_local);
	}
	if (role === "Bob") {
		const range = object.bob_offset_range_studs;
		if (!object.bob_axis_local || !range) {
			throw new ScriptError(`${name}.${part.name} needs bob_axis_local and bob_offset_range_studs in its manifest.`);
		}
		attributes.BobAxis = axis(object.bob_axis_local);
		attributes.BobMin = range[0];
		attributes.BobMax = range[1];
	}
	return { name: part.name, className: "MeshPart", properties, attributes };
}

function modelInstance({ name, kit, sha256, manifest }, parts) {
	checkObjects(name, manifest, parts);
	checkBounds(name, manifest, parts);
	const [x, z] = manifest.footprint_studs;
	return {
		className: "Model",
		properties: {
			WorldPivotData: { OptionalCFrame: { position: [0, 0, 0], orientation: [[1, 0, 0], [0, 1, 0], [0, 0, 1]] } },
		},
		attributes: {
			Kit: kit,
			FootprintX: round(x / CELL_STUDS),
			FootprintZ: round(z / CELL_STUDS),
			SourceHash: sha256,
			...joinAttributes(manifest),
		},
		children: parts.map((part) => partInstance(name, manifest, part)),
	};
}

export function generateModels() {
	const lock = readLock();
	const files = new Map();
	for (const source of readSources()) {
		const entry = lock[source.name];
		if (entry?.sha256 !== source.sha256 || !entry.parts) {
			throw new ScriptError(`${source.name} isn't uploaded and imported yet. Run: node scripts/assets.mjs all`);
		}
		files.set(source.name + SUFFIX, formatJson(modelInstance(source, entry.parts)));
	}
	mkdirSync(MODELS, { recursive: true });
	for (const file of readdirSync(MODELS)) {
		if (file.endsWith(SUFFIX) && !files.has(file)) rmSync(path.join(MODELS, file));
	}
	let written = 0;
	for (const [name, text] of files) {
		const file = path.join(MODELS, name);
		if (existsSync(file) && readFileSync(file, "utf8").replaceAll("\r\n", "\n") === text) continue;
		writeFileSync(file, text);
		written++;
	}
	console.log(`Models: ${files.size} in total, ${written} written.`);
}
