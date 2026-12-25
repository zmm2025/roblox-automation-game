// Shared by the scripts in this folder.

import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { StudioError } from "../tools/studio/client.mjs";
import { LeftAloneError } from "../tools/studio/desktop.mjs";

export const ROOT = fileURLToPath(new URL("..", import.meta.url));
export const BUILD = path.join(ROOT, "build");
export const PLACE = path.join(BUILD, "Deepbelt.rbxl");

export class ScriptError extends Error {}

const PATH = [path.join(os.homedir(), ".rokit", "bin"), process.env.PATH].join(path.delimiter);

/** Runs a command from the repo root, showing its output. Throws if it fails. */
export function run(command, args, { cwd = ROOT } = {}) {
	console.log(`> ${command} ${args.join(" ")}`);
	// PATH is spelled Path on Windows, and a copy of process.env loses its case-insensitivity.
	const env = { ...process.env };
	for (const key of Object.keys(env)) if (key.toUpperCase() === "PATH") delete env[key];
	const result = spawnSync(command, args, { cwd, stdio: "inherit", env: { ...env, PATH } });
	if (result.error?.code === "ENOENT") throw new ScriptError(`${command} isn't installed. Run: rokit install`);
	if (result.error) throw result.error;
	if (result.signal) throw new ScriptError(`${command} was stopped by ${result.signal}.`);
	if (result.status !== 0) throw new ScriptError(`${command} failed (exit code ${result.status}).`);
}

/** How long to wait before each new try of a download, in seconds. */
const TRY_AGAIN = [5, 15, 30];

function sleep(seconds) {
	Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, seconds * 1000);
}

/** Does something that downloads, and tries again a few times if it fails: one lost connection isn't a failed check. */
export function download(what, attempt, { waits = TRY_AGAIN, wait = sleep } = {}) {
	for (const seconds of waits) {
		try {
			return attempt();
		} catch (error) {
			console.log(`${what}: ${error.message} Trying again in ${seconds} s.`);
			wait(seconds);
		}
	}
	return attempt();
}

/** Runs wally install, unless the packages are already the ones wally.lock asks for. */
export function installPackages() {
	mkdirSync(BUILD, { recursive: true });
	const stamp = path.join(BUILD, "wally.stamp");
	const inputs = ["wally.toml", "wally.lock"].map((file) => readFileSync(path.join(ROOT, file), "utf8"));
	const hash = createHash("sha256").update(inputs.join("\0").replaceAll("\r\n", "\n")).digest("hex");
	const present = ["Packages", "ServerPackages"].every((dir) => existsSync(path.join(ROOT, dir)));
	if (present && existsSync(stamp) && readFileSync(stamp, "utf8") === hash) return;
	download("Packages", () => run("wally", ["install"]));
	writeFileSync(stamp, hash);
}

/** Turns network.blink into build/net, which the place and the unit tests need. */
export function generateNet() {
	mkdirSync(path.join(BUILD, "net"), { recursive: true });
	run("blink", ["src/shared/net/network.blink", "--yes", "--quiet"]);
	limitMessages(path.join(BUILD, "net", "Server.luau"));
}

/** Makes the server ask server/sim/Flood before it reads each message, as Blink has no limit of its own. */
function limitMessages(file) {
	const loop = /^\twhile \(RecieveCursor < Size\) do\r?\n/gm;
	const handler = /^\w+\.OnServerEvent:Connect\(function\(Player: Player, Buffer: buffer, .*\)\r?\n/gm;
	const services = 'local RunService = game:GetService("RunService")\n';
	const source = readFileSync(file, "utf8");
	// One for each kind of remote.
	const isKnown = source.match(loop)?.length === 2 && source.match(handler)?.length === 2;
	if (!isKnown || source.split(services).length !== 2) {
		throw new ScriptError("Blink's output has changed: limitMessages in scripts/lib.mjs has to match it.");
	}
	const flood = 'local Flood = require(game:GetService("ServerScriptService").Server.sim.Flood)\n';
	writeFileSync(
		file,
		source
			.replace(services, services + flood)
			// A changed client can send anything, and reading what isn't a buffer would raise an error each time.
			.replace(
				handler,
				(start) => `${start}\tif typeof(Buffer) ~= "buffer" then\n\t\tFlood.allows(Player)\n\t\treturn\n\tend\n`,
			)
			.replace(loop, (start) => `${start}\t\tif not Flood.allows(Player) then\n\t\t\treturn\n\t\tend\n`),
	);
}

export function buildPlace() {
	installPackages();
	generateNet();
	run("rojo", ["build", "-o", path.relative(ROOT, PLACE)]);
}

/** Reads a tool's version from rokit.toml. */
export function toolVersion(tool) {
	const match = readFileSync(path.join(ROOT, "rokit.toml"), "utf8").match(new RegExp(`^${tool} = ".*@(.*)"`, "m"));
	if (!match) throw new ScriptError(`${tool} isn't in rokit.toml.`);
	return match[1];
}

/** Runs a script's main function, printing expected failures without a stack trace. */
export async function main(body) {
	try {
		await body();
	} catch (error) {
		if (error instanceof LeftAloneError) {
			console.error(error.message);
			process.exitCode = error.exitCode;
			return;
		}
		if (!(error instanceof ScriptError) && !(error instanceof StudioError)) throw error;
		console.error(`error: ${error.message}`);
		process.exitCode = 1;
	}
}
