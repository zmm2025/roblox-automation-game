// Tests the order a multiplayer test is run in, and that nothing goes on once something is wrong. The guard and Studio
// are stand-ins here: whether a window or a sound is seen is guard.ps1's own work, which only Windows can show.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { StudioError } from "./client.mjs";
import { LeftAloneError } from "./desktop.mjs";
import { runMultiplayerTest } from "./multiplayer.mjs";

const RESULT = { ok: true, result: { passed: true } };

// What follows a test that went wrong while the guard still watches.
const PUT_BACK = ["guard stops the Studios added", "title back", "sound back", "guard ends"];

/** Runs a test against stand-ins, and writes down what happens in what order. */
function rig({ answers = {}, added = [], failure = () => null, backMs = 60000 } = {}) {
	const events = [];
	const reads = [...(answers.read ?? ["waiting", RESULT])];
	const back = [...(answers.back ?? ["The place has its sound again."])];
	let id;
	let fail;
	const guard = {
		added: new Set(added),
		summary: null,
		failure: null,
		failed: new Promise((_, reject) => (fail = reject)),
		check() {
			guard.failure ??= failure(events);
			if (guard.failure) throw guard.failure;
		},
		async clear() {
			events.push("guard stops the Studios added");
			guard.check();
		},
		async end({ all = false } = {}) {
			events.push(all ? "guard stops them all" : "guard ends");
			guard.summary = "";
			guard.check();
		},
	};
	guard.failed.catch(() => {});
	/** The guard fails, or ends, while the command is doing something else. */
	const failNow = (error) => fail((guard.failure = error));
	const session = {
		async luau(code, datamodel) {
			assert.equal(datamodel, "Edit");
			if (code.startsWith('local mode = "add"')) return events.push("silence"), answers.silence ?? "The place is silent.";
			if (code.startsWith('local mode = "remove"')) {
				events.push("sound back");
				const next = back.length > 1 ? back.shift() : back[0];
				if (next instanceof Error) throw next;
				return next;
			}
			if (code.includes("ExecuteMultiplayerTestAsync")) {
				events.push("start");
				id = /id = "([^"]+)"/.exec(code)[1];
				if (answers.start) throw answers.start;
				return "started";
			}
			if (code.startsWith("return")) {
				events.push("read");
				const next = reads.length > 1 ? reads.shift() : reads[0];
				if (next instanceof Error) throw next;
				if (next === "never") return new Promise(() => {});
				return typeof next === "string" ? next : JSON.stringify({ id, ...next });
			}
			return events.push("title back"), "";
		},
	};
	const run = () =>
		runMultiplayerTest(session, 2, { seed: 7 }, {
			lookMs: 1,
			closeMs: 300,
			testMs: 2000,
			backMs,
			find: async () => ({ hidden: [{ pid: 202 }], owners: [] }),
			guardWith: async (pids) => {
				events.push(`guard over ${pids.join()}`);
				return guard;
			},
		});
	return { events, run, failNow };
}

test("the guard watches and the place is silent before the test starts, and until it has ended", async () => {
	const { events, run } = rig();
	assert.deepEqual(await run(), { passed: true });
	assert.deepEqual(events, ["guard over 202", "silence", "start", "read", "read", ...PUT_BACK]);
});

test("a place that can't be silenced never starts a test", async () => {
	const { events, run } = rig({ answers: { silence: "something else" } });
	await assert.rejects(run(), /could not be silenced: something else/);
	assert.deepEqual(events, ["guard over 202", "silence", ...PUT_BACK]);
});

test("a window, a sound or the owner's Studio ends the test at once, and is what the command reports", async () => {
	for (const error of [new StudioError("window of 5"), new LeftAloneError()]) {
		const { events, run } = rig({ failure: (sofar) => (sofar.includes("start") ? error : null), answers: { read: ["waiting"] } });
		await assert.rejects(run(), error);
		// The guard has stopped every Studio of the test itself, so there is nothing left to put back.
		assert.deepEqual(events, ["guard over 202", "silence", "start"]);
	}
});

