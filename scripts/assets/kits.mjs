// Reads the kits under assets/source, and reads and writes the lock file.

import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import path from "node:path";

import { ROOT, ScriptError } from "../lib.mjs";

const SOURCE = path.join(ROOT, "assets", "source");
export const ICONS = path.join(SOURCE, "icons");
const LOCK = path.join(ROOT, "assets", "assets.lock.json");
export const NAME = /^[a-z][a-z0-9_]*$/;

const relative = (file) => path.relative(ROOT, file).replaceAll("\\", "/");

function readKit(kit) {
	const dir = path.join(SOURCE, kit);
	const manifestFile = path.join(dir, "manifest.json");
	if (!existsSync(manifestFile)) throw new ScriptError(`${relative(manifestFile)} is missing.`);
	const { assets } = JSON.parse(readFileSync(manifestFile, "utf8"));

	const exported = path.join(dir, "export");
	const unlisted = new Set(
		readdirSync(exported, { recursive: true })
			.filter((file) => /\.fbx$/i.test(file))
			.map((file) => path.join(exported, file)),
	);
	const sources = assets.map((manifest) => {
		if (!NAME.test(manifest.id)) throw new ScriptError(`${relative(manifestFile)}: "${manifest.id}" isn't a valid id.`);
		const file = path.join(dir, manifest.files.fbx);
		if (!unlisted.delete(file)) throw new ScriptError(`${relative(manifestFile)} lists ${relative(file)}, which is missing.`);
		const sha256 = createHash("sha256").update(readFileSync(file)).digest("hex");
		return { name: manifest.id, kit, file, sha256, manifest };
	});
	if (unlisted.size > 0) {
		throw new ScriptError(`${relative(manifestFile)} doesn't list ${[...unlisted].map(relative).join(", ")}.`);
	}
	return sources;
}

/** Every asset of every kit, as { name, kit, file, sha256, manifest }. */
export function readSources() {
	const kits = readdirSync(SOURCE, { withFileTypes: true }).filter(
		(entry) => entry.isDirectory() && path.join(SOURCE, entry.name) !== ICONS,
	);
	const byName = new Map();
	for (const source of kits.flatMap((entry) => readKit(entry.name))) {
		const other = byName.get(source.name);
		if (other) throw new ScriptError(`Both ${other.kit} and ${source.kit} have an asset called ${source.name}.`);
		byName.set(source.name, source);
	}
	return [...byName.values()];
}

/** Formats JSON with tabs, keeping lists of numbers on one line. */
export function formatJson(value) {
	const text = JSON.stringify(value, null, "\t");
	return text.replace(/\[[-+.\de,\s]+\]/g, (list) => list.replace(/\s+/g, "").replaceAll(",", ", ")) + "\n";
}

export function readLock() {
	return existsSync(LOCK) ? JSON.parse(readFileSync(LOCK, "utf8")) : {};
}

export function writeLock(lock) {
	const sorted = Object.fromEntries(Object.entries(lock).sort(([a], [b]) => (a < b ? -1 : 1)));
	writeFileSync(LOCK, formatJson(sorted));
}
