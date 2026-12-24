// Tests that guard.ps1 stops all of a test and nothing else, however the test, the command or the guard itself ends. It
// runs the real guard on programs made for this (see guard.dummy.cs), never on Studio, and no window or sound comes of
// it. Each test has programs with a name of their own, so nothing here can meet another test's, or a real Studio.
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";

import { sleep } from "./client.mjs";
import { LeftAloneError } from "./desktop.mjs";
import { runMultiplayerTest, startGuard } from "./multiplayer.mjs";

const MODULE = new URL("./multiplayer.mjs", import.meta.url).href;
const SOURCE = fileURLToPath(new URL("./guard.dummy.cs", import.meta.url));
// What the test's programs get to end in once the command or the guard has.
const GONE_MS = 2000;
const options = { skip: process.platform !== "win32" && "Only Windows has these.", timeout: 120000 };

let home;
let dummy;
let count = 0;

before(() => {
	if (options.skip) return;
	home = mkdtempSync(path.join(os.tmpdir(), "deepbelt-guard-test-"));
	dummy = path.join(home, "dummy.exe");
	// Not a console program, which would come with a console window of its own.
	const make = `Add-Type -Path '${SOURCE}' -OutputAssembly '${dummy}' -OutputType WindowsApplication`;
	execFileSync("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", make], { windowsHide: true });
});
after(async () => {
	if (options.skip) return;
	// The programs end once their folder is gone.
	for (const name of readdirSync(home)) if (!name.endsWith(".exe")) rmSync(path.join(home, name), { recursive: true, force: true });
	await sleep(500);
	rmSync(home, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
});

const run = (...args) => execFileSync(dummy, args.map(String), { encoding: "utf8", windowsHide: true }).trim();

function runs(pid) {
	try {
		process.kill(Number(pid), 0);
		return true;
	} catch {
		return false;
	}
}

async function until(isTrue, ms, what) {
	const deadline = Date.now() + ms;
	while (!(await isTrue())) {
		if (Date.now() > deadline) assert.fail(`${what} took more than ${ms} ms`);
		await sleep(20);
	}
}

/** A folder, a program name and a desktop for one test. */
function stage() {
	const name = `DeepbeltDummy${process.pid}n${++count}`;
	const folder = path.join(home, name);
	mkdirSync(folder);
	const studio = path.join(home, `${name}.exe`);
	const other = path.join(home, `${name}Other.exe`);
	copyFileSync(dummy, studio);
	copyFileSync(dummy, other);
	const there = { folder, studio, other, desktop: name };
	there.options = { program: name, hidden: name };
	there.launch = (desktop, file, role) => Number(run("launch", desktop, file, role, folder));
	there.touch = (file) => writeFileSync(path.join(folder, file), "");
	there.pids = (role) =>
		readdirSync(folder).filter((file) => file.startsWith(`${role}-`)).map((file) => Number(file.split("-")[1]));
	/** Starts the test's server and clients, and resolves to their ids. */
	there.go = async () => {
		there.touch("go");
		await until(() => there.pids("client").length === 2, 10000, "Starting the server and clients");
		return [...there.pids("server"), ...there.pids("client")];
	};
	return there;
}

const quiet = () => {};
const goneWithin = (pids) => until(() => !pids.some(runs), GONE_MS, "Ending the test's programs");

test("at the ordinary end the Studio that ran the test lives on, and can run another", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	const added = await at.go();
	await until(() => guard.added.size === 3, 2000, "Seeing the server and clients");
	assert.deepEqual([...guard.added].map(Number).sort(), added.sort());
	at.touch("close");
	await until(() => guard.added.size === 0, 5000, "Seeing them close");
	await guard.end();
	await sleep(300);
	assert.ok(runs(studio));
	for (let i = 0; i < 2; i++) await (await startGuard([studio], quiet, at.options)).end();
	await sleep(300);
	assert.ok(runs(studio));
});

test("only the Studios that a test added are stopped when that is asked, or all of them", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	const added = await at.go();
	await guard.clear();
	assert.deepEqual(added.filter(runs), []);
	assert.ok(runs(studio));
	await guard.end({ all: true });
	assert.ok(!runs(studio));
});

// The command is a program of its own here, that starts the guard and then ends in one way or another.
for (const [how, ending, stop] of [
	["is killed", "setInterval(() => {}, 1000)", (command) => command.kill()],
	[
		"is killed with everything it started",
		"setInterval(() => {}, 1000)",
		(command) => execFileSync("taskkill", ["/pid", String(command.pid), "/t", "/f"], { stdio: "ignore", windowsHide: true }),
	],
	["exits", "await end; process.exit(0)"],
	["crashes", 'await end; throw new Error("crash")'],
]) {
	test(`when the command ${how}, so does the test`, options, async (t) => {
		const at = stage();
		const studio = at.launch(at.desktop, at.studio, "studio");
		const bystander = at.launch("-", at.other, "other");
		const code = `
			import { existsSync } from "node:fs";
			const { startGuard } = await import(${JSON.stringify(MODULE)});
			await startGuard([${studio}], () => {}, ${JSON.stringify(at.options)});
			console.log("ready");
			const end = new Promise((resolve) => {
				const timer = setInterval(() => {
					if (!existsSync(${JSON.stringify(path.join(at.folder, "end"))})) return;
					clearInterval(timer);
					resolve();
				}, 10);
			});
			${ending};`;
		const command = spawn(process.execPath, ["--input-type=module", "-e", code], { stdio: ["ignore", "pipe", "ignore"], windowsHide: true });
		t.after(() => command.kill());
		await new Promise((resolve, reject) => {
			command.stdout.once("data", resolve);
			command.once("exit", () => reject(new Error("The command ended before the guard was up.")));
		});
		const added = await at.go();
		at.touch("end");
		stop?.(command);
		await until(() => command.exitCode !== null || command.signalCode !== null, 5000, "Ending the command");
		await goneWithin([...added, studio]);
		assert.ok(runs(bystander));
	});
}