test("a fault seen before the test starts keeps it from starting", async () => {
	const error = new StudioError("sound of 202");
	const { events, run } = rig({ failure: (sofar) => (sofar.includes("silence") ? error : null) });
	await assert.rejects(run(), error);
	assert.ok(!events.includes("start"));
});

test("a Studio that is slow to say how the test goes is asked again, but not for ever", async () => {
	const slow = new StudioError("timeout");
	assert.deepEqual(await rig({ answers: { read: [slow, slow, "waiting", slow, RESULT] } }).run(), { passed: true });
	const silent = rig({ answers: { read: [slow, slow, slow, slow, slow, RESULT] } });
	await assert.rejects(silent.run(), slow);
	assert.deepEqual(silent.events.slice(-5), [PUT_BACK[0], "read", ...PUT_BACK.slice(1)]);
});

test("a test that fails in Studio, or leaves Studios open says so, and the place gets its sound and title back", async () => {
	const failed = rig({ answers: { read: [{ ok: false, result: "no server" }] } });
	await assert.rejects(failed.run(), /no server/);
	const open = rig({ added: ["301"] });
	await assert.rejects(open.run(), /did not close by themselves/);
	for (const { events } of [failed, open]) assert.deepEqual(events.slice(-4), PUT_BACK);
});

test("the Studio that ran a test is kept only once its call to start that very test has returned", async () => {
	const lost = new StudioError("timeout");
	for (const answers of [
		// Out of time.
		{ read: ["waiting"] },
		// Studio may have taken the start all the same.
		{ start: lost, read: ["waiting"] },
		// Left there by an earlier test.
		{ read: [JSON.stringify({ id: "another", ...RESULT })] },
	]) {
		const { events, run } = rig({ answers, backMs: 100 });
		await assert.rejects(run(), /(did not end within 2 s|timeout).* so it was stopped too: open the place again/);
		assert.equal(events.at(-1), "guard stops them all");
		assert.ok(!events.includes("sound back") && !events.includes("title back"));
	}
});

test("a place that does not take its sound back at first is asked again, and is not left open silent", async () => {
	const lost = new StudioError("timeout");
	const slow = rig({ answers: { back: [lost, "The place has its sound again."] } });
	assert.deepEqual(await slow.run(), { passed: true });
	assert.deepEqual(slow.events.slice(-3), ["title back", "sound back", "guard ends"]);
	const never = rig({ answers: { back: [lost] }, backMs: 100 });
	await assert.rejects(never.run(), /The test ended\..* so it was stopped too: open the place again/);
	assert.equal(never.events.at(-1), "guard stops them all");
});

test("a guard that ends is heard of at once, also during a call that Studio never answers", async () => {
	const { events, run, failNow } = rig({ answers: { read: ["never"] } });
	const running = run();
	while (!events.includes("read")) await new Promise((resolve) => setTimeout(resolve, 5));
	const ended = new StudioError("The guard ended before the test");
	const from = Date.now();
	failNow(ended);
	await assert.rejects(running, ended);
	// Without the guard it would wait for that call for ever.
	assert.ok(Date.now() - from < 10000);
	assert.equal(events.at(-1), "read");
});

test("the command itself starts nothing in Studio when the guard does not come up", (t) => {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-multiplayer-test-"));
	t.after(() => rmSync(dir, { recursive: true, force: true }));
	writeFileSync(path.join(dir, "studios.txt"), "202 hidden answering");
	writeFileSync(path.join(dir, "started.txt"), "");
	// The stand-in starts no guard.
	const done = spawnSync(
		process.execPath,
		["--import", "./tools/studio/stand-in.mjs", "tools/studio/cli.mjs", "test-multiplayer", "--players", "2"],
		{
			cwd: fileURLToPath(new URL("../..", import.meta.url)),
			env: { ...process.env, STAND_IN: dir, TEMP: dir, TMP: dir, TMPDIR: dir },
			encoding: "utf8",
		},
	);
	assert.notEqual(done.status, 0);
	const started = readFileSync(path.join(dir, "started.txt"), "utf8");
	assert.match(started, /guard\.ps1 -Studios 202 -Parent \d+ -Until/);
	assert.doesNotMatch(started, /execute_luau/);
});
