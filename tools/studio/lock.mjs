// Lets several sessions take turns with the one Roblox Studio on this PC, in the order they asked. See README.md.
//   node tools/studio/lock.mjs acquire <owner> [--wait-min 30] [--first]   waits its turn, then takes Studio
//   node tools/studio/lock.mjs touch <owner>                               says the holder is still working
//   node tools/studio/lock.mjs release <owner>                             hands it to the next in line
//   node tools/studio/lock.mjs status                                      the holder, then the line
// A hold not touched for 12 minutes counts as abandoned and goes to the next in line.
//
// Everyone waiting keeps a small file in the line folder and rewrites it every two seconds. Only the first in line may
// take a free lock, and a release writes the next owner's name straight into the lock, so nobody can slip in between.
// --first puts a session ahead of the others, for a turn that other sessions are waiting on.
import { mkdirSync, writeFileSync, readFileSync, rmSync, existsSync, readdirSync, renameSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const DIR = join(tmpdir(), "deepbelt-studio.lock");
const INFO = join(DIR, "owner.json");
const LINE = join(tmpdir(), "deepbelt-studio.line");
const STALE_MS = 12 * 60 * 1000;
const POLL_MS = 2000;
// A place in line whose file has not been rewritten for this long belongs to a session that stopped waiting.
const GONE_MS = 20 * 1000;

const [cmd, owner, ...rest] = process.argv.slice(2);
const waitIdx = rest.indexOf("--wait-min");
const waitMin = waitIdx >= 0 ? Number(rest[waitIdx + 1]) : 30;
const first = rest.includes("--first");

function read() {
	try {
		return JSON.parse(readFileSync(INFO, "utf8"));
	} catch {
		return null;
	}
}

const hold = (name) => writeFileSync(INFO, JSON.stringify({ owner: name, at: Date.now() }));
const place = (name) => join(LINE, `${name.replace(/[^\w.-]/g, "_")}.json`);

/** Writes this session's place in line. The file is swapped in whole, so a reader never sees half of it. */
function stand(since) {
	mkdirSync(LINE, { recursive: true });
	const text = JSON.stringify({ owner, since, first, beat: Date.now() });
	try {
		writeFileSync(`${place(owner)}.tmp`, text);
		renameSync(`${place(owner)}.tmp`, place(owner));
	} catch {
		writeFileSync(place(owner), text);
	}
}

const leave = () => rmSync(place(owner), { force: true });

/** Everyone still waiting, first in line first. */
function line() {
	let names = [];
	try {
		names = readdirSync(LINE).filter((name) => name.endsWith(".json"));
	} catch {}
	const waiting = [];
	for (const name of names) {
		try {
			const entry = JSON.parse(readFileSync(join(LINE, name), "utf8"));
			if (Date.now() - entry.beat <= GONE_MS) waiting.push(entry);
			else if (Date.now() - entry.beat > 10 * GONE_MS) rmSync(join(LINE, name), { force: true });
		} catch {}
	}
	return waiting.sort(
		(a, b) => Number(b.first) - Number(a.first) || a.since - b.since || (a.owner < b.owner ? -1 : 1),
	);
}

/** Takes a lock that nobody holds. False if another session got there first. */
function take() {
	try {
		mkdirSync(DIR);
	} catch {
		return false;
	}
	hold(owner);
	return true;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

if (cmd === "status") {
	const info = existsSync(DIR) ? read() : null;
	console.log(info ? `held by ${info.owner} for ${Math.round((Date.now() - info.at) / 1000)}s` : "free");
	const waiting = line();
	for (const [index, entry] of waiting.entries()) {
		const minutes = Math.round((Date.now() - entry.since) / 60000);
		console.log(`${index + 1}. ${entry.owner}, waiting ${minutes} min${entry.first ? ", put first" : ""}`);
	}
} else if (!owner) {
	console.error("owner required");
	process.exit(2);
} else if (cmd === "acquire") {
	const deadline = Date.now() + waitMin * 60 * 1000;
	let since = Date.now();
	try {
		// Asking again keeps the place already held.
		const mine = JSON.parse(readFileSync(place(owner), "utf8"));
		if (Date.now() - mine.beat <= GONE_MS) since = mine.since;
	} catch {}
	process.on("exit", leave);
	for (const signal of ["SIGINT", "SIGTERM", "SIGBREAK"]) process.on(signal, () => process.exit(130));

	// How many checks in a row found this session first in line, and how long the lock folder has had no owner in it.
	let atFront = 0;
	let emptySince = null;
	for (;;) {
		stand(since);
		const info = read();
		if (info && info.owner === owner) {
			// Handed over by the last holder, or already held.
			hold(owner);
			break;
		}
		atFront = line()[0]?.owner === owner ? atFront + 1 : 0;
		// Two checks in a row, so a place file caught between two writes cannot let someone jump the line.
		if (atFront >= 2) {
			if (!existsSync(DIR)) {
				if (take()) break;
			} else if (info ? Date.now() - info.at > STALE_MS : Date.now() - (emptySince ??= Date.now()) > 10000) {
				// Abandoned, or left half made by a session that died.
				rmSync(DIR, { recursive: true, force: true });
				if (take()) break;
			}
			if (info) emptySince = null;
		}
		if (Date.now() > deadline) {
			console.error(`timed out; held by ${info ? info.owner : "unknown"}`);
			process.exit(1);
		}
		await sleep(POLL_MS);
	}
	leave();
	console.log(`acquired by ${owner}`);
} else if (cmd === "touch") {
	const info = read();
	if (info && info.owner === owner) {
		hold(owner);
		console.log("touched");
	} else {
		console.error("not the holder");
		process.exit(1);
	}
} else if (cmd === "release") {
	const info = read();
	if (info && info.owner !== owner) {
		console.error(`held by ${info.owner}, not released`);
		process.exit(1);
	}
	const next = line()[0];
	if (next) {
		mkdirSync(DIR, { recursive: true });
		hold(next.owner);
		console.log(`released to ${next.owner}`);
	} else {
		rmSync(DIR, { recursive: true, force: true });
		console.log("released");
	}
} else {
	console.error("unknown command");
	process.exit(2);
}