test("when the guard is killed, the test's Studios end, and the command hears of it at once", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const mine = new Set(run("children", process.pid).split(/\s+/));
	const guard = await startGuard([studio], quiet, at.options);
	// Its process id, whichever version of the guard this is.
	const pid = Number(run("children", process.pid).split(/\s+/).find((id) => !mine.has(id) && runs(id)));
	const added = await at.go();
	process.kill(pid);
	await goneWithin([...added, studio]);
	await until(() => guard.failure, GONE_MS, "Hearing that the guard has ended");
	await assert.rejects(guard.failed, /The guard ended before the test/);
});

test("a guard that hangs is ended, and the test's Studios with it", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, { ...at.options, silentMs: 1500 });
	const added = await at.go();
	run("suspend", guard.pid);
	// It counts as hung after the 1.5 s, once it has been found silent twice, a second apart.
	await until(() => ![...added, studio].some(runs), 1500 + 2000 + GONE_MS, "Ending the test's programs");
	await assert.rejects(guard.failed, /it stopped looking/);
});

test("when the owner opens Studio, the test's end and the owner's is left alone", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	const added = await at.go();
	const owners = at.launch("-", at.studio, "other");
	await until(() => guard.failure, GONE_MS, "Seeing the owner's Studio");
	assert.ok(guard.failure instanceof LeftAloneError);
	await goneWithin([...added, studio]);
	await sleep(300);
	assert.ok(runs(owners));
});

test("the owner's Studio is seen just as soon while the test's Studios are being stopped", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	// Something is left to stop for as long as this goes on.
	at.touch("more");
	await until(() => guard.added.size > 0, 5000, "Starting the first");
	const cleared = guard.clear().catch(() => {});
	const owners = at.launch("-", at.studio, "other");
	await until(() => guard.failure, 1000, "Seeing the owner's Studio");
	assert.ok(guard.failure instanceof LeftAloneError);
	await cleared;
	assert.ok(!runs(studio));
	assert.ok(runs(owners));
});

test("when a test goes on starting Studios, all of it is stopped, and nobody is told that they are gone", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	at.touch("more");
	await until(() => guard.added.size > 0, 5000, "Starting the first");
	await assert.rejects(guard.clear(), /would not stop, so every Studio of the test was stopped/);
	assert.deepEqual([studio, ...at.pids("extra")].filter(runs), []);
});

// Studio takes a while to start the server. Here the command gives up before that.
for (const [what, isBack] of [
	["is not kept while it can still start one", false],
	["is kept once it has said that its call is over", true],
]) {
	test(`a server that starts after the test was given up is stopped, and the Studio that ran it ${what}`, options, async () => {
		const at = stage();
		const studio = at.launch(at.desktop, at.studio, "studio");
		const said = [];
		let id;
		const session = {
			async luau(code) {
				if (code.startsWith('local mode = "add"')) return "The place is silent.";
				if (code.startsWith('local mode = "remove"')) return said.push("sound back"), "The place has its sound again.";
				if (code.includes("ExecuteMultiplayerTestAsync")) {
					id = /id = "([^"]+)"/.exec(code)?.[1];
					setTimeout(() => at.touch("go"), 2500);
					return "started";
				}
				if (!code.startsWith("return")) return "cleared";
				const servers = at.pids("server");
				const isOver = isBack && servers.length > 0 && !servers.some(runs);
				return isOver ? JSON.stringify({ id, ok: false, result: "the server has gone" }) : "waiting";
			},
		};
		const error = await runMultiplayerTest(session, 2, {}, {
			testMs: 900,
			lookMs: 100,
			backMs: 6000,
			find: async () => ({ hidden: [{ pid: studio }], owners: [] }),
			guardWith: (pids) => startGuard(pids, quiet, at.options),
		}).catch((error) => error);
		// Long enough for the server to have started, whatever became of the command.
		await sleep(3000);
		assert.deepEqual([...at.pids("server"), ...at.pids("client")].filter(runs), []);
		assert.equal(runs(studio), isBack);
		assert.deepEqual(said, isBack ? ["sound back"] : []);
		assert.match(error.message, isBack ? /did not end within 0.9 s, so it was stopped\.$/ : /was not done with it/);
	});
}

test("an older program whose starter had the id that a Studio now has is not the test's", options, async () => {
	const at = stage();
	const [studio, older] = run("older", at.desktop, at.studio, at.other, at.folder).split(" ").map(Number);
	const guard = await startGuard([studio], quiet, at.options);
	const added = await at.go();
	// Anything that has the test stopped will do.
	at.launch("-", at.studio, "other");
	await until(() => guard.failure, GONE_MS, "Seeing the owner's Studio");
	await goneWithin([...added, studio]);
	await sleep(300);
	assert.ok(runs(older));
});

test("another program that has got the id of a Studio that ended is never taken for it", options, async () => {
	const at = stage();
	const other = Number(run("reused", at.desktop, at.studio, at.other, at.folder));
	await assert.rejects(startGuard([other], quiet, at.options), /The guard did not start: .*has ended/);
	assert.ok(runs(other));
});

test("a Studio on the owner's desktop is never taken in, whoever names it", options, async () => {
	const at = stage();
	const owners = at.launch("-", at.studio, "studio");
	await assert.rejects(startGuard([owners], quiet, at.options), /The guard did not start: .*not on the hidden desktop/);
	await sleep(300);
	assert.ok(runs(owners));
});
