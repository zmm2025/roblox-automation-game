// Tests that guard.ps1 stops all of a test and nothing else, however the test, the command or the guard itself ends. It
// runs the real guard on programs made for this (see guard.dummy.cs), never on Studio, and no window or sound comes of
// it. Each test has programs with a name of their own, so nothing here can meet another test's, or a real Studio.
import assert from "node:assert/strict";
import { execFile, execFileSync, spawn } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

import { sleep } from "./client.mjs";
import { LeftAloneError } from "./desktop.mjs";
import { runMultiplayerTest, startGuard } from "./multiplayer.mjs";

const MODULE = new URL("./multiplayer.mjs", import.meta.url).href;
const SOURCE = fileURLToPath(new URL("./guard.dummy.cs", import.meta.url));
// How long anything here gets to happen. It takes a moment, but this has to hold on a PC that is busy with other work,
// and what must not happen would never end by itself. So a test goes by what happens in which order, not by the clock.
const LONG_MS = 120000;
const options = { skip: process.platform !== "win32" && "Only Windows has these.", timeout: 1200000 };

let home;
let dummy;
let tool;
let count = 0;

before(() => {
	if (options.skip) return;
	home = mkdtempSync(path.join(os.tmpdir(), "deepbelt-guard-test-"));
	// The programs that wait are not console programs, which would come with a console each. The one that is run from here
	// is, and gets no window. Windows shows the busy pointer when it starts one of the other kind.
	dummy = path.join(home, "dummy.exe");
	tool = path.join(home, "tool.exe");
	const make = [[dummy, "WindowsApplication"], [tool, "ConsoleApplication"]]
		.map(([file, kind]) => `Add-Type -Path '${SOURCE}' -OutputAssembly '${file}' -OutputType ${kind}`)
		.join("; ");
	execFileSync("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", make], { windowsHide: true });
});
after(async () => {
	if (options.skip) return;
	// The programs end once their folder is gone.
	for (const name of readdirSync(home)) if (!name.endsWith(".exe")) rmSync(path.join(home, name), { recursive: true, force: true });
	await sleep(500);
	rmSync(home, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
});

const run = (...args) => execFileSync(tool, args.map(String), { encoding: "utf8", windowsHide: true }).trim();

function runs(pid) {
	try {
		process.kill(Number(pid), 0);
		return true;
	} catch {
		return false;
	}
}

async function until(isTrue, what) {
	const deadline = Date.now() + LONG_MS;
	while (!isTrue()) {
		if (Date.now() > deadline) assert.fail(`${what} took more than ${LONG_MS / 1000} s`);
		await sleep(20);
	}
}

/** A folder, a program name and a desktop for one test. */
function stage() {
	const name = `DeepbeltDummy${process.pid}n${++count}`;
	const folder = path.join(home, name);
	mkdirSync(folder);
	writeFileSync(path.join(folder, "test"), String(process.pid));
	const studio = path.join(home, `${name}.exe`);
	const other = path.join(home, `${name}Other.exe`);
	copyFileSync(dummy, studio);
	copyFileSync(dummy, other);
	const there = { folder, studio, other, desktop: name };
	there.options = { program: name, hidden: name, stopMs: LONG_MS };
	there.launch = (desktop, file, role) => Number(run("launch", desktop, file, role, folder));
	there.touch = (file) => writeFileSync(path.join(folder, file), "");
	there.pids = (role) =>
		readdirSync(folder).filter((file) => file.startsWith(`${role}-`)).map((file) => Number(file.split("-")[1]));
	/** Starts the test's server and clients, and resolves to their ids. */
	there.go = async () => {
		there.touch("go");
		await until(() => there.pids("client").length === 2, "Starting the server and clients");
		return [...there.pids("server"), ...there.pids("client")];
	};
	return there;
}

const quiet = () => {};
const gone = (pids) => until(() => !pids.some(runs), "Ending the test's programs");
/** Says how long it took them, as that is what matters on a PC that isn't busy. */
async function goneAfter(t, from, pids) {
	await gone(pids);
	t.diagnostic(`all gone after ${Date.now() - from} ms`);
}

test("at the ordinary end the Studio that ran the test lives on, and can run another", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	const added = await at.go();
	await until(() => guard.added.size === 3, "Seeing the server and clients");
	assert.deepEqual([...guard.added].map(Number).sort(), added.sort());
	at.touch("close");
	await until(() => guard.added.size === 0, "Seeing them close");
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
		await until(() => command.exitCode !== null || command.signalCode !== null, "Ending the command");
		await goneAfter(t, Date.now(), [...added, studio]);
		assert.ok(runs(bystander));
	});
}

test("when the guard is killed, the test's Studios end, and the command hears of it at once", options, async (t) => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const mine = new Set(run("children", process.pid).split(/\s+/));
	const guard = await startGuard([studio], quiet, at.options);
	// Its process id, whichever version of the guard this is.
	const pid = Number(run("children", process.pid).split(/\s+/).find((id) => !mine.has(id) && runs(id)));
	const added = await at.go();
	process.kill(pid);
	await goneAfter(t, Date.now(), [...added, studio]);
	await until(() => guard.failure, "Hearing that the guard has ended");
	await assert.rejects(guard.failed, /The guard ended before the test/);
});

