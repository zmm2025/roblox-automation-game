// Reads the meshes out of a binary FBX file, as Blender writes them: each mesh object's triangles, in Blender's space.

import { readFileSync } from "node:fs";
import { inflateSync } from "node:zlib";

import { ScriptError } from "../lib.mjs";

const MAGIC = "Kaydara FBX Binary  \0";

/** The tree of records in the file: { name, props, children }. */
function parse(buffer, file) {
	if (buffer.toString("latin1", 0, MAGIC.length) !== MAGIC) throw new ScriptError(`${file} is not a binary FBX file.`);
	const version = buffer.readUInt32LE(23);
	const wide = version >= 7500;
	let at = 27;
	const readUInt = () => {
		const value = wide ? Number(buffer.readBigUInt64LE(at)) : buffer.readUInt32LE(at);
		at += wide ? 8 : 4;
		return value;
	};
	const array = (size, read) => {
		const length = buffer.readUInt32LE(at);
		const encoding = buffer.readUInt32LE(at + 4);
		const stored = buffer.readUInt32LE(at + 8);
		at += 12;
		let data = buffer.subarray(at, at + stored);
		at += stored;
		if (encoding === 1) data = inflateSync(data);
		const values = new Array(length);
		for (let i = 0; i < length; i++) values[i] = read(data, i * size);
		return values;
	};
	const property = () => {
		const type = String.fromCharCode(buffer[at]);
		at += 1;
		let value;
		switch (type) {
			case "Y":
				value = buffer.readInt16LE(at);
				at += 2;
				break;
			case "C":
				value = buffer[at] !== 0;
				at += 1;
				break;
			case "I":
				value = buffer.readInt32LE(at);
				at += 4;
				break;
			case "F":
				value = buffer.readFloatLE(at);
				at += 4;
				break;
			case "D":
				value = buffer.readDoubleLE(at);
				at += 8;
				break;
			case "L":
				value = buffer.readBigInt64LE(at);
				at += 8;
				break;
			case "f":
				value = array(4, (data, i) => data.readFloatLE(i));
				break;
			case "d":
				value = array(8, (data, i) => data.readDoubleLE(i));
				break;
			case "i":
				value = array(4, (data, i) => data.readInt32LE(i));
				break;
			case "l":
				value = array(8, (data, i) => data.readBigInt64LE(i));
				break;
			case "b":
				value = array(1, (data, i) => data[i] !== 0);
				break;
			case "S":
			case "R": {
				const length = buffer.readUInt32LE(at);
				at += 4;
				const bytes = buffer.subarray(at, at + length);
				at += length;
				value = type === "S" ? bytes.toString("utf8") : bytes;
				break;
			}
			default:
				throw new ScriptError(`${file} has a property of an unknown type ${type}.`);
		}
		return value;
	};
	const record = () => {
		const end = readUInt();
		const count = readUInt();
		readUInt();
		const nameLength = buffer[at];
		at += 1;
		const name = buffer.toString("latin1", at, at + nameLength);
		at += nameLength;
		if (end === 0) return null;
		const props = [];
		for (let i = 0; i < count; i++) props.push(property());
		const children = [];
		while (at < end) {
			const child = record();
			if (child === null) break;
			children.push(child);
		}
		at = end;
		return { name, props, children };
	};
	const top = [];
	while (at < buffer.length - 160) {
		const child = record();
		if (child === null) break;
		top.push(child);
	}
	return top;
}

const find = (node, name) => node.children.find((child) => child.name === name);

/** A model's Properties70 value by name, or the default. */
function vector(model, name, fallback) {
	const properties = find(model, "Properties70");
	const entry = properties?.children.find((p) => p.props[0] === name);
	return entry ? entry.props.slice(4, 7) : fallback;
}

const DEGREES = Math.PI / 180;

/** Turns a point by Euler angles in degrees, X then Y then Z, as FBX's default rotation order does. */
function rotate([x, y, z], [rx, ry, rz]) {
	const [cx, sx, cy, sy, cz, sz] = [rx, ry, rz].flatMap((angle) => [Math.cos(angle * DEGREES), Math.sin(angle * DEGREES)]);
	[y, z] = [y * cx - z * sx, y * sx + z * cx];
	[x, z] = [x * cy + z * sy, -x * sy + z * cy];
	[x, y] = [x * cz - y * sz, x * sz + y * cz];
	return [x, y, z];
}

/**
 * Each mesh object in an FBX file: its name and its triangles, as [a, b, c] points in Blender's space (+Z up, front
 * at -Y), in studs. The file must hold only mesh objects at the top level, as the kits' scripts export them.
 */
export function readMeshes(file) {
	const top = parse(readFileSync(file), file);
	const objects = top.find((node) => node.name === "Objects");
	const connections = top.find((node) => node.name === "Connections");
	if (!objects || !connections) throw new ScriptError(`${file} has no objects.`);
	const geometries = new Map();
	const models = new Map();
	for (const node of objects.children) {
		if (node.name === "Geometry") geometries.set(node.props[0], node);
		if (node.name === "Model") models.set(node.props[0], node);
	}
	// Blender writes a mesh's geometry as a child of its model.
	const geometryOf = new Map();
	const parentOf = new Map();
	for (const link of connections.children) {
		const [kind, child, parent] = link.props;
		if (kind !== "OO") continue;
		if (geometries.has(child) && models.has(parent)) geometryOf.set(parent, geometries.get(child));
		if (models.has(child) && models.has(parent)) parentOf.set(child, parent);
	}
	const meshes = [];
	for (const [id, model] of models) {
		const geometry = geometryOf.get(id);
		if (!geometry) continue;
		if (parentOf.has(id)) throw new ScriptError(`${file} has a mesh inside another object. Export them unparented.`);
		const translation = vector(model, "Lcl Translation", [0, 0, 0]);
		const rotation = vector(model, "Lcl Rotation", [0, 0, 0]);
		const scaling = vector(model, "Lcl Scaling", [1, 1, 1]);
		const preRotation = vector(model, "PreRotation", [0, 0, 0]);
		const vertices = find(geometry, "Vertices").props[0];
		const indices = find(geometry, "PolygonVertexIndex").props[0];
		// FBX space is +Y up with the front at +Z after Blender's export with axis_forward -Z and axis_up Y; the
		// object's own transform takes its points there. Units are centimetres: Blender writes a scale of 100 or 1.
		const place = (i) => {
			let point = [vertices[i * 3] * scaling[0], vertices[i * 3 + 1] * scaling[1], vertices[i * 3 + 2] * scaling[2]];
			point = rotate(rotate(point, rotation), preRotation);
			return [point[0] + translation[0], point[1] + translation[1], point[2] + translation[2]];
		};
		const triangles = [];
		let polygon = [];
		for (const raw of indices) {
			polygon.push(raw < 0 ? ~raw : raw);
			if (raw < 0) {
				for (let k = 1; k + 1 < polygon.length; k++) {
					triangles.push([place(polygon[0]), place(polygon[k]), place(polygon[k + 1])]);
				}
				polygon = [];
			}
		}
		const name = model.props[1].split("\0")[0];
		meshes.push({ name, triangles });
	}
	const settings = find(top.find((node) => node.name === "GlobalSettings"), "Properties70");
	const setting = (name) => settings.children.find((p) => p.props[0] === name)?.props[4];
	return { meshes, unitScale: setting("UnitScaleFactor") ?? 1, upAxis: setting("UpAxis"), frontAxis: setting("FrontAxis") };
}
