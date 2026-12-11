// Runs the simulated player, several at once.

import { spawn } from "node:child_process";
import { mkdirSync, readFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";

import { BUILD, ROOT, ScriptError } from "../../scripts/lib.mjs";

export const FOLDER = path.join(BUILD, "balance");
export const PERSONAS = ["active", "casual", "idle"];

function lune(args) {
	process.env.PATH = [path.join(os.homedir(), ".rokit", "bin"), process.env.PATH].join(path.delimiter);
	return new Promise((resolve, reject) => {
		const child = spawn("lune", args, { cwd: ROOT, stdio: ["ignore", "ignore", "pipe"] });
		let problem = "";
		child.stderr.on("data", (text) => (problem += text));
		child.on("error", (error) => {
			reject(error.code === "ENOENT" ? new ScriptError("lune isn't installed. Run: rokit install") : error);
		});
		child.on("close", (code) => {
			if (code === 0) resolve();
			else reject(new ScriptError(`The simulated player failed (exit code ${code}).\n${problem}`));
		});
	});
}

/** Lune writes an empty list as {}. */
function lists(value) {
	if (!value || typeof value !== "object") return value;
	if (Object.keys(value).length === 0) return [];
	for (const [key, inner] of Object.entries(value)) value[key] = lists(inner);
	return value;
}

/** Reads the report of a game. */
export const load = (file) => lists(JSON.parse(readFileSync(file, "utf8")));

/**
 * Plays one game, and returns its report. With `layouts`, it also draws the floors. With `lastLayer`, it stops on
 * breaking through from that layer.
 */
export async function play(persona, seed, { layouts = false, lastLayer } = {}) {
	mkdirSync(FOLDER, { recursive: true });
	const base = path.join(FOLDER, `${persona}-${seed}`);
	const more = [layouts ? `${base}-floor` : "-", ...(lastLayer ? [String(lastLayer)] : [])];
	await lune(["run", "tools/balance/play", persona, String(seed), `${base}.json`, ...more]);
	return load(`${base}.json`);
}

/** Plays many games, a few at a time, and returns their reports in the same order. */
export async function playAll(games) {
	const reports = [];
	let next = 0;
	const worker = async () => {
		while (next < games.length) {
			const index = next++;
			reports[index] = await play(...games[index]);
		}
	};
	await Promise.all(Array.from({ length: Math.min(games.length, os.availableParallelism()) }, worker));
	return reports;
}