test("a guard that hangs is ended, and the test's Studios with it", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, { ...at.options, silentMs: 8000 });
	const added = await at.go();
	run("suspend", guard.pid);
	await gone([...added, studio]);
	await assert.rejects(guard.failed, /it stopped looking/);
});

test("when the owner opens Studio, the test's end and the owner's is left alone", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	const added = await at.go();
	const owners = at.launch("-", at.studio, "other");
	await until(() => guard.failure, "Seeing the owner's Studio");
	assert.ok(guard.failure instanceof LeftAloneError);
	await gone([...added, studio]);
	await sleep(300);
	assert.ok(runs(owners));
});

test("the owner's Studio is seen while the test's Studios are still being stopped", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, at.options);
	at.touch("stuck");
	await until(() => guard.added.size > 0, "Starting the one that can't be stopped");
	const clearing = guard.clear();
	clearing.catch(() => {});
	const owners = at.launch("-", at.studio, "other");
	// Not "cleared" first: it isn't.
	await assert.rejects(clearing, LeftAloneError);
	await gone([studio, ...at.pids("extra")]);
	assert.ok(runs(owners));
});

test("when a Studio of the test can't be stopped, all of the test is, and nobody is told that it is gone", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	const guard = await startGuard([studio], quiet, { ...at.options, stopMs: 1000 });
	at.touch("stuck");
	await until(() => guard.added.size > 0, "Starting the one that can't be stopped");
	await assert.rejects(guard.clear(), /would not stop, so every Studio of the test was stopped/);
	await gone([studio, ...at.pids("extra")]);
});

test("a guard that is slow has not failed to stop anything when there is nothing to stop", options, async () => {
	const at = stage();
	const studio = at.launch(at.desktop, at.studio, "studio");
	// No time at all to stop them in.
	const guard = await startGuard([studio], quiet, { ...at.options, stopMs: 0 });
	await guard.clear();
	await guard.end();
	assert.ok(runs(studio));
	// The real limit, and a guard that hangs for longer than that right after it was asked.
	const slow = await startGuard([studio], quiet, { ...at.options, stopMs: undefined });
	const asked = path.join(os.tmpdir(), `deepbelt-guard-${process.pid}.done.stop`);
	const held = promisify(execFile)(tool, ["hold", String(slow.pid), asked, "6000"], { windowsHide: true });
	await slow.clear();
	await held;
	await slow.end();
	assert.ok(runs(studio));
});

// Studio takes a while to start the server. Here the command has given up by then, and has stopped all there was. It
// starts when Studio is next asked how the test goes, or else as soon as the guard has left.
for (const [what, isBack] of [
	["is not kept while it can still start one", false],
	["is kept once it has said that its call is over", true],
]) {
	test(`a server that starts after the test was given up is stopped, and the Studio that ran it ${what}`, options, async () => {
		const at = stage();
		const studio = at.launch(at.desktop, at.studio, "studio");
		const said = [];
		let id;
		let hasCleared = false;
		const session = {
			async luau(code) {
				if (code.startsWith('local mode = "add"')) return "The place is silent.";
				if (code.startsWith('local mode = "remove"')) return said.push("sound back"), "The place has its sound again.";
				if (code.includes("ExecuteMultiplayerTestAsync")) return (id = /id = "([^"]+)"/.exec(code)?.[1]), "started";
				if (!code.startsWith("return")) return "cleared";
				if (hasCleared) at.touch("go");
				const servers = at.pids("begun");
				const isOver = isBack && servers.length > 0 && !servers.some(runs);
				return isOver ? JSON.stringify({ id, ok: false, result: "the server has gone" }) : "waiting";
			},
		};
		const error = await runMultiplayerTest(session, 2, {}, {
			testMs: 100,
			lookMs: 50,
			backMs: isBack ? LONG_MS : 3000,
			find: async () => ({ hidden: [{ pid: studio }], owners: [] }),
			guardWith: async (pids) => {
				const guard = await startGuard(pids, quiet, at.options);
				const { clear, end } = guard;
				guard.clear = () => clear().then(() => (hasCleared = true));
				guard.end = (how) => end(how).then(() => at.touch("go"));
				return guard;
			},
		}).catch((error) => error);
		// Either it has started the server by then, or it never will.
		await until(() => at.pids("client").length === 2 || !at.pids("begun").every(runs) || !runs(studio), "Starting the server");
		assert.deepEqual([...at.pids("begun"), ...at.pids("client")].filter(runs), []);
		assert.equal(runs(studio), isBack);
		assert.deepEqual(said, isBack ? ["sound back"] : []);
		assert.match(error.message, isBack ? /did not end within 0.1 s, so it was stopped\.$/ : /was not done with it/);
	});
}

test("an older program whose starter had the id that a Studio now has is not the test's", options, async () => {
	const at = stage();
	const [studio, older] = run("older", at.desktop, at.studio, at.other, at.folder).split(" ").map(Number);
	const guard = await startGuard([studio], quiet, at.options);
	const added = await at.go();
	// Anything that has the test stopped will do.
	at.launch("-", at.studio, "other");
	await until(() => guard.failure, "Seeing the owner's Studio");
	await gone([...added, studio]);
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
