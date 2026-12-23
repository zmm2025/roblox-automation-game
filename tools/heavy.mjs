// Runs one CPU-heavy command at a time across every checkout on this PC, at below-normal priority, so the owner's PC
// stays usable while several sessions work.
//
//   node tools/heavy.mjs node scripts/check.mjs
//
// Commands run in the order they were asked for. This waits for its turn, runs the command in the current folder with
// its output passed straight through, and exits with the command's exit code. While it waits it says where it stands in
// the line, at most once a minute.
//
// Everyone waiting keeps a file in the line folder, named after when it came and its process id. Only the first in line
// may take the turn. One whose process has ended has left the line, and a turn left by one is taken over.
import { spawn } from "node:child_process";
import { mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";

const DIR = path.join(os.tmpdir(), "deepbelt-heavy.lock");
const INFO = path.join(DIR, "owner.json");
const LINE = path.join(os.tmpdir(), "deepbelt-heavy.line");
const POLL_MS = 2000;
const SAY_MS = 60 * 1000;

const [command, ...args] = process.argv.slice(2);
if (!command) {
	console.error("usage: node heavy.mjs <command> [args...]");
	process.exit(2);
}

const me = { pid: process.pid, cwd: process.cwd(), command: [command, ...args].join(" ") };
// The time comes first and always has the same number of digits, so the names sort into the order people came in.
const place = path.join(LINE, `${Date.now()}-${process.pid}.json`);

function alive(pid) {
	try {
		process.kill(pid, 0);
		return true;
	} catch (error) {
		return error.code === "EPERM";
	}
}

function read(file) {
	try {
		return JSON.parse(readFileSync(file, "utf8"));
	} catch {
		return null;
	}
}

/** The files of those ahead of this command, first in line first. Those of processes that ended are cleared away. */
function ahead() {
	return readdirSync(LINE)
		.filter((name) => name.endsWith(".json") && name < path.basename(place))
		.sort()
		.map((name) => path.join(LINE, name))
		.filter((file) => {
			if (alive(Number(file.match(/-(\d+)\.json$/)?.[1]))) return true;
			rmSync(file, { force: true });
			return false;
		});
}

/** Takes the turn. False while another command has it. */
function take() {
	try {
		mkdirSync(DIR);
	} catch {
		const holder = read(INFO);
		// No owner file yet means another process is between the two steps; give it a moment.
		if (!holder || alive(holder.pid)) return false;
		rmSync(DIR, { recursive: true, force: true });
		try {
			mkdirSync(DIR);
		} catch {
			return false;
		}
	}
	writeFileSync(INFO, JSON.stringify(me));
	return true;
}

const describe = (entry) => (entry ? `"${entry.command}" in ${path.basename(entry.cwd)}` : "another command");

async function waitForTurn() {
	mkdirSync(LINE, { recursive: true });
	writeFileSync(place, JSON.stringify(me));
	let saidAt = -Infinity;
	let empty = 0;
	for (;;) {
		const before = ahead();
		if (before.length === 0 && take()) return;
		// A folder with no owner file for 10 seconds was left by a process that died between the two steps.
		empty = before.length > 0 || read(INFO) ? 0 : empty + 1;
		if (empty >= 5) rmSync(DIR, { recursive: true, force: true });
		if (Date.now() - saidAt >= SAY_MS) {
			saidAt = Date.now();
			const next = before.length > 0 ? `, behind ${before.map((file) => describe(read(file))).join(", ")}` : "";
			console.error(`heavy: number ${before.length + 1} in line${next}. Running now: ${describe(read(INFO))}.`);
		}
		await new Promise((done) => setTimeout(done, POLL_MS));
	}
}

for (const signal of ["SIGINT", "SIGTERM", "SIGBREAK"]) process.on(signal, () => process.exit(130));

// Opening Studio is not heavy (the place builds in under a second) and the caller already holds the Studio lock, so it
// must not wait behind another session's check while that lock goes stale. It runs straight away.
const light = args.some((arg) => /(^|[\\/])dev-open\.mjs$/.test(arg));
if (!light) {
	process.on("exit", () => {
		rmSync(place, { force: true });
		if (read(INFO)?.pid === process.pid) rmSync(DIR, { recursive: true, force: true });
	});
	await waitForTurn();
	rmSync(place, { force: true });
}

try {
	os.setPriority(os.constants.priority.PRIORITY_BELOW_NORMAL);
} catch {}
const child = spawn(command, args, { stdio: "inherit" });
child.on("error", (error) => {
	console.error(`heavy: could not run ${command}: ${error.message}`);
	process.exit(1);
});
child.on("exit", (code) => process.exit(code ?? 1));
