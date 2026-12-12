// Lets several sessions take turns with the one Roblox Studio on this PC. See README.md.
//   node tools/studio/lock.mjs acquire <owner> [--wait-min 30]   waits until Studio is free, then takes it
//   node tools/studio/lock.mjs touch <owner>                     says the holder is still working
//   node tools/studio/lock.mjs release <owner>                   gives it up (only if <owner> holds it)
//   node tools/studio/lock.mjs status
// A hold not touched for 12 minutes counts as abandoned and can be taken over.
import { mkdirSync, writeFileSync, readFileSync, rmSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const DIR = join(tmpdir(), "deepbelt-studio.lock");
const INFO = join(DIR, "owner.json");
const STALE_MS = 12 * 60 * 1000;

const [cmd, owner, ...rest] = process.argv.slice(2);
const waitIdx = rest.indexOf("--wait-min");
const waitMin = waitIdx >= 0 ? Number(rest[waitIdx + 1]) : 30;

function read() {
	try {
		return JSON.parse(readFileSync(INFO, "utf8"));
	} catch {
		return null;
	}
}

function tryTake() {
	try {
		mkdirSync(DIR);
	} catch {
		const info = read();
		if (info && info.owner === owner) {
			writeFileSync(INFO, JSON.stringify({ owner, at: Date.now() }));
			return true;
		}
		if (!info || Date.now() - info.at > STALE_MS) {
			rmSync(DIR, { recursive: true, force: true });
			try {
				mkdirSync(DIR);
			} catch {
				return false;
			}
		} else {
			return false;
		}
	}
	writeFileSync(INFO, JSON.stringify({ owner, at: Date.now() }));
	return true;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

if (cmd === "status") {
	const info = existsSync(DIR) ? read() : null;
	console.log(info ? `held by ${info.owner} for ${Math.round((Date.now() - info.at) / 1000)}s` : "free");
} else if (!owner) {
	console.error("owner required");
	process.exit(2);
} else if (cmd === "acquire") {
	const deadline = Date.now() + waitMin * 60 * 1000;
	for (;;) {
		if (tryTake()) {
			console.log(`acquired by ${owner}`);
			break;
		}
		if (Date.now() > deadline) {
			const info = read();
			console.error(`timed out; held by ${info ? info.owner : "unknown"}`);
			process.exit(1);
		}
		await sleep(5000);
	}
} else if (cmd === "touch") {
	const info = read();
	if (info && info.owner === owner) {
		writeFileSync(INFO, JSON.stringify({ owner, at: Date.now() }));
		console.log("touched");
	} else {
		console.error("not the holder");
		process.exit(1);
	}
} else if (cmd === "release") {
	const info = read();
	if (!info || info.owner === owner) {
		rmSync(DIR, { recursive: true, force: true });
		console.log("released");
	} else {
		console.error(`held by ${info.owner}, not released`);
		process.exit(1);
	}
} else {
	console.error("unknown command");
	process.exit(2);
}
