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
//
// While a Studio is on the owner's screen nobody gets a turn: acquire goes on waiting, and that time does not count
// towards --wait-min. status then says so on its first line, before the holder, and touch says so and exits with 4.
//
// The PC's shared copy of this file sits in a folder with copies of desktop.mjs, desktop.ps1 and native.ps1.
import {
	existsSync,
	mkdirSync,
	readFileSync,
	readdirSync,
	renameSync,
	rmSync,
	statSync,
	writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

import { OWNER_EXIT_CODE, OWNER_LINE, findStudios } from "./desktop.mjs";

const DIR = join(tmpdir(), "deepbelt-studio.lock");
const INFO = join(DIR, "owner.json");
const LINE = join(tmpdir(), "deepbelt-studio.line");
const STALE_MS = 12 * 60 * 1000;
const POLL_MS = 2000;
// A place in line whose file has not been rewritten for this long belongs to a session that stopped waiting.
const GONE_MS = 20 * 1000;
// While the owner uses Studio, the session whose turn it is looks again this often, and says so to the others with the
// time of this file, because they don't look for themselves.
const OWNER_POLL_MS = 10 * 1000;
const OWNER_MARK = join(tmpdir(), "deepbelt-studio.owner");
const OWNER_MARK_MS = 60 * 1000;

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

/** Says this session still holds the lock. False if it does not: the hang watch can free it at any moment. */
function keep() {
	if (read()?.owner !== owner) return false;
	try {
		hold(owner);
		return true;
	} catch {
		return false;
	}
}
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
	try {
		hold(owner);
		return true;
	} catch {
		return false;
	}
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Gives the lock up, to the first in line if there is one. Returns what to print. */
function passOn() {
	const next = line()[0];
	if (next) {
		mkdirSync(DIR, { recursive: true });
		hold(next.owner);
		return `released to ${next.owner}`;
	}
	rmSync(DIR, { recursive: true, force: true });
	return "released";
}

/** What to say if Studio is the owner's right now, or if that can't be told. Null if a test may use it. */
async function ownersStudio() {
	try {
		return (await findStudios()).owners.length > 0 ? OWNER_LINE : null;
	} catch (error) {
		return error.message;
	}
}

function ownerMarked() {
	try {
		return Date.now() - statSync(OWNER_MARK).mtimeMs < OWNER_MARK_MS;
	} catch {
		return false;
	}
}

/** Refuses a worktree from before Studio was started hidden, whose launcher puts it on the owner's screen. */
function checkLauncher() {
	for (let folder = process.cwd(); ; folder = dirname(folder)) {
		const launcher = join(folder, "tools", "studio", "window.ps1");
		if (existsSync(launcher)) {
			if (readFileSync(launcher, "utf8").includes("DeepbeltStudio")) return;
			console.error(
				`refused: ${launcher} is the old Studio launcher, which shows Studio on the owner's screen. Merge origin/main into this worktree first, then ask again.`,
			);
			process.exit(5);
		}
		if (dirname(folder) === folder) break;
	}
	console.error(
		"note: run this from inside your worktree, so the launcher can be checked. Your worktree must have origin/main merged before it starts Studio.",
	);
}

if (cmd === "status") {
	// First, so a script that looks for "held by" at the start stops here.
	const owners = await ownersStudio();
	if (owners) console.log(owners);
	const info = existsSync(DIR) ? read() : null;
	console.log(info ? `held by ${info.owner} for ${Math.round((Date.now() - info.at) / 1000)}s` : "free");
	// A session that was handed the lock still stands in line while the owner uses Studio.
	const waiting = line().filter((entry) => entry.owner !== info?.owner);
	for (const [index, entry] of waiting.entries()) {
		const minutes = Math.round((Date.now() - entry.since) / 60000);
		console.log(`${index + 1}. ${entry.owner}, waiting ${minutes} min${entry.first ? ", put first" : ""}`);
	}
} else if (!owner) {
	console.error("owner required");
	process.exit(2);
} else if (cmd === "acquire") {
	checkLauncher();
	let deadline = Date.now() + waitMin * 60 * 1000;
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
	/** Whether nobody holds the lock: it is free, abandoned, or left half made by a session that died. */
	const unheld = () => {
		if (!existsSync(DIR)) return true;
		const info = read();
		if (info) emptySince = null;
		return info ? Date.now() - info.at > STALE_MS : Date.now() - (emptySince ??= Date.now()) > 10000;
	};

	// Asking whose Studio is running can take longer than a place in line lasts, so the place is kept up beside it.
	stand(since);
	const standing = setInterval(() => stand(since), POLL_MS);
	let lastTime = Date.now();
	let said = false;
	for (;;) {
		// The owner's time with Studio does not count.
		if (ownerMarked()) deadline += Date.now() - lastTime;
		lastTime = Date.now();

		// Handed over by the last holder, or already held.
		const mine = keep();
		atFront = line()[0]?.owner === owner ? atFront + 1 : 0;
		// Two checks in a row, so a place file caught between two writes cannot let someone jump the line.
		const isTurn = mine || (atFront >= 2 && unheld());
		const owners = isTurn ? await ownersStudio() : null;
		if (isTurn && !owners) {
			// Looked at again, because asking took a moment. A lock that was freed in it is taken like any other.
			if (mine && keep()) break;
			if (unheld()) {
				rmSync(DIR, { recursive: true, force: true });
				if (take()) break;
			}
		}
		if (owners === OWNER_LINE) writeFileSync(OWNER_MARK, "");
		if (owners && !said) console.error(`${owners}. Waiting for it to close.`);
		said ||= owners !== null;

		if (Date.now() > deadline && !ownerMarked()) {
			console.error(`timed out; held by ${read()?.owner ?? "unknown"}`);
			clearInterval(standing);
			leave();
			if (mine) passOn();
			process.exit(1);
		}
		await sleep(owners ? OWNER_POLL_MS : POLL_MS);
	}
	clearInterval(standing);
	leave();
	console.log(`acquired by ${owner}`);
} else if (cmd === "touch") {
	if (keep()) {
		console.log("touched");
		const owners = await ownersStudio();
		if (owners) {
			console.error(owners);
			process.exit(OWNER_EXIT_CODE);
		}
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
	console.log(passOn());
} else {
	console.error("unknown command");
	process.exit(2);
}
